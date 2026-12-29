// ============================================================
//  Session Terminal : nudge-cron  (Supabase Edge Function)
//
//  The red-news timer for phone nudges (2 Oct 2026). pg_cron calls this every minute while a
//  high-impact release is under an hour away (the job checks calendar_events first, so a quiet
//  day costs nothing). For every member a push can reach it raises what the app's own 20 s timer
//  raises on screen - "red news in 15 min" (news_soon) and "still in a trade before red news"
//  (news_hold) - waits for an open window to claim it, and pushes the rest. See ../_shared/nudges.ts.
//
//  Since 12 Oct 2026 the same job also runs while a red release's figure is fresh, and this announces it
//  (news_out: actual, forecast, previous; news_fix: a corrected figure). { mode:"results" } runs only that
//  part - actuals-quick calls it the moment it has written a figure.
//
//  { mode:"cloud" } (23 Oct 2026): cloud MT5's alarm - a server gone quiet, an EA stopped, one running again
//  (cloudWatch below; st_minute_tick calls it only when st_cloud_watch_due() says there is something to tell).
//  Since 24 Oct 2026 also the admin's: the servers 80% full, then full (fleetWatch).
//
//  { mode:"idle" } (29 Dec 2026): a prop firm account about to be closed for inactivity (st_idle_tick, hourly, only when one is due).
//
//  Guarded by the x-cron-key header (NUDGE_CRON_KEY, also in the vault for the pg_cron job).
//  Deploy with "Verify JWT" OFF.
//
//  { mode:"dry", user, what, ticket, rows?, now? } judges one event for one member and returns the
//  nudges it would send, without claiming or sending anything - for testing the rules on real data.
// ============================================================

import { createClient } from "jsr:@supabase/supabase-js@2";
import { afterAlert, afterBE, afterClose, afterCloseTrade, afterEaChange, afterLock, afterOpen, afterPartial, afterRisk, afterWiden, checkNoStop, deliver, idleTick, newsTick, resultsTick, sendPush, setDry } from "../_shared/nudges.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

Deno.serve(async (req) => {
  const key = Deno.env.get("NUDGE_CRON_KEY");
  if (!key || req.headers.get("x-cron-key") !== key) return json({ error: "forbidden" }, 403);
  // deno-lint-ignore no-explicit-any
  let body: any = {};
  try { body = await req.json(); } catch (_) { body = {}; }
  // A real test notification to one member, through the same path as a nudge (prefs, quiet hours, every device).
  if (body && body.mode === "test" && body.user) {
    const es = body.lang === "es";
    const text = es ? "Prueba de Session Terminal: los avisos en el móvil funcionan." : "Session Terminal test: phone nudges are working.";
    const out = await deliver(admin, String(body.user), body.kind === "trade" ? "trade" : "nudge", [{ rule: "test", key: "test:" + Date.now(), text }], es, 0);
    return json({ test: true, out }, 200);
  }
  if (body && body.mode === "dry") {
    setDry(true, Array.isArray(body.rows) ? body.rows : [], body.now, body.snap, Array.isArray(body.events) ? body.events : undefined);
    try {
      const u = String(body.user || ""), t = Number(body.ticket);
      const fn = ({ open: afterOpen, risk: afterRisk, widen: afterWiden, no_stop: checkNoStop, close: afterClose, trade: afterCloseTrade, be: afterBE } as Record<string, typeof afterOpen>)[String(body.what)];
      const out = body.what === "idle" ? await idleTick(admin, body.now ? new Date(body.now).toISOString() : undefined)
        : body.what === "news" ? await newsTick(admin)
        : body.what === "results" ? await resultsTick(admin, u || undefined)
        : body.what === "lock" ? await afterLock(admin, u, t, !!body.first)
        : body.what === "partial" ? await afterPartial(admin, u, t, Number(body.deal) || 1, Number(body.pct) || 0, Number(body.r) || 0, Number(body.pnl) || 0)
        : body.what === "alert" ? await afterAlert(admin, u, String(body.id || ""), Number(body.px), String(body.zx || ""))
        : body.what === "ea" ? await afterEaChange(admin, u, Number(body.logId) || 1, body.before, body.after, Number(body.at) || Date.now())
        : (fn ? await fn(admin, u, t) : "unknown what");
      return json({ dry: true, out: out ?? null }, 200);
    } catch (e) {
      return json({ error: String(e && (e as Error).stack || e) }, 500);
    } finally { setDry(false); }
  }
  try {
    if (body && body.mode === "results") return json(await resultsTick(admin), 200);
    if (body && body.mode === "idle") return json(await idleTick(admin), 200);
    if (body && body.mode === "cloud") return json(await cloudWatch(), 200);
    // Both wait for an open window to claim what it showed, so they run side by side.
    const [news, results] = await Promise.all([newsTick(admin), resultsTick(admin)]);
    return json({ ...news, ...results }, 200);
  } catch (e) {
    console.error("nudge-cron", String(e && (e as Error).stack || e));
    return json({ error: "failed" }, 500);
  }
});

// The server agent reports in English (cloud/agent/st_agent.py): its words for a Spanish member (22 Dec 2026). The app has the same (window.__stCloudMsg).
function cloudMsgEs(m: string): string {
  const s = String(m || ""), x = (re: RegExp) => s.match(re) || [];
  let g = x(/^MT5 could not sign in \((.*)\):/);
  if (g[0]) return `MT5 no pudo iniciar sesión (${/^invalid account$/i.test(g[1]) ? "cuenta no válida" : g[1]}): revisa el login, la contraseña y el servidor; después quita la cuenta y vuelve a añadirla.`;
  if (/^The EA stopped answering/.test(s)) return "El EA dejó de responder; MT5 se está reiniciando.";
  g = x(/^No sign of the EA since MT5 was started again\. If (.+) is open/); if (g[0]) return `El EA no da señales desde que se reinició MT5. Si ${g[1]} está abierto, revisa esta cuenta en MT5.`;
  if (/^The password could not be read/.test(s)) return "No se pudo leer la contraseña. Quita la cuenta y vuelve a añadirla.";
  if (/^MT5 is starting/.test(s)) return "MT5 está arrancando.";
  if (/^MT5 is installing its own update/.test(s)) return "MT5 está instalando su propia actualización.";
  if (/^Opening your new charts/.test(s)) return "Abriendo tus gráficos nuevos.";
  g = x(/server list was updated: starting MT5 again for (.+)$/); if (g[0]) return `Lista de servidores actualizada: reiniciando MT5 para ${g[1]}.`;
  g = x(/^(.+) is not letting anyone sign in right now \((.*)\)/); if (g[0]) return `${g[1]} no deja iniciar sesión a nadie ahora mismo (${g[2]}). MT5 sigue intentándolo.`;
  g = x(/^Looking for (.+) in MT5's broker search/); if (g[0]) return `Buscando ${g[1]} en el buscador de brókers de MT5. Tarda un minuto o dos.`;
  g = x(/^MT5 has not reached the server (.+) yet\./); if (g[0]) return `MT5 aún no ha llegado al servidor ${g[1]}. Comprueba que está escrito exactamente como lo muestra tu bróker (en MT5: Archivo > Conectar a cuenta de trading), quita la cuenta y añádela otra vez.`;
  return s;
}

/* Cloud MT5's alarm (23 Oct 2026, Nestor: "yes start 2"). st_minute_tick posts { mode:"cloud" } only when
   st_cloud_watch_due() finds something to say. The server's agent reports each account every minute, so a status
   older than 10 minutes (4 until 28 Dec 2026) means the server (or its agent) stopped; 'error' is the agent's own report (the EA went
   quiet, MT5 couldn't sign in); and a member who was told is told again when it runs once more. One push per
   incident (alert_state), kind "cloud": always sent, except in the member's quiet hours. */
const LASTS = 10 * 60000;
async function cloudWatch() {
  const now = Date.now(), out: string[] = [];
  const { data: rows } = await admin.from("cloud_mt5").select("id,user_id,login,server,status,status_msg,status_at,created_at,alert_state,down_since");
  // accounts that left by themselves (22 Dec 2026, supabase/cloud_tidy.sql): told once
  const { data: left } = await admin.from("cloud_mt5_removed").select("id,user_id,login,reason").is("told_at", null).order("id").limit(20);
  const users = [...new Set([...(rows || []), ...(left || [])].map((r) => r.user_id))];
  const lang: Record<string, string> = {}, tz: Record<string, string> = {};
  if (users.length) {
    const { data: js } = await admin.from("journals").select("user_id,lang:data->settings->>lang,tz:data->settings->>tz").in("user_id", users);
    (js || []).forEach((j: { user_id: string; lang: string | null; tz: string | null }) => { lang[j.user_id] = j.lang || "en"; tz[j.user_id] = j.tz || "Europe/London"; });
  }
  for (const r of rows || []) {
    // 28 Dec 2026, Nestor: "these alerts make the app look broken": a stop the server puts right by itself is not told, only one that is
    // still there after 10 minutes. The same rule is in st_cloud_watch_due().
    const healing = /^The EA stopped answering/.test(r.status_msg || "") && !(r.down_since && now - Date.parse(r.down_since) > LASTS);
    const es = lang[r.user_id] === "es", at = Date.parse(r.status_at || r.created_at) || 0;
    const hm = new Date(at).toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit", timeZone: tz[r.user_id] || "Europe/London" });
    let next: string | null | undefined, title = "", text = "";
    if ((r.status === "running" || r.status === "starting") && now - at > LASTS && r.alert_state !== "down") {
      next = "down";
      title = es ? `MT5 ${r.login} en la nube no responde` : `Cloud MT5 ${r.login} isn't answering`;
      text = es ? `Última noticia a las ${hm}. Los gráficos en vivo, operar desde la app y los avisos de esta cuenta pueden no funcionar hasta que vuelva. Te avisamos cuando vuelva.`
                : `Last heard from at ${hm}. Live charts, trading from the app and nudges for this account may be off until it's back. You'll get a message when it is.`;
    } else if (r.status === "error" && r.alert_state !== "error" && !healing) {
      next = "error";
      title = es ? `MT5 ${r.login} en la nube: un problema` : `Cloud MT5 ${r.login}: a problem`;
      text = (es ? cloudMsgEs(r.status_msg) : r.status_msg) || (es ? "Mira Ajustes > Cuentas." : "See Settings > Accounts.");
    } else if (r.alert_state && r.status === "running" && now - at < 2 * 60000) {
      next = null;
      title = es ? `MT5 ${r.login} en la nube funciona otra vez` : `Cloud MT5 ${r.login} is running again`;
      text = es ? `Conectada en ${r.server} y con el EA activo.` : `Signed in on ${r.server}, with the EA back on.`;
    }
    if (next === undefined) continue;
    const res = await sendPush(admin, r.user_id, "cloud", title, text, "st-cloud-" + r.login);
    await admin.from("cloud_mt5").update({ alert_state: next, alert_at: new Date().toISOString() }).eq("id", r.id);
    out.push(`${r.login} ${next || "ok"}=${res}`);
  }
  for (const g of left || []) {
    const es = lang[g.user_id] === "es";
    await admin.from("cloud_mt5_removed").update({ told_at: new Date().toISOString() }).eq("id", g.id);   // before the push: never twice
    const title = es ? `MT5 ${g.login} ya no está en la nube` : `MT5 ${g.login} is off the cloud`;
    const text = g.reason === "refused"
      ? (es ? "Tu bróker rechazó su login durante 7 días. Tu diario se queda como está. ¿Cambiaste la contraseña? Vuelve a añadirla en Ajustes > Cuentas."
            : "Your broker refused its login for 7 days. Your journal stays as it is. Changed the password? Add it again in Settings > Accounts.")
      : (es ? "La cuenta está archivada y no tenía nada abierto. Tu diario se queda como está." : "The account is archived and had nothing open. Your journal stays as it is.");
    out.push(`${g.login} left=${await sendPush(admin, g.user_id, "cloud", title, text, "st-cloud-" + g.login)}`);
  }
  return { cloud: out, fleet: await fleetWatch() };
}

/* The servers filling up (24 Oct 2026, Nestor: "a phone alert when a server is about 80% full"). Counted over every active
   server, since a new account goes to whichever has room (st_cloud_pick_host): the admin hears once at 80% ("time to add
   a server") and once when full (members then see "the cloud is full"). The level told drops back quietly once the
   fleet is 10 points under it - a new server, removed accounts - so the next rise is told again. */
const ADMIN_EMAIL = "be.o2@hotmail.com";   // as st_is_admin()
async function fleetWatch() {
  const { data } = await admin.rpc("st_cloud_fleet");
  const f = data && data[0];
  if (!f) return "no fleet";
  if (f.level < f.told && f.used * 100 < f.cap * (f.told - 10)) {
    await admin.from("cloud_alerts").update({ level: f.level, at: new Date().toISOString() }).eq("id", "fleet");
    return `reset ${f.told}->${f.level} (${f.used}/${f.cap})`;
  }
  if (f.level <= f.told) return `quiet ${f.used}/${f.cap}`;
  const { data: me } = await admin.from("profiles").select("id").ilike("email", ADMIN_EMAIL).limit(1);
  const uid = me && me[0] && me[0].id;
  const left = Math.max(0, f.cap - f.used);
  const title = f.level >= 100 ? `Cloud MT5 is full: ${f.used} of ${f.cap} places`
    : `Cloud MT5: ${f.used} of ${f.cap} places taken`;
  const text = f.level >= 100
    ? "New members can't add a cloud account until a server is added. Buy one (Contabo Cloud VPS 6), add the st_cloud SSH key and send Claude its IP: cloud/new-host.sh sets it up."
    : `${left} place${left === 1 ? "" : "s"} left. Time to add a server: buy one (Contabo Cloud VPS 6), add the st_cloud SSH key and send Claude its IP.`;
  const res = uid ? await sendPush(admin, uid, "cloud", title, text, "st-cloud-fleet") : "no admin";
  await admin.from("cloud_alerts").update({ level: f.level, at: new Date().toISOString() }).eq("id", "fleet");
  return `told ${f.level} (${f.used}/${f.cap}) ${res}`;
}

function json(obj: unknown, status: number) {
  return new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json" } });
}
