// The inactivity warning's server half (29 Dec 2026): idleText and idleTick from _shared/nudges.ts, cleanIdle from firm-rules, run here with a stand-in database.
// Which accounts are due is SQL (supabase/idle_accounts.sql). Run: python tests/browser_test.py tests/idle_nudge_e2e.js
(async function () {
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  var js = function (s) { return s.replace(/^export type .*$/gm, '').replace(/export /g, ''); };
  try {
    var src = (await (await fetch('supabase/functions/_shared/nudges.ts')).text()).replace(/\r\n/g, '\n');
    var T = {}; src.replace(/^\s+(idle\w*|title_idle): (\[.*\]),$/gm, function (_m, k, v) { T[k] = JSON.parse(v); return ''; });
    ok('the five texts, in both languages', Object.keys(T).length === 5 && Object.keys(T).every(function (k) { return T[k].length === 2; }), Object.keys(T));
    var s = js(src.slice(src.indexOf('export type Idle ='), src.indexOf('// ---------- price alerts (EA 8.99')));
    s = s.replace('(r: Idle): string', '(r)').replace('(iso: string, wd: boolean)', '(iso, wd)').replace('(admin: Any, now?: string): Promise<Any>', '(admin, now)').replace('const by: Record<string, Idle[]> = {}, out: string[] = []', 'const by = {}, out = []').replace('(data || []) as Idle[]', '(data || [])').replace('(m: Any)', '(m)');
    var told = {}, sent = [], due = [], dry = false;
    var admin = { rpc: function (n, a) { sent.rpc = [n, a]; return Promise.resolve({ data: due.map(function (d) { return Object.assign({}, d); }) }); }, from: function (t) { return { upsert: function (rows, o) { return { select: function () {
      var fresh = rows.filter(function (r) { var k = [r.user_id, r.login, r.last_at, r.step].join('|'); if (told[k]) return false; told[k] = 1; return true; }); return Promise.resolve({ data: fresh.map(function (r) { return { login: r.login }; }), t: t, o: o }); } }; } }; } };
    var deliver = function (_a, u, kind, items, es, wait, title) { sent.push({ u: u, kind: kind, items: items, es: es, title: title }); return Promise.resolve(items.map(function (x) { return x.key; })); };
    var mod = function (d) { return new Function('DRY', 'tr', 'deliver', s + '; return { idleText: idleText, idleTick: idleTick };')(d, function (k, es) { return T[k] ? T[k][es ? 1 : 0] : k; }, deliver); };
    var m = mod(false), R = function (x) { return Object.assign({ user_id: 'u1', login: '510357412', name: 'FTMO 140K - Challenge', firm: 'FTMO', es: false, never: false, last_at: '2026-12-10T15:10:02.123456+00:00', days: 30, trade_by: '2027-01-08', idle_days: 22, step: 7, last_day: '2026-12-10' }, x || {}); };
    var a = m.idleText(R()); ok('a week before', a === 'FTMO 140K - Challenge: no trades since 10 Dec. FTMO can close an account after 30 days without one, so trade by Fri 8 Jan or ask them about a break.', a);
    a = m.idleText(R({ step: 2 })); ok('its last two days', /Fri 8 Jan is the last trading day before FTMO can close it/.test(a), a);
    a = m.idleText(R({ never: true })); ok('never traded', /no trades yet/.test(a) && !/since/.test(a), a);
    a = m.idleText(R({ days: null, trade_by: null, step: 21, firm: 'Quiet', idle_days: 21 })); ok("a limit that isn't known: no date is claimed", /no trades for 21 days/.test(a) && /check Quiet's rule/.test(a) && !/\bby\b/.test(a), a);
    var es = [R({ es: true }), R({ es: true, step: 2 }), R({ es: true, never: true }), R({ es: true, days: null, trade_by: null, step: 21 })].map(m.idleText);
    ok('Spanish, all four', /sin operaciones desde el 10 dic/.test(es[0]) && /vie 8 ene/.test(es[0]) && /último día de mercado/.test(es[1]) && /aún sin operaciones/.test(es[2]) && /días sin operar/.test(es[3]), es);
    ok('no blanks left in any', es.concat([a]).every(function (x) { return !/[{}]|undefined|null|NaN/.test(x); }));
    a = m.idleText(R({ name: 'My $& $1 account' })); ok('a name with $ in it stays as typed', a.indexOf('My $& $1 account:') === 0, a);
    due = [R({ login: '118156', name: 'Later', trade_by: '2027-01-11' }), R(), R({ user_id: 'u2', login: '999001', es: true })];
    var r = await m.idleTick(admin); ok('one notification a member, a line an account, the soonest first', sent.length === 2 && sent[0].items.length === 2 && sent[0].items[0].key === 'idle:510357412:7' && sent[1].es === true && sent[0].title === 'title_idle' && sent[0].kind === 'nudge', sent.map(function (x) { return x.items.map(function (i) { return i.key; }); }));
    sent.length = 0; r = await m.idleTick(admin); ok('the next hour: nothing twice', sent.every(function (x) { return x.items.length === 0; }) && r.idle.length === 0, r);
    due = [R({ step: 2 })]; sent.length = 0; await m.idleTick(admin); ok('the last two days are told on their own', sent.length === 1 && sent[0].items[0].key === 'idle:510357412:2', sent);
    told = {}; sent.length = 0; await mod(true).idleTick(admin, '2027-01-01T12:00:00Z'); ok('a dry run marks nothing', Object.keys(told).length === 0 && sent.length === 1 && sent.rpc[1].p_now === '2027-01-01T12:00:00Z', told);
    var kr = src.slice(src.indexOf('export function keptRef'), src.indexOf('async function keepItems(')).replace('export ', '').replace('(rule: string, key: string): Any', '(rule, key)');
    var ref = new Function(kr + '; return keptRef;')()('idle', 'idle:510357412:7'); ok("its bell row isn't taken for a trade", JSON.stringify(ref) === '{"rule":"idle"}', ref);
    var f = (await (await fetch('supabase/functions/firm-rules/index.ts')).text()).replace(/\r\n/g, '\n');
    var nu = f.match(/^const num = .*$/m)[0].replace('(v: unknown, lo: number, hi: number): number | null', '(v, lo, hi)');
    var own = f.slice(f.indexOf('export function ownSite'), f.indexOf('// what was found over what is kept')).replace('export ', '').replace('(url: string | null, firm: string): boolean', '(url, firm)');
    var ci = f.slice(f.indexOf('export function cleanIdle'), f.indexOf('// kept when nothing is')).replace('export ', '').replace('(o: Any, firm: string): Any', '(o, firm)').replace('(v: unknown)', '(v)');
    var c = new Function(nu + own + ci + '; return cleanIdle;')();
    ok("a new firm's limit: only from its own pages, only a sane number", JSON.stringify(c({ eval: 30, funded: '45', source_url: 'https://help.brandnew.com/x' }, 'BrandNew')) === '{"eval":30,"funded":45,"url":"https://help.brandnew.com/x"}' && c({ eval: 30, source_url: 'https://review.test/x' }, 'BrandNew') === null && c({ eval: 1, funded: 9000, source_url: 'https://brandnew.com' }, 'BrandNew') === null && c(null, 'BrandNew') === null);
  } catch (e) { ok('test ran', false, String(e && e.stack || e)); }
  return out;
})()
