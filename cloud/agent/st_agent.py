#!/usr/bin/env python3
"""Session Terminal cloud MT5 agent (23 Oct 2026). Runs as root under systemd (st-agent.service).

Every few seconds it asks cloud-agent (Supabase edge function) which MT5 accounts this host should run, and makes it so:

  - every account gets its own Wine prefix (/home/st/members/<user>.<login>), copied from the clean MT5 template; a
    member's accounts share one Common folder (/home/st/members/<user>.common, linked into each prefix) - the EA's
    Lead/Follow copier talks through files there;
  - each account runs its own portable MT5 (C:\\ST\\<login>) with the Session Terminal EA on a chart, its sync token
    and App trading set from the start, in the member's own time zone (the EA's daily reset follows the clock);
  - the MT5 password arrives encrypted with this host's public key; it is opened here, written into the terminal's
    start file only for the moment MT5 starts, and that file is deleted once MT5 has signed in (or after 2 minutes);
  - an account that is no longer asked for is stopped and its prefix deleted; a member with none left loses the Common folder;
  - what happened is reported back: starting, running (signed in), error (with MT5's own reason).

Nothing here ever places or changes a trade: MT5 and the EA do what the member does in the app.
"""
import base64, glob, hashlib, json, os, re, shutil, signal, subprocess, sys, time, urllib.request
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

CFG = json.load(open("/etc/st-agent/config.json"))
HOST, URL, KEY = CFG["host"], CFG["url"], CFG["key"]
PRIV = serialization.load_pem_private_key(open("/etc/st-agent/host_key.pem", "rb").read(), password=None)
TEMPLATE = "/home/st/mt5-template"
WINE = "/opt/wine-staging/bin/wine"      # staging in Windows 11 mode: stable Wine trips MT5's debugger check since 18 Oct 2026
MEMBERS = "/home/st/members"
EA_SRC = "/opt/st/ea/MinimalistManager.ex5"
EA_CANARY = "/opt/st/ea/canary"    # a build tried on one account first: <login>.ex5 here wins over EA_SRC (cloud/rollout-ea.sh)
PROFILE = "STCloud"         # the chart set the agent writes before each start (write_profile)
TEMPLATE_EA = "STCloudEA.tpl"   # EA 9.14 opens a new symbol's chart with this (write_template)
CHART_GRACE = 15            # seconds a new chart may take to be opened by the EA itself before MT5 is restarted for it
SEED_COMMON = "/opt/st/seed-common.ini"      # MT5's saved settings, see prepare()
SEED_SERVERS = "/opt/st/servers-all.dat"      # MT5's server list: FTMO's plus 20+ brokers' and prop firms' (cloud/seed-servers.sh)
SEED_FTMO = "/opt/st/servers-ftmo.dat"        # FTMO's alone, the first seed - kept as the backup
POLL = 10
HEARTBEAT = 60              # seconds between status reports while nothing changes
QUIET_WAIT = [300, 900, 3600]   # how long the EA may be silent before a restart, longer after each one that brought nothing back
EA_QUIET = 300              # the EA writes "MM alive" to its log every minute: 5 minutes of silence = it stopped
BOOT_INI_TTL = 120          # seconds the start file (with the password) may live
NO_SIGNIN = 240             # seconds after a start with no sign-in and no word from the broker: the member is told to check the server
RESTART_BACKOFF = [10, 30, 60, 300, 900]

state = {}                  # account id -> {"proc", "started", "fails", "next", "status", "ini"}
NY = ZoneInfo("America/New_York")


def fx_paused():
    """No prices from Friday 17:00 to Sunday 17:00 New York time, at the daily rollover around 17:00, nor on 25 Dec and
    1 Jan - and the EA's "MM alive" line only comes with prices (it runs on MT5's server clock), so its log is quiet
    then by design. 23 Oct 2026: the demo was restarted as "stopped answering" minutes after Friday's close. Each window
    runs on until prices have been back for EA_QUIET."""
    t = datetime.now(NY)
    m, wd, back = t.hour * 60 + t.minute, t.weekday(), 17 * 60 + 15 + EA_QUIET // 60
    # 25 Dec and 1 Jan are trading days shut from the evening before to that evening, New York time. 25 Dec 2026: the rule began at midnight, so
    # from Christmas Eve's 17:20 to midnight every MT5 was restarted again and again as "stopped answering" (86 messages to three members).
    e = t + timedelta(hours=7, minutes=5)
    if (e.month, e.day) in ((12, 25), (1, 1)) or ((t.month, t.day) in ((12, 25), (1, 1)) and m < back):
        return True
    if wd == 5 or (wd == 4 and m >= 16 * 60 + 55) or (wd == 6 and m < back):
        return True
    return 16 * 60 + 55 <= m < back


def late_open():
    """The first hour of the week (Sunday 17:20 to 18:20 New York time): some brokers send prices an hour after the rest. 27 Dec 2026:
    TTTMarkets began at 18:00, and both its MT5s were restarted every 5 minutes until then as "stopped answering"."""
    t = datetime.now(NY)
    return t.weekday() == 6 and t.hour * 60 + t.minute < 18 * 60 + 20


def ea_age(ad):
    """Seconds since the EA last wrote to its log. None: no log."""
    el = glob.glob(os.path.join(ad, "MQL5", "logs", "*.log"))
    return (time.time() - max(os.path.getmtime(f) for f in el)) if el else None


def ea_alive(ad, s):
    """The EA writes its line now, not only the one it writes when it starts: its broker is sending prices."""
    q = ea_age(ad)
    return time.time() - s.get("started", 0) > EA_QUIET and q is not None and q < 120


def peer_alive(acc):
    """Another account on the same broker server has a working EA: prices are coming, so a silent one here is its own trouble."""
    return any(o.get("server") == acc["server"] and o.get("adir") and ea_alive(o["adir"], o)
               for k, o in state.items() if k != acc["id"])


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def api(method, body=None, query=""):
    req = urllib.request.Request(URL + query, method=method, data=None if body is None else json.dumps(body).encode(),
                                 headers={"x-agent-key": KEY, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.loads(r.read().decode())


def report(acc, status, msg=""):
    """A change goes at once; the same state again each minute - status_at is the heartbeat nudge-cron watches."""
    s = state.setdefault(acc["id"], {})
    same = s.get("status") == (status, msg)
    if same and time.time() - s.get("sent_at", 0) < HEARTBEAT:
        return
    try:
        api("POST", {"host": HOST, "id": acc["id"], "status": status, "msg": msg})
        s["status"], s["sent_at"] = (status, msg), time.time()
        if not same:
            log(acc["login"], status, msg)
    except Exception as e:
        log("report failed", acc["login"], e)


def decrypt(b64):
    return PRIV.decrypt(base64.b64decode(b64), padding.OAEP(mgf=padding.MGF1(algorithm=hashes.SHA256()),
                                                            algorithm=hashes.SHA256(), label=None)).decode()


def safe(s):
    return re.sub(r"[^A-Za-z0-9_.-]", "_", str(s))[:64]


def prefix_of(acc):
    """One Wine prefix per MT5 account (23 Oct 2026). Two MT5s in one prefix share its virtual desktop, which lives on
    the first one's screen: the second (his 70K beside the demo) died at every start with an X "BadWindow" error."""
    return os.path.join(MEMBERS, "%s.%s" % (safe(acc["user"]), safe(acc["login"])))


def common_of(acc):
    return os.path.join(MEMBERS, "%s.common" % safe(acc["user"]))


def adir_of(acc):
    return os.path.join(prefix_of(acc), "drive_c", "ST", safe(acc["login"]))


def as_st(cmd):
    subprocess.run(["chown", "-R", "st:st"] + cmd, check=False)


def utf16(path, text):
    with open(path, "wb") as f:
        f.write(b"\xff\xfe" + text.replace("\n", "\r\n").encode("utf-16-le"))


def inputs(acc, e):
    """The EA's inputs: the sync token, App trading, and the settings this account's EA last reported on that symbol -
    from the PC it ran on before, or from this server (23 Oct 2026, "settings follow the account": a fresh MT5 has none
    of the panel's saved state, and the EA would start on factory risk). Partial-close shares live only in the panel."""
    ln = ["InpSyncToken=%s" % (acc.get("token") or ""), "InpAppTrade=%s" % ("true" if acc.get("app_trading") else "false")]
    e = e or {}
    num = lambda k: (float(e[k]) if isinstance(e.get(k), (int, float)) or re.match(r"^-?\d+(\.\d+)?$", str(e.get(k, ""))) else None)
    yes = lambda k: ("true" if e.get(k) in (True, "true", 1) else "false") if k in e else None
    pick = {
        "InpRiskMode": {"percent": 0, "amount": 1, "lots": 2}.get(e.get("risk_mode")),
        "InpRiskPercent": num("risk_percent"), "InpRiskAmount": num("risk_amount"), "InpFixedLot": num("fixed_lot"),
        "InpMinSLpips": num("sl_min"), "InpMaxSLpips": num("sl_max"),
        "InpTPMode": {"rr": 0, "pips": 1}.get(e.get("tp_mode")), "InpTP_On": yes("tp_on"),
        "InpTP_Val": num("tp_value"), "InpTP_Pct": num("tp_close_pct"),
        "InpUseBE": yes("be_on"), "InpBE_RR": num("be_trigger_r"),
        "InpBE_OffMode": {"pips": 0, "rr": 1}.get(e.get("be_offset_mode")), "InpBE_Offset": num("be_offset"),
        "InpMaxTradesDay": (int(num("max_trades_day")) if num("max_trades_day") is not None else None),
    }
    for k, v in pick.items():
        if v is not None:
            ln.append("%s=%s" % (k, ("%g" % v) if isinstance(v, float) else v))
    return ln


def symbols(acc):
    """The charts to open: the member's own list when they chose one (cloud_mt5.symbols, 23 Oct 2026 - his 70K got a
    BTCUSD chart he had closed on his PC), each with that symbol's last settings or else the account's; otherwise every
    symbol the account's EA ran on in the last 30 days (cloud-agent's "eas"), each with its own settings, plus any symbol
    named for it in /etc/st-agent/extra-symbols.json ({"<login>": ["XAUUSD"]}); else EURUSD."""
    own = acc.get("symbols")
    if own:
        by = {x.get("symbol"): x.get("settings") for x in (acc.get("eas") or [])}
        return [(sym, by.get(sym) or acc.get("ea")) for sym in own]
    out = [(x.get("symbol"), x.get("settings")) for x in (acc.get("eas") or []) if x.get("symbol")]
    try:
        extra = json.load(open("/etc/st-agent/extra-symbols.json")).get(str(acc["login"]), [])
    except Exception:
        extra = []
    for sym in extra:
        if sym not in [o[0] for o in out]:
            out.append((sym, None))
    return out or [("EURUSD", acc.get("ea"))]


CHART = r"""<chart>
id=%(id)d
symbol=%(sym)s
period_type=0
period_size=15
scale=4
mode=1
grid=0
volume=0
scroll=1
shift=1
ohlc=0
tradelines=1
tradehistory=1
windows_total=1

<expert>
name=MinimalistManager
path=Experts\SessionTerminal\MinimalistManager.ex5
expertmode=1
<inputs>
%(inputs)s
</inputs>
</expert>

<window>
height=100.000000
objects=0

<indicator>
name=Main
path=
apply=1
show_data=1
scale_inherit=0
scale_line=0
scale_line_percent=50
scale_line_value=0.000000
scale_fix_min=0
scale_fix_min_val=0.000000
scale_fix_max=0
scale_fix_max_val=0.000000
expertmode=0
fixed_height=-1
</indicator>
</window>
</chart>
"""


def write_profile(acc, ad):
    """MT5's chart set for this account, written fresh before every start: one M15 chart per symbol, each with the EA
    and that symbol's settings (multi-symbol, 23 Oct 2026). Charts opened by a start file were saved and piled up - one
    more EURUSD chart per restart - so the start file opens none now; MT5 opens this set (ProfileLast)."""
    pd = os.path.join(ad, "MQL5", "Profiles", "Charts", PROFILE)
    shutil.rmtree(pd, ignore_errors=True)
    os.makedirs(pd, exist_ok=True)
    for i, (sym, e) in enumerate(symbols(acc)):
        utf16(os.path.join(pd, "chart%02d.chr" % (i + 1)),
              CHART % {"id": 133846014025810000 + i + 1, "sym": sym, "inputs": "\n".join(inputs(acc, e))})


def write_template(acc, ad):
    """The template EA 9.14 opens a new chart with, when Live Charts shows a symbol this MT5 has no chart for (24 Oct 2026, Nestor:
    "make it seamless"): the EA with the account's sync token, App trading and its settings - the same block as each chart of
    the set. Kept current every tick (only written when it changes): a token or setting changed since the last start."""
    td = os.path.join(ad, "MQL5", "Profiles", "Templates")
    sym = (symbols(acc) or [("EURUSD", None)])[0][0]
    text = CHART % {"id": 133846014025810000, "sym": sym, "inputs": "\n".join(inputs(acc, acc.get("ea")))}
    path = os.path.join(td, TEMPLATE_EA)
    want = b"\xff\xfe" + text.replace("\n", "\r\n").encode("utf-16-le")
    try:
        if open(path, "rb").read() == want:
            return False
    except FileNotFoundError:
        pass
    os.makedirs(td, exist_ok=True)
    with open(path, "wb") as f:
        f.write(want)
    as_st([path])
    return True


def charts_open(acc, since):
    """The symbols this MT5 has a chart for, as EA 9.14 writes them (MQL5\\Files\\stcloud_charts.txt) when it opens one - only
    if written since this terminal started."""
    f = os.path.join(adir_of(acc), "MQL5", "Files", "stcloud_charts.txt")
    try:
        if os.path.getmtime(f) < since:
            return set()
        first = open(f, "rb").read().decode("latin-1", "ignore").splitlines()[0]
        return {x.strip() for x in first.split(",") if x.strip()}
    except Exception:
        return set()


def chart_plan(have, want, opened, first_at, now, paused):
    """What a change to the account's chart list needs (24 Oct 2026): 'same' (nothing new), 'record' (removed only - left
    for the next start - or every new symbol already opened by the EA itself), 'wait' (a new symbol: the EA gets
    CHART_GRACE seconds to open it - the app asks both at once), 'restart' (still missing: MT5 opens its chart set at start;
    not while prices are stopped, as an EA before 9.12 started without a fresh price sent its candles minutes late)."""
    new = [x for x in want if x not in have]
    if not new:
        return "same" if list(want) == list(have) else "record"
    if all(x in opened for x in new):
        return "record"
    if paused:
        return "wait"
    if first_at is None or now - first_at < CHART_GRACE:
        return "wait"
    return "restart"


def prepare(acc):
    """The member's prefix and this account's portable MT5, EA and preset."""
    pre = prefix_of(acc)
    if not os.path.isdir(pre):
        os.makedirs(MEMBERS, exist_ok=True)
        shutil.rmtree(pre + ".tmp", ignore_errors=True)
        subprocess.run(["cp", "-a", TEMPLATE, pre + ".tmp"], check=True)      # a half copy is never taken for a prefix
        os.rename(pre + ".tmp", pre)
        as_st([pre])
    link_common(acc, pre)
    ad = adir_of(acc)
    if not os.path.isdir(ad):
        os.makedirs(os.path.dirname(ad), exist_ok=True)
        subprocess.run(["cp", "-a", os.path.join(pre, "drive_c", "Program Files", "MetaTrader 5"), ad], check=True)
    # MT5's own settings, saved once through its Options window on this host (23 Oct 2026): Algo Trading on, the two
    # "disable when changed" boxes off, and the EA's two web addresses - which MT5 only accepts in its own encrypted form,
    # so they cannot be written by hand. And the brokers' server lists (FTMO's), without which a fresh MT5 can't find
    # the account's server. Seeded into an account that lacks them (a prefix copied before the template had them).
    cfg = os.path.join(ad, "Config")
    os.makedirs(cfg, exist_ok=True)
    ci = os.path.join(cfg, "common.ini")
    try:
        has = os.path.exists(ci) and "WebRequestUrl=" in open(ci, "rb").read().decode("utf-16-le", "ignore")
    except Exception:
        has = False
    if not has and os.path.exists(SEED_COMMON):
        shutil.copyfile(SEED_COMMON, ci)
    set_maxbars(ci)
    # The server list (25 Oct 2026, other brokers than FTMO): MT5 finds a server only by this list - with FTMO's alone, an
    # ICMarketsSC-Demo account never even tried to connect (tested on uk1). An MT5 that has never run here gets the full list;
    # one already running keeps its own (his 70K and the demo sign in with theirs), unless it is missing or smaller than FTMO's.
    sv = os.path.join(cfg, "servers.dat")
    seed = SEED_SERVERS if os.path.exists(SEED_SERVERS) else SEED_FTMO
    fresh = not glob.glob(os.path.join(ad, "logs", "*.log"))
    have = os.path.getsize(sv) if os.path.exists(sv) else 0
    small = os.path.exists(SEED_FTMO) and have < os.path.getsize(SEED_FTMO)
    if os.path.exists(seed) and (have == 0 or small or (fresh and have < os.path.getsize(seed))):
        shutil.copyfile(seed, sv)
    ex = os.path.join(ad, "MQL5", "Experts", "SessionTerminal")
    os.makedirs(ex, exist_ok=True)
    dst = os.path.join(ex, "MinimalistManager.ex5")
    src = os.path.join(EA_CANARY, "%s.ex5" % safe(acc["login"]))
    if not os.path.exists(src):
        src = EA_SRC
    if os.path.exists(src) and (not os.path.exists(dst) or open(dst, "rb").read() != open(src, "rb").read()):
        shutil.copyfile(src, dst)
    write_profile(acc, ad)
    write_template(acc, ad)
    as_st([os.path.join(pre, "drive_c", "ST")])
    return ad


MAXBARS = 100000000    # MT5's "Unlimited" in Tools > Options > Charts, as MT5 itself writes it (Nestor's own MT5, 24 Oct 2026)


def set_maxbars(path):
    """Max bars in chart: Unlimited, so the EA can read a year of 1-minute candles for Replay (Nestor, 24 Oct 2026: "raise max
    bars"; MT5's 100,000 is about 3 months of M1). Set before each start: MT5 writes the file back when it closes. Only that
    one line changes - the same file holds the EA's two web addresses in MT5's own encrypted form."""
    try:
        raw = open(path, "rb").read()
    except FileNotFoundError:
        return
    t = raw.decode("utf-16-le", "ignore").lstrip("\ufeff")
    want = "MaxBars=%d" % MAXBARS
    if re.search(r"(?m)^" + want + r"\r?$", t):
        return
    if re.search(r"(?m)^MaxBars=\d+", t):
        t = re.sub(r"(?m)^MaxBars=\d+", want, t)
    elif "[Charts]" in t:
        t = t.replace("[Charts]", "[Charts]\r\n" + want, 1)
    else:
        t = t.rstrip("\r\n") + "\r\n[Charts]\r\n" + want + "\r\n"
    with open(path, "wb") as f:
        f.write(b"\xff\xfe" + t.encode("utf-16-le"))


def link_common(acc, pre):
    """MT5's Common folder - where the copier's Lead and Follow EAs leave their files - is one folder per member,
    linked into each of the member's prefixes, so their accounts still find each other."""
    mq = os.path.join(pre, "drive_c", "users", "st", "AppData", "Roaming", "MetaQuotes")
    cm, shared = os.path.join(mq, "Terminal", "Common"), common_of(acc)
    if os.path.islink(cm):
        return
    os.makedirs(shared, exist_ok=True)
    if os.path.isdir(cm):                        # files written before the link: keep them
        subprocess.run(["cp", "-a", cm + "/.", shared], check=False)
        shutil.rmtree(cm)
    os.makedirs(os.path.dirname(cm), exist_ok=True)
    os.symlink(shared, cm)
    as_st([mq, shared])


def start_ini(acc, ad, password):
    p = os.path.join(ad, "st-start.ini")
    utf16(p, "\n".join([
        "[Common]", "Login=%s" % acc["login"], "Password=%s" % password, "Server=%s" % acc["server"],
        "NewsEnable=0", "ProxyEnable=0", "CertInstall=0",
        "[Experts]", "Enabled=1", "AllowLiveTrading=1", "AllowDllImport=0", "Account=0", "Profile=0",
        # no WebRequest lines here: MT5 keeps its allowed addresses encrypted in Config/common.ini (seeded by the agent),
        # and a plain list in the start file replaced them with nothing (23 Oct 2026)
        "[Charts]", "ProfileLast=%s" % PROFILE, "",
    ]))
    os.chmod(p, 0o600)
    subprocess.run(["chown", "st:st", p], check=False)
    return p


def running(login):
    """This account's MT5, if it runs - started by this agent or by an earlier run of it (MT5 outlives an agent restart)."""
    r = subprocess.run(["pgrep", "-u", "st", "-f", "drive_c/ST/%s/terminal64.exe" % safe(login)], capture_output=True, text=True)
    return [int(p) for p in r.stdout.split() if p.strip().isdigit()]


UPDATE_MAX = 180            # seconds MT5's own updater may take before it is ended and MT5 started again


def updating(login):
    """Seconds MT5's own updater has been at work for this account with MT5 itself not running, else None. A new build is put in at the next
    start: MT5 closes and its updater starts it again. Under Wine that updater can hang (24-25 Dec 2026, build 6410: Nestor's 1014648 was off
    for 18 hours, its hung updater keeping the launcher waiting and counted as a running MT5); started again, it gets there within a few tries."""
    def pids(pat):
        r = subprocess.run(["pgrep", "-u", "st", "-f", pat % safe(login)], capture_output=True, text=True)
        return [p for p in r.stdout.split() if p.isdigit()]
    up = pids(UPDATER)
    if not up or pids("^C:.ST.%s.terminal64.exe"):
        return None
    r = subprocess.run(["ps", "-o", "etimes=", "-p", ",".join(up)], capture_output=True, text=True)
    ages = [int(x) for x in r.stdout.split() if x.isdigit()]
    return max(ages) if ages else None


UPDATER = "liveupdate.terminal64.exe.*C:.ST.%s[ \"]"


def alive(acc):
    s = state.get(acc["id"]) or {}
    pr = s.get("proc")
    if pr is not None and pr.poll() is None:
        return True
    return bool(running(acc["login"]))       # adopted: never a second MT5 for one account


def launch(acc):
    s = state.setdefault(acc["id"], {"fails": 0, "next": 0})
    if time.time() < s.get("next", 0):
        return
    try:
        password = decrypt(acc["enc_password"])
    except Exception:
        report(acc, "error", "The password could not be read. Remove the account and add it again.")
        s["next"] = time.time() + 3600
        return
    ad = prepare(acc)
    ini = start_ini(acc, ad, password)
    password = None
    env = dict(os.environ, WINEPREFIX=prefix_of(acc), WINEARCH="win64", WINEDEBUG="-all",
               WINEDLLOVERRIDES="mscoree,mshtml=", TZ=acc.get("tz") or "Europe/London", HOME="/home/st", USER="st")
    win_ini = "C:\\ST\\%s\\st-start.ini" % safe(acc["login"])
    cmd = ["runuser", "-u", "st", "--", "env"] + ["%s=%s" % kv for kv in env.items() if kv[0] in
           ("WINEPREFIX", "WINEARCH", "WINEDEBUG", "WINEDLLOVERRIDES", "TZ", "HOME", "USER")] + \
          ["xvfb-run", "-a", "-s", "-screen 0 1280x800x24", "/opt/st/run-in-x.sh", WINE, os.path.join(ad, "terminal64.exe"), "/portable",
           "/config:" + win_ini]
    s["proc"] = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    s["started"], s["ini"], s["syms"] = time.time(), ini, [x[0] for x in symbols(acc)]
    report(acc, "starting", "MT5 is starting")


def journal_lines(ad, since=0):
    """This MT5's journal from its own start line on, newest last (UTF-16), however many days back that is - a connection
    that never drops logs "authorized on" once. 4 Nov 2026: an apt upgrade restarted this agent and two OneFunded MT5s, signed
    in the day before, were told to remove their account for 50 minutes. Only the dated files count: logs/ also holds
    metaeditor.log, which sorted last and took yesterday's place. since: when this agent started the MT5 itself - a newest
    file older than that is the MT5 before it, nothing of this start has been written yet."""
    files = sorted(f for f in glob.glob(os.path.join(ad, "logs", "*.log")) if re.fullmatch(r"\d{8}\.log", os.path.basename(f)))
    if files and os.path.getmtime(files[-1]) < since:
        return []
    out = []
    for f in reversed(files):
        try:
            lines = open(f, "rb").read().decode("utf-16-le", "ignore").splitlines()
        except Exception:
            continue
        for i in range(len(lines) - 1, -1, -1):
            if "\tTerminal\t" in lines[i] and " started for " in lines[i]:
                return lines[i:] + out
            if "\tTerminal\t" in lines[i] and "shutdown with" in lines[i]:   # the MT5 before it ended here: its sign-in is not this one's
                return lines[i + 1:] + out
        out = lines + out
    return out


def ever_signed(acc, ad):
    """This account's MT5 has signed in here at some time: any of its journals says so, not only today's and yesterday's."""
    login = str(acc["login"])
    for f in glob.glob(os.path.join(ad, "logs", "*.log")):
        try:
            text = open(f, "rb").read().decode("utf-16-le", "ignore")
        except Exception:
            continue
        if any(("authorized on" in l) and login in l for l in text.splitlines()):
            return True
    return False


def reseed(acc, ad, s):
    """27 Oct 2026: Nestor's OneFunded account was made at 20:22 with the server list of that day, which didn't have
    OneFunded-Trade; the firm was added to SEED_SERVERS later, and his MT5 only signed in once the new list was copied in by
    hand and MT5 started again. Now the agent does that itself: an MT5 that has NEVER signed in here, still not reaching its
    server, whose own servers.dat is older than SEED_SERVERS, gets the new list and is started again - once per list (the
    copy is newer than the list after it, and reseeded_for remembers it). An account that has ever signed in is never touched."""
    if s.get("ever_signed") or not os.path.exists(SEED_SERVERS):
        return False
    if ever_signed(acc, ad):
        s["ever_signed"] = True
        return False
    sv = os.path.join(ad, "Config", "servers.dat")
    listed = os.path.getmtime(SEED_SERVERS)
    if s.get("reseeded_for") == listed or (os.path.exists(sv) and os.path.getmtime(sv) >= listed):
        return False
    s["reseeded_for"] = listed
    try:
        shutil.copyfile(SEED_SERVERS, sv)
        subprocess.run(["chown", "st:st", sv], check=False)
    except Exception as e:
        log("server list not renewed", acc["login"], e)
        return False
    log("server list renewed", acc["login"], acc["server"])
    report(acc, "starting", "MT5's server list was updated: starting MT5 again for %s" % acc["server"])
    stop(acc)
    s["next"], s["fails"] = 0, 0                 # started again at the next tick, with no back-off
    return True


SEEK = "/opt/st/seek-server.sh"      # finds a broker's server in the throwaway MT5 (cloud/seek-server.sh)
SEEK_AGAIN = 6 * 3600                # a name not found is looked for again after this long
seeking = {}                         # server name, lower case -> {"proc", "at"}


def seek(acc):
    """A server MT5 doesn't know (4 Nov 2026, Troy's Tradeify; Nestor: "make sure when a user adds a new broker server the app works to
    find it and recognize it"). True while a search for it runs. When it grows the list, reseed() gives it to this account at the next look."""
    sv = str(acc["server"] or "")
    if not os.path.exists(SEEK) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 ._-]{1,63}", sv):
        return False
    e = seeking.get(sv.lower())
    if e and e["proc"].poll() is None:
        return True
    if e and time.time() - e["at"] < SEEK_AGAIN:
        return False
    log("looking for server", acc["login"], sv)
    seeking[sv.lower()] = {"proc": subprocess.Popen(["timeout", "300", "bash", SEEK, sv], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL), "at": time.time()}
    return True


def check(acc):
    s = state.get(acc["id"]) or {}
    ad = adir_of(acc)
    s["server"], s["adir"] = acc["server"], ad
    up = updating(acc["login"])
    if up is not None:
        report(acc, "starting", "MT5 is installing its own update.")
        if up > UPDATE_MAX:
            log(acc["login"], "updater hung for", up, "s: starting MT5 again")
            stop(acc)
            s["next"] = time.time() + 10
        return
    lines = journal_lines(ad, s.get("started", 0) if s.get("proc") else 0)   # no proc: adopted, its start line is all there is
    signed = any(("authorized on" in l) and str(acc["login"]) in l for l in lines)
    bad = next((l for l in reversed(lines[-200:]) if "authorization" in l.lower() and "failed" in l.lower()), None)
    if s.get("ini") and (signed or time.time() - s.get("started", 0) > BOOT_INI_TTL):
        try:
            os.remove(s["ini"])
        except FileNotFoundError:
            pass
        s["ini"] = None
    if bad and not signed:
        why = re.search(r"failed \(([^)]*)\)", bad)
        why = why.group(1) if why else "no reason given"
        if "invalid" in why.lower():
            report(acc, "error", "MT5 could not sign in (%s): check the login, password and server, then remove and add "
                                 "the account again." % why)
            stop(acc)
            s["next"] = time.time() + 6 * 3600
            return
        # the broker's own side - "Service is not available", "No connection" (his 70K on FTMO-Server4 the minute the
        # market closed, 23 Oct 2026): nothing wrong with the account, and MT5 keeps trying by itself, so leave it running
        report(acc, "starting", "%s is not letting anyone sign in right now (%s). MT5 keeps trying." % (acc["server"], why))
        return
    if not signed and s.get("started") and time.time() - s["started"] > NO_SIGNIN:
        # Never signed in and the broker said nothing (25 Oct 2026, other brokers than FTMO): most often a server this MT5
        # doesn't know (a broker missing from SEED_SERVERS - add it with cloud/seed-servers.sh) or a name typed differently.
        # Before, the account sat on "MT5 is starting" for good. MT5 keeps running and trying.
        if reseed(acc, ad, s):                   # a newer server list than its own copy: in, and MT5 started again
            return
        if not s.get("ever_signed") and seek(acc):   # not on the list: MT5's company search for it
            report(acc, "starting", "Looking for %s in MT5's broker search. This takes a minute or two." % acc["server"])
            return
        report(acc, "starting", "MT5 has not reached the server %s yet. Check it is written exactly as your broker shows it "
                                "(in MT5: File > Login to Trade Account), then remove the account and add it again." % acc["server"])
        return
    if signed:
        # the EA itself: it writes "MM alive" to its log every minute, so a log quiet for EA_QUIET means it stopped
        # (MT5 still signed in, nothing managing the trades) - say so and start MT5 again
        # - unless its broker isn't sending prices, when every EA there is quiet. Nothing here says which it is for sure, so each restart that
        # brings nothing back makes the next wait longer, and the member is told only when it lasts (28 Dec 2026, Nestor: "these alerts make
        # the app look broken").
        up_for, age = time.time() - s.get("started", 0), ea_age(ad)
        quiet = up_for if age is None else min(age, up_for)
        n = s.get("quiet_fails", 0)
        if ea_alive(ad, s):
            n = s["quiet_fails"] = 0
            s["quiet_since"], s["silent"] = None, False
        elif quiet > QUIET_WAIT[min(n, len(QUIET_WAIT) - 1)] and not fx_paused() and (not late_open() or peer_alive(acc)):
            s["quiet_since"] = s.get("quiet_since") or time.time()
            report(acc, "error", "The EA stopped answering; MT5 is being started again.")
            stop(acc)
            s["quiet_fails"] = n + 1
            s["next"] = time.time() + RESTART_BACKOFF[0]
            return
        elif n >= 2 and up_for > EA_QUIET and not fx_paused() and (peer_alive(acc) or time.time() - (s.get("quiet_since") or time.time()) > 3600):
            s["silent"] = True
        s["fails"] = 0
        if s.get("silent"):                      # told, and it stays told until the EA answers
            report(acc, "error", "No sign of the EA since MT5 was started again. If %s is open, check this account in MT5." % acc["server"])
            return
        if acc.get("leaving") and leave(acc, s, lines):
            return
        report(acc, "running", "Signed in on %s" % acc["server"])


def book(lines, login):
    """(positions, orders) the broker gave at this MT5's last connection, and whether anything traded on it since. None: not said yet."""
    who, last, traded = "'%s': " % login, None, False
    for l in lines:
        if who not in l:
            continue
        m = re.search(r"terminal synchronized with .*: (\d+) positions?, (\d+) orders?", l)
        if m:
            last, traded = (int(m.group(1)), int(m.group(2))), False
        elif "\tTrades\t" in l:
            traded = True
    return last, traded


def leave(acc, s, lines):
    """An account archived in the journal for a day (22 Dec 2026, supabase/cloud_tidy.sql): out of the cloud once nothing is open on it.
    Only the broker's own word counts, fresh: MT5 is started once more (a trade made on a phone isn't in its log) and its first line
    after signing in must say 0 positions, 0 orders. Anything open: it stays and is asked again a day later. True = handled here."""
    now = time.time()
    last, traded = book(lines, acc["login"])
    if s.get("leave_ask"):
        if last is None:
            return False                         # signed in, the broker's count not written yet
        s["leave_ask"] = None
        if last == (0, 0) and not traded:
            try:
                r = api("POST", {"op": "gone", "host": HOST, "id": acc["id"]})
            except Exception as e:
                log("leave failed", acc["login"], e)
                r = {}
            if r.get("gone"):
                log("left the cloud, archived", acc["login"])
                stop(acc)                        # the row is gone: the next tick deletes its folder
                return True
        s["leave_next"] = now + 86400
        return False
    if now < s.get("leave_next", 0) or fx_paused():
        return False
    if last is not None and last != (0, 0) and not traded:
        s["leave_next"] = now + 3600             # the broker said something is open, and nothing has closed it here
        return False
    log("archived: asking the broker what is open", acc["login"])
    stop(acc)
    s["leave_ask"] = True
    return True


def stop(acc_or_id, wipe_dir=None):
    aid = acc_or_id["id"] if isinstance(acc_or_id, dict) else acc_or_id
    s = state.get(aid) or {}
    pr = s.get("proc")
    if pr is not None and pr.poll() is None:
        try:
            os.killpg(pr.pid, signal.SIGTERM)
            pr.wait(timeout=20)
        except Exception:
            try:
                os.killpg(pr.pid, signal.SIGKILL)
            except Exception:
                pass
    s["proc"] = None
    if s.get("login"):                         # also one adopted from an earlier run of the agent: its whole group
        end_groups(mt5_groups(s["login"]))
        subprocess.run(["pkill", "-u", "st", "-f", "drive_c/ST/%s/terminal64.exe" % safe(s["login"])], check=False)
        subprocess.run(["pkill", "-u", "st", "-f", "C:.ST.%s.terminal64.exe" % safe(s["login"])], check=False)
    if s.get("ini"):
        try:
            os.remove(s["ini"])
        except FileNotFoundError:
            pass
    if wipe_dir:
        wine_down(wipe_dir)
        subprocess.run(["pkill", "-f", wipe_dir], check=False)
        shutil.rmtree(wipe_dir, ignore_errors=True)


def mt5_groups(login):
    """The process groups an account's MT5 runs in. launch() starts each in a group of its own (xvfb-run, the screen, its
    window manager, MT5), so ending the group ends all of it. Ending MT5 by name alone also hit xvfb-run, whose command
    line names terminal64.exe, before it could close its screen: 7 empty screens were left on uk1 by 24 Oct 2026."""
    out = set()
    for pat in ("drive_c/ST/%s/terminal64.exe", "C:.ST.%s.terminal64.exe", UPDATER):   # its updater runs in a group of its own
        r = subprocess.run(["pgrep", "-u", "st", "-f", pat % safe(login)], capture_output=True, text=True)
        for pid in r.stdout.split():
            try:
                g = os.getpgid(int(pid))
            except Exception:
                continue
            if g > 1 and g != os.getpgrp():
                out.add(g)
    return out


def end_groups(groups, wait=20):
    for g in groups:
        try:
            os.killpg(g, signal.SIGTERM)
        except ProcessLookupError:
            pass
    t = time.time() + wait
    while groups and time.time() < t:
        groups = {g for g in groups if group_alive(g)}
        time.sleep(0.5)
    for g in groups:
        try:
            os.killpg(g, signal.SIGKILL)
        except ProcessLookupError:
            pass


def group_alive(g):
    """Any process of the group still running. A zombie (ended, not yet reaped by its parent) doesn't count: killpg(g, 0)
    still succeeds for one."""
    r = subprocess.run(["ps", "-e", "-o", "pgid=,stat="], capture_output=True, text=True)
    return any(f[0] == str(g) and not f[1].startswith("Z") for f in (ln.split() for ln in r.stdout.splitlines()) if len(f) == 2)


def wine_down(prefix):
    """A removed account's Wine (its wineserver, services, plugplay...): about 120 MB that outlived the folder before."""
    if os.path.isdir(os.path.join(prefix, "drive_c")):
        subprocess.run(["runuser", "-u", "st", "--", "env", "WINEPREFIX=" + prefix, os.path.join(os.path.dirname(WINE), "wineserver"),
                        "-k"], check=False, timeout=30)


def sweep():
    """Insurance for the leak mt5_groups() fixes: a screen whose launcher is gone (its Xvfb is the init's child) and with
    nothing but the screen and its window manager left in the group, for 5 minutes, is closed."""
    r = subprocess.run(["ps", "-u", "st", "-o", "pid=,ppid=,pgid=,etimes=,comm="], capture_output=True, text=True)
    groups = {}
    for ln in r.stdout.splitlines():
        f = ln.split(None, 4)
        if len(f) == 5 and f[2].isdigit():
            groups.setdefault(int(f[2]), []).append((int(f[1]), int(f[3]), f[4].strip()))
    for g, ps in groups.items():
        if g > 1 and g != os.getpgrp() and {x[2] for x in ps} <= {"Xvfb", "openbox"} and \
                any(x[2] == "Xvfb" and x[0] == 1 and x[1] > 300 for x in ps):
            try:
                os.killpg(g, signal.SIGTERM)
                log("closed a leftover screen, group", g)
            except ProcessLookupError:
                pass


def tick():
    accounts = api("GET", query="?host=" + HOST).get("accounts", [])
    want = {a["id"]: a for a in accounts}
    for aid in list(state):
        if aid not in want:                      # removed by the member: stop and delete everything of it
            d = state[aid].get("dir")
            stop(aid, wipe_dir=d)
            state.pop(aid, None)
            log("removed", aid)
    for a in accounts:
        s = state.setdefault(a["id"], {"fails": 0, "next": 0})
        s["dir"], s["login"] = prefix_of(a), a["login"]
        if not alive(a):
            if s.get("proc") is not None:        # it was running and stopped: back off before the next start
                s["fails"] = s.get("fails", 0) + 1
                s["next"] = time.time() + RESTART_BACKOFF[min(s["fails"] - 1, len(RESTART_BACKOFF) - 1)]
                s["proc"] = None
            if s.get("ini"):                     # MT5 died before signing in: its start file (the password) goes now,
                try:                             # not at the next start - check() only runs for a live MT5
                    os.remove(s["ini"])
                except FileNotFoundError:
                    pass
                s["ini"] = None
            launch(a)
        else:
            s.setdefault("started", time.time())  # adopted after an agent restart: the EA gets the same grace as a fresh start
            try:
                write_template(a, adir_of(a))   # EA 9.14's template, current (a terminal adopted after an agent restart too)
            except Exception as e:
                log("template failed", a["login"], e)
            want = [x[0] for x in symbols(a)]
            plan = chart_plan(s.setdefault("syms", want), want, charts_open(a, s.get("started", 0) - 5) if want != s["syms"] else set(),
                              s.get("syms_new_at"), time.time(), fx_paused())
            if plan == "wait":
                s.setdefault("syms_new_at", time.time())
            else:
                s.pop("syms_new_at", None)
            if plan == "record":
                s["syms"] = want          # the EA opened it itself (9.14), or a chart was taken off the list: no restart
            elif plan == "restart":
                # a new chart the EA couldn't open itself (before 9.14): MT5 opens its chart set at start, so start it again
                report(a, "starting", "Opening your new charts")
                stop(a)
                s["syms"] = want
                continue
            check(a)
    # anything else under members/ - a removed account's prefix, the Common folder of a member with no account left
    keep = {prefix_of(a) for a in accounts} | {common_of(a) for a in accounts} | {x.get("dir") for x in state.values()}
    for d in glob.glob(os.path.join(MEMBERS, "*")):
        if d not in keep:
            wine_down(d)
            subprocess.run(["pkill", "-f", d], check=False)
            shutil.rmtree(d, ignore_errors=True)
            log("folder removed", d)
    sweep()


def hello():
    """Registers this server in cloud_hosts at its first start (24 Oct 2026, cloud/new-host.sh): its id, region, public key
    and the places its memory holds - each MT5 + EA takes ~650 MB all-in, 1.5 GB is kept for the system. A known server is
    left as it is; a different key for its id is refused (the stored passwords are sealed with the old one)."""
    try:
        pub = base64.b64encode(PRIV.public_key().public_bytes(serialization.Encoding.DER,
                                                              serialization.PublicFormat.SubjectPublicKeyInfo)).decode()
        mb = int(re.search(r"MemTotal:\s+(\d+)", open("/proc/meminfo").read()).group(1)) // 1024
        r = api("POST", {"op": "hello", "host": HOST, "region": CFG.get("region") or HOST, "public_key": pub,
                         "capacity": max(1, (mb - 1500) // 680)})
        log("hello:", json.dumps(r))
    except Exception as e:
        log("hello failed:", e)


def main():
    log("st-agent up, host", HOST)
    hello()
    while True:
        try:
            tick()
        except Exception as e:
            log("tick failed:", e)
        time.sleep(POLL)


if __name__ == "__main__":
    main()
