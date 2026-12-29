// ============================================================
//  Session Terminal : phone nudges + trade alerts (shared by live-trade and nudge-cron)
//
//  Nestor, 2 Oct 2026: nudges that reach the phone when the app is closed, and "nudges for when my trade gets
//  moved to BE, TP hit, SL hit, taken out for BE". The app already raises the nudges on screen from the live
//  feed; this raises the same ones on the server and sends a web push - only when no window showed it. A window
//  that shows a nudge while the member is looking at it records "seen:<key>" in session_voice_claims (the app's
//  cross-device claim table, keyed by UTC day); the server waits a few seconds and pushes only what nobody saw.
//
//  Rules ported from the app (app.html __stNudge), with the same keys (rule:ticket, P<ticket> for the daily stop,
//  E<releaseMs> for a news warning) so a seen claim and a push talk about the same nudge:
//    open:  no_bias / against_bias, reentry, outside / finished (and an off day), limit, big_risk, news_open
//    later: big_risk (the risk arrived after the open), no_stop (a minute in, still no stop)
//    close: streak, daily_hit / daily_left (the member's own daily stop), and from the app's account snapshot
//           (account_snapshots: balance, peak, trading net per account) dd_left, target_hit, consistency
//    EA settings: ea_risk / ea_trades / ea_sl (loosening the EA in a live session or on a day with a loss)
//    timer (nudge-cron): news_soon, news_hold
//    results (12 Oct 2026): news_out - the figure of a red release, minutes after it, with its forecast and
//                           previous; news_fix - a later read gave another number
//    trade alerts (EA 8.86): tr_be (stop moved to break-even), tr_tp, tr_sl, tr_beout (stopped at break-even),
//                            tr_slp (stopped out in profit, a trailed stop)
//                 (EA 8.87): tr_trail - every step the stop moves further into profit, with what is locked in;
//                            tr_part - every partial close (the EA's ladder, by hand, Risk-off half);
//                            tr_pcend - the partial-close ladder took the last of the trade
//  A copy made by the EA Trade Copier is the same idea and is judged once, on its first trade.
// ============================================================

import webpush from "npm:web-push@3.6.7";

// deno-lint-ignore no-explicit-any
type Any = any;

// Dry run (nudge-cron's test mode): judge everything, claim and send nothing, wait for nobody.
let DRY = false, DRY_ROWS: Any[] = [], DRY_NOW = 0, DRY_SNAP: Any = null, DRY_EVENTS: Any[] | null = null;
export function setDry(v: boolean, rows?: Any[], now?: number, snap?: Any, events?: Any[]) { DRY = v; DRY_ROWS = v ? (rows || []) : []; DRY_NOW = v ? (Number(now) || 0) : 0; DRY_SNAP = v ? (snap || null) : null; DRY_EVENTS = (v && Array.isArray(events)) ? events : null; }
const clock = () => (DRY && DRY_NOW) ? DRY_NOW : Date.now();
export const sleep = (ms: number) => DRY ? Promise.resolve() : new Promise((r) => setTimeout(r, ms));

// ---------- time, in the member's own zone ----------
export function parts(tz: string, ms: number) {
  let f: Intl.DateTimeFormat;
  try {
    f = new Intl.DateTimeFormat("en-GB", { timeZone: tz || "Europe/London", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", weekday: "short", hourCycle: "h23" });
  } catch {
    f = new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/London", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", weekday: "short", hourCycle: "h23" });
  }
  const o: Record<string, string> = {};
  for (const p of f.formatToParts(new Date(ms))) o[p.type] = p.value;
  const dow = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].indexOf(o.weekday);
  return { key: `${o.year}-${o.month}-${o.day}`, mins: Number(o.hour) * 60 + Number(o.minute), hhmm: `${o.hour}:${o.minute}`, dow };
}
export const utcDay = (ms: number) => new Date(ms).toISOString().slice(0, 10);
function mins(hhmm: string) { const a = String(hhmm || "").split(":"); return (parseInt(a[0], 10) || 0) * 60 + (parseInt(a[1], 10) || 0); }
function mondayKey(dayKey: string) {
  const d = new Date(dayKey + "T12:00:00Z"); const off = (d.getUTCDay() + 6) % 7; d.setUTCDate(d.getUTCDate() - off);
  return d.toISOString().slice(0, 10);
}

// ---------- the member's journal, only the parts the rules read ----------
export async function loadJournal(admin: Any, userId: string) {
  const { data } = await admin.from("journals").select(
    "s:data->settings, bs:data->biasSlots, b:data->bias, acc:data->accounts, lm:data->mt5LoginMap, act:data->activeAccountId, " +
    "wc:data->weeklyCommitments, toff:data->timeOff, ad:data->activatedDays, sel:data->sessionEndLog, see:data->_sessionEndedEarly",
  ).eq("user_id", userId).maybeSingle();
  return data || null;
}
export function cfgOf(j: Any) {
  const n = (j && j.s && j.s.nudges) || {};
  const re = parseInt(n.reentryMins, 10), sk = parseInt(n.streak, 10), nw = parseInt(n.newsMins, 10);
  return {
    on: n.on !== false,
    trades: n.trades !== false,                 // trade alerts (BE / TP / SL), their own switch
    reentry: re > 0 ? re : 10,
    streak: sk >= 2 ? sk : 3,
    news: (!isNaN(nw) && nw >= 0 && nw <= 60) ? nw : 15,
  };
}
export const tzOf = (j: Any) => (j && j.s && j.s.tz) || "Europe/London";
export const esOf = (j: Any) => !!(j && j.s && j.s.lang === "es");
function dedupe(arr: Any[]) {
  const kept: Any[] = [];
  for (const x of arr) { const a = mins(x.start), b = mins(x.end); if (!kept.some((k) => a < mins(k.end) && mins(k.start) < b)) kept.push(x); }
  return kept;
}
function sessions(j: Any): { name?: string; start: string; end: string }[] {
  const s = j && j.s;
  if (s && Array.isArray(s.sessions) && s.sessions.length) return dedupe(s.sessions.filter((x: Any) => x && x.start && x.end));
  if (s) return [{ name: "London", start: s.windowStart || "08:00", end: s.windowEnd || "10:00" }];
  return [];
}
function defaultDays(j: Any) { const td = j && j.s && j.s.tradingDays; return (Array.isArray(td) && td.length) ? td.map(Number) : [1, 2, 3, 4, 5]; }
// The week's days: its own saved week ([] = a week off), else the usual days (an unset week since 28 Sep 2026).
function weekDays(j: Any, dayKey: string): number[] {
  const m = (j && j.wc) || {}, wk = mondayKey(dayKey);
  return Array.isArray(m[wk]) ? m[wk].map(Number) : defaultDays(j);
}
function timeOff(j: Any, dayKey: string) {
  return (Array.isArray(j && j.toff) ? j.toff : []).some((r: Any) => r && /^\d{4}-\d{2}-\d{2}$/.test(r.from) && /^\d{4}-\d{2}-\d{2}$/.test(r.to) && dayKey >= r.from && dayKey <= r.to);
}
export function isTradingDay(j: Any, tz: string, ms: number) {
  const p = parts(tz, ms);
  if ((j && Array.isArray(j.ad) ? j.ad : []).some((x: Any) => String(x) === p.key)) return true;
  if (timeOff(j, p.key)) return false;
  return weekDays(j, p.key).indexOf(p.dow) !== -1;
}
function endedToday(j: Any, ms: number): number[] {
  const ee = j && j.see; if (!ee) return [];
  const tk = utcDay(ms);
  if (typeof ee === "string") return ee === tk ? [0] : [];
  return (ee.date === tk && Array.isArray(ee.idxs)) ? ee.idxs.slice() : [];
}
export function liveSessionIndex(j: Any, tz: string, ms: number) {
  if (!isTradingDay(j, tz, ms)) return -1;
  const nm = parts(tz, ms).mins, ended = endedToday(j, ms), ss = sessions(j);
  for (let i = 0; i < ss.length; i++) { if (ended.indexOf(i) !== -1) continue; if (nm >= mins(ss[i].start) && nm < mins(ss[i].end)) return i; }
  return -1;
}
// ---------- accounts and rules ----------
function accounts(j: Any): Any[] { return Array.isArray(j && j.acc) ? j.acc : []; }
// The account a trade belongs to: its own login (EA 8.86), else the one account the running EAs map to, else the active one.
export function accountFor(ctx: Ctx, login: string | null) {
  const j = ctx.j, accs = accounts(j), lm = (j && j.lm) || {};
  const byId = (id: Any) => accs.find((x) => x && x.id === id) || null;
  if (login && lm[String(login)]) { const a = byId(lm[String(login)]); if (a) return a; }
  const ids: string[] = [];
  ctx.ea.forEach((r: Any) => { const id = lm[String(r.login)]; if (id && ids.indexOf(id) === -1) ids.push(id); });
  if (!login && ids.length === 1) { const a = byId(ids[0]); if (a) return a; }
  return byId(j && j.act) || accs.find((a) => a && (a.status || "active") === "active") || null;
}
// An account the member keeps separate (Settings > Accounts > Options > Keep separate, 11 Oct 2026 - Nestor tests gold
// on a demo whose EA allows ten trades a day while his main account allows one: "will i get nudges that i have breached
// my day limits?"). A trade on it is outside the plan: no discipline nudge, and no place in the day's counts (max
// trades, the loss before a re-entry, the run of losses, red news with a trade open, a loosened EA). Its trade alerts
// still go out. Known by the MT5 login the app has linked to the account (mt5LoginMap).
// 19 Oct 2026: a login linked to NONE of the accounts, when others are linked, counts as kept separate too (Nestor's test trades on a
// gold demo were judged by his main account's limit, session and daily loss limit: "i havent broken any rules today").
export function sepLogin(ctx: Ctx, login: Any): boolean {
  try {
    const lm = (ctx.j && ctx.j.lm) || {}, id = login != null && login !== "" ? lm[String(login)] : null;
    if (!id) return login != null && login !== "" && Object.keys(lm).length > 0;
    const a = accounts(ctx.j).find((x) => x && x.id === id);
    return !!(a && a.separate === true);
  } catch (_e) { return false; }
}
function moneyRule(rules: Any, mk: string, pk: string, ak: string, sb: number) {
  rules = rules || {};
  const mode = (rules[mk] === "amount" || rules[mk] === "pct") ? rules[mk] : ((rules[ak] > 0 && !(rules[pk] > 0)) ? "amount" : "pct");
  if (mode === "amount") return Number(rules[ak]) > 0 ? Number(rules[ak]) : 0;
  const p = Number(rules[pk]);
  if (p > 100) return p;
  return (p > 0 && sb > 0) ? sb * p / 100 : 0;
}
function beBand(acc: Any, j: Any) {
  const rr = (acc && acc.riskRules) || (j && j.s && j.s.riskRules) || {};
  if (rr.beThresholdMode === "amount") { const a = parseFloat(rr.beThresholdAmount); return a > 0 ? a : 0; }
  const p = parseFloat(rr.beThresholdPct); if (!(p > 0)) return 0;
  let bal = acc && (acc.startingBalance != null ? acc.startingBalance : (acc.balance != null ? acc.balance : null));
  if (bal == null) bal = (j && j.s && j.s.startingBalance) || 0;
  bal = parseFloat(bal) || 0;
  return bal > 0 ? bal * p / 100 : 0;
}
export function resultOf(pnl: number, acc: Any, j: Any) {
  const n = Number(pnl) || 0, band = beBand(acc, j), eps = band > 0 ? band : 0.005;
  if (Math.abs(n) <= eps) return "BE";
  return n > 0 ? "Win" : "Lose";
}

// ---------- symbols, currencies ----------
function symKey(x: Any) { return String(x || "").toUpperCase().replace(/[^A-Z0-9]/g, ""); }
export function symCore(x: Any) {
  let o = String(x || "").toUpperCase().replace(/^[^A-Z0-9]+/, "").replace(/^([A-Z]{3})\/([A-Z]{3})/, "$1$2").replace(/[^A-Z0-9].*$/, "");
  if (/^GOLD/.test(o)) return "XAUUSD";
  if (/^SILVER/.test(o)) return "XAGUSD";
  if (o.length > 6 && /^(USD|EUR|GBP|JPY|CHF|AUD|NZD|CAD|XAU|XAG)(USD|EUR|GBP|JPY|CHF|AUD|NZD|CAD)/.test(o)) o = o.slice(0, 6);
  return o;
}
const CURS = ["USD", "EUR", "GBP", "JPY", "AUD", "NZD", "CAD", "CHF", "CNY"];
export function cursOf(sym: Any) {
  const x = String(sym || "").toUpperCase().replace(/[^A-Z0-9]/g, ""), out: string[] = [];
  CURS.forEach((c) => { if (x.indexOf(c) !== -1) out.push(c); });
  const add = (c: string) => { if (out.indexOf(c) === -1) out.push(c); };
  if (/XAU|XAG|GOLD|SILVER|OIL|WTI|BRENT|US30|US100|US500|NAS|NDX|SPX|SP500|DOW|DJI|US2000/.test(x)) add("USD");
  if (/GER|DAX|DE40|EU50|STOXX|FRA40|CAC/.test(x)) add("EUR");
  if (/UK100|FTSE/.test(x)) add("GBP");
  if (/JP225|NIKKEI|NKY/.test(x)) add("JPY");
  return out;
}
export function myCurs(j: Any) {
  const s = (j && j.s) || {}, syms = (Array.isArray(s.symbols) && s.symbols.length) ? s.symbols : [s.pair || "EUR/USD"];
  const out: string[] = [];
  syms.forEach((y: Any) => cursOf(y).forEach((c) => { if (out.indexOf(c) === -1) out.push(c); }));
  return out;
}

// ---------- words ----------
const SYM: Record<string, string> = { GBP: "£", EUR: "€", USD: "$", JPY: "¥", CHF: "CHF ", CAD: "C$", AUD: "A$" };
export function money(j: Any, v: number) {
  const code = (j && j.s && j.s.currency) || "GBP";
  return (SYM[code] || "£") + Math.abs(v).toLocaleString("en-GB", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}
const signed = (j: Any, v: number) => (v > 0 ? "+" : v < 0 ? "−" : "") + money(j, v);
const T: Record<string, [string, string]> = {
  revenge: ["You entered {M} after a loss. Is this trade in your plan, or are you trying to win it back?", "Has entrado {M} después de una pérdida. ¿Esta operación está en tu plan o intentas recuperar lo perdido?"],
  min: ["{N} min", "{N} min"],
  under_min: ["under a minute", "menos de un minuto"],
  streak: ["{N} losses in a row. Step away from the screen before the next trade.", "{N} pérdidas seguidas. Apártate de la pantalla antes de la siguiente operación."],
  offday: ["Today is not one of your trading days. This trade is outside your plan.", "Hoy no es uno de tus días de trading. Esta operación está fuera de tu plan."],
  finished: ["You finished your session at {T}. This trade is outside your plan.", "Terminaste tu sesión a las {T}. Esta operación está fuera de tu plan."],
  finished_nt: ["You already finished today’s session. This trade is outside your plan.", "Ya terminaste la sesión de hoy. Esta operación está fuera de tu plan."],
  outside: ["Your session is {W}. This trade is outside it.", "Tu sesión es {W}. Esta operación está fuera de ella."],
  limit: ["This is trade {N} today. Your limit is {L}.", "Esta es la operación {N} de hoy. Tu límite es {L}."],
  big_risk: ["This trade risks {R}. Your max per trade is {P}.", "Esta operación arriesga {R}. Tu máximo por operación es {P}."],
  risk_up: ["You raised your risk after a loss: {NEW} on this trade, {OLD} on the one you lost. Is that in your plan?", "Has subido el riesgo después de una pérdida: {NEW} en esta operación, {OLD} en la que perdiste. ¿Está en tu plan?"],
  widen: ["Your risk on this trade grew from {OLD} to {NEW}. Did you move your stop away?", "El riesgo de esta operación ha pasado de {OLD} a {NEW}. ¿Has alejado el stop?"],
  no_stop: ["No stop loss on this trade? A minute after entry the EA still sees no stop.", "¿Operación sin stop loss? Un minuto después de entrar, el EA sigue sin ver un stop."],
  no_bias: ["No bias logged today. What’s the plan for this trade?", "No has registrado sesgo hoy. ¿Cuál es el plan de esta operación?"],
  against_bias: ["This {SIDE} is against your {DIR} {TF} bias on {SYM}.", "Este {SIDE} va contra tu sesgo {DIR} {TF} en {SYM}."],
  w_long: ["long", "largo"], w_short: ["short", "corto"], w_bullish: ["bullish", "alcista"], w_bearish: ["bearish", "bajista"],
  w_long_f: ["long", "larga"], w_short_f: ["short", "corta"],
  news_open: ["You opened a trade {M} min before red news: {N} at {T}.", "Has abierto una operación {M} min antes de una noticia roja: {N} a las {T}."],
  news_hold: ["Red news in {M} min: {N} at {T}, and you’re still in a trade. Your plan: be flat before it.", "Noticia roja en {M} min: {N} a las {T}, y sigues dentro de una operación. Tu plan: estar fuera antes."],
  news_soon: ["Red news in {M} min: {N} at {T}. Don’t open a trade into it.", "Noticia roja en {M} min: {N} a las {T}. No abras una operación antes."],
  daily_hit: ["You’ve hit your daily loss limit ({LIM}). Stop trading for today.", "Has alcanzado tu límite de pérdida diaria ({LIM}). Deja de operar por hoy."],
  daily_left: ["{LEFT} left before your daily loss limit ({LIM}) — less than one full trade ({RISK}). One more loss breaks it.", "Te quedan {LEFT} antes de tu límite de pérdida diaria ({LIM}), menos que una operación completa ({RISK}). Una pérdida más lo rompe."],
  // Trade alerts (EA 8.86)
  tr_be: ["Stop moved to break-even on your {SYM} {SIDE}.", "Stop movido a break-even en tu operación {SIDEF} de {SYM}."],
  // the close alerts (27 Oct 2026, Nestor: "can the TP and SL lines when hit also be a nudge/alarm sent to the PC and phone?"): the result
  // plainly - money, R, and for a target the pips banked ({X}: " · +5.0R · 20.0 pips")
  tr_tp: ["Target hit on your {SYM} {SIDE}: {PNL}{X}.", "Objetivo alcanzado en tu operación {SIDEF} de {SYM}: {PNL}{X}."],
  tr_sl: ["Stop hit on your {SYM} {SIDE}: {PNL}{X}.", "Stop alcanzado en tu operación {SIDEF} de {SYM}: {PNL}{X}."],
  tr_beout: ["Out at break-even on your {SYM} {SIDE}: {PNL}.", "Fuera en break-even en tu operación {SIDEF} de {SYM}: {PNL}."],
  tr_slp: ["Stopped out in profit on your {SYM} {SIDE}: {PNL}{X}.", "Tu operación {SIDEF} de {SYM} tocó el stop con beneficio: {PNL}{X}."],
  // closed by hand, from the app or by the EA (29 Dec 2026, Nestor: "can we create nudges for manually closed trades"); a margin stop-out
  tr_closed: ["Your {SYM} {SIDE} is closed: {PNL}{X}.", "Tu operación {SIDEF} de {SYM} está cerrada: {PNL}{X}."],
  tr_so: ["Your broker closed your {SYM} {SIDE} for low margin: {PNL}{X}.", "Tu bróker ha cerrado tu operación {SIDEF} de {SYM} por falta de margen: {PNL}{X}."],
  // pending orders (EA 9.26, 29 Dec 2026): placed, moved, cancelled, expired
  tr_ordnew: ["{SYM} {K} placed at {P}.", "Orden {K} de {SYM} puesta en {P}."],
  tr_ordmv: ["Your {SYM} {K} moved to {P}.", "Tu orden {K} de {SYM} se ha movido a {P}."],
  tr_ordx: ["Your {SYM} {K} at {P} is cancelled.", "Tu orden {K} de {SYM} en {P} está cancelada."],
  tr_ordexp: ["Your {SYM} {K} at {P} has expired.", "Tu orden {K} de {SYM} en {P} ha caducado."],
  w_pips: ["pips", "pips"], w_points: ["points", "puntos"],
  tr_trail: ["Stop trailed to +{R}R on your {SYM} {SIDE} — {M} locked in.", "Stop movido a +{R}R en tu operación {SIDEF} de {SYM}: {M} asegurados."],
  tr_trail_nr: ["Stop trailed on your {SYM} {SIDE} — {M} locked in.", "Stop movido en tu operación {SIDEF} de {SYM}: {M} asegurados."],
  tr_part: ["Partial close on your {SYM} {SIDE}: {P}% closed at {R} — {PNL} banked.", "Cierre parcial en tu operación {SIDEF} de {SYM}: {P}% cerrado a {R}, {PNL} realizados."],
  tr_part_nr: ["Partial close on your {SYM} {SIDE}: {P}% closed — {PNL} banked.", "Cierre parcial en tu operación {SIDEF} de {SYM}: {P}% cerrado, {PNL} realizados."],
  tr_pcend: ["Last partial close on your {SYM} {SIDE}: the trade is closed, {PNL} in total.", "Último cierre parcial en tu operación {SIDEF} de {SYM}: operación cerrada, {PNL} en total."],
  // EA 9.18 (29 Oct 2026): a trade opened on an account that copies a Lead - in MT5's own window or its phone app - closed at once
  tr_fol: ["Closed your {SYM} {SIDE} ({PNL}): this account copies {LEAD}, trade on the Lead.", "Cerrada tu operación {SIDEF} de {SYM} ({PNL}): esta cuenta copia a {LEAD}; opera en el Líder."],
  dd_left: ["{LEFT} left before your maximum drawdown — less than one full trade ({RISK}).", "Te quedan {LEFT} antes de tu drawdown máximo, menos que una operación completa ({RISK})."],
  target_hit: ["Profit target reached on {ACC}. Anything more is risk without reward.", "Objetivo de beneficio alcanzado en {ACC}. Todo lo demás es riesgo sin recompensa."],
  consistency: ["Today is now {P}% of your total profit. Your consistency rule caps a day at {L}%.", "Hoy ya es el {P}% de tu beneficio total. Tu regla de consistencia limita un día al {L}%."],
  ea_risk: ["You raised the risk in your EA from {OLD} to {NEW}.", "Has subido el riesgo en tu EA de {OLD} a {NEW}."],
  ea_trades: ["You raised your EA’s daily trade limit from {OLD} to {NEW}.", "Has subido el límite diario de operaciones de tu EA de {OLD} a {NEW}."],
  ea_trades_off: ["You turned off your EA’s daily trade limit (it was {OLD}).", "Has desactivado el límite diario de operaciones de tu EA (era {OLD})."],
  ea_sl: ["You widened your EA’s maximum stop from {OLD} to {NEW}.", "Has ampliado el stop máximo de tu EA de {OLD} a {NEW}."],
  ea_after_loss: ["Right after a loss. Is that in your plan?", "Justo después de una pérdida. ¿Está en tu plan?"],
  ea_plan_q: ["Is that in your plan?", "¿Está en tu plan?"],
  ea_lots: ["{N} lots", "{N} lotes"],
  ea_pct_now: ["{P}% ({M} now)", "{P}% ({M} ahora)"],
  // Results (12 Oct 2026): {X} is " (forecast 0.2%, previous 0.3%)", with whichever of the two the release carries.
  news_out: ["{CUR} {N} is out: {A}{X}.", "{CUR} {N} ya salió: {A}{X}."],
  news_fix: ["Correction: {CUR} {N} was {A}, not {W}{X}.", "Corrección: {CUR} {N} fue {A}, no {W}{X}."],
  w_fc: ["forecast {F}", "previsión {F}"],
  w_pv: ["previous {P}", "anterior {P}"],
  title_res: ["Red news result", "Resultado de noticia roja"],
  title: ["Nudge", "Aviso"],
  title_idle: ["Keep it active", "Mantenla activa"],
  idle: ["{A}: no trades since {L}. {F} can close an account after {N} days without one, so trade by {D} or ask them about a break.", "{A}: sin operaciones desde el {L}. {F} puede cerrar una cuenta tras {N} días sin operar: opera antes de que acabe el {D} o pregúntales por una pausa."],
  idle_never: ["{A}: no trades yet. {F} can close an account after {N} days without one, so trade by {D} or ask them about a break.", "{A}: aún sin operaciones. {F} puede cerrar una cuenta tras {N} días sin operar: opera antes de que acabe el {D} o pregúntales por una pausa."],
  idle_last: ["{A}: {D} is the last trading day before {F} can close it for inactivity ({N} days without a trade).", "{A}: el {D} es el último día de mercado antes de que {F} pueda cerrarla por inactividad ({N} días sin operar)."],
  idle_check: ["{A}: no trades for {I} days. Many prop firms close an account after about 30, so check {F}'s rule.", "{A}: {I} días sin operar. Muchas prop firms cierran una cuenta tras unos 30, así que revisa la regla de {F}."],
  title_tr: ["Trade alert", "Aviso de operación"],
  // price alerts (EA 8.99): {S} the symbol, {P} the alert's price, {N} " - its note" when it has one
  alert_up: ["{S} rose to {P}{N}.", "{S} subió a {P}{N}."],
  alert_dn: ["{S} fell to {P}{N}.", "{S} bajó a {P}{N}."],
  alert_at: ["{S} reached {P}{N}.", "{S} llegó a {P}{N}."],
  // alerts on drawings (19 Oct 2026; a zone's from EA 9.05): {P} the price it rang at, {Z} a rectangle's bottom - top
  alert_hray: ["{S} reached your horizontal ray at {P}{N}.", "{S} llegó a tu rayo horizontal en {P}{N}."],
  alert_trend: ["{S} crossed your trend line at {P}{N}.", "{S} cruzó tu línea de tendencia en {P}{N}."],
  alert_ray: ["{S} crossed your ray at {P}{N}.", "{S} cruzó tu rayo en {P}{N}."],
  alert_in: ["{S} entered your zone {Z} at {P}{N}.", "{S} entró en tu zona {Z} en {P}{N}."],
  alert_out: ["{S} left your zone {Z} at {P}{N}.", "{S} salió de tu zona {Z} en {P}{N}."],
  alert_cin: ["{S} entered your channel at {P}{N}.", "{S} entró en tu canal en {P}{N}."],
  alert_cout: ["{S} left your channel at {P}{N}.", "{S} salió de tu canal en {P}{N}."],
  title_alert: ["Price alert", "Alerta de precio"],
};
export const tr = (k: string, es: boolean) => (T[k] ? T[k][es ? 1 : 0] : k);
const RANK: Record<string, number> = { idle: 1, daily_hit: 0, daily_left: 0, dd_left: 0, target_hit: 1, consistency: 2, ea_risk: 1, ea_trades: 1, ea_sl: 1, no_stop: 0, finished: 0, outside: 0, news_hold: 0, against_bias: 1, big_risk: 1, risk: 1, widen: 1, news_open: 1, news_soon: 1, no_bias: 2, reentry: 2, limit: 3, streak: 4, news_fix: 5, news_out: 6 };

// ---------- red news ----------
export type News = { at: number; curs: string[]; titles: string[] };
export async function redNews(admin: Any, fromMs: number, toMs: number): Promise<News[]> {
  const { data } = await admin.from("calendar_events").select("at, timed, currency, title, impact")
    .gte("at", new Date(fromMs).toISOString()).lte("at", new Date(toMs).toISOString());
  const groups: Record<string, News> = {};
  for (const e of (data || [])) {
    if (String(e.impact || "").toLowerCase() !== "high" || e.timed === false) continue;
    const ms = Date.parse(e.at); if (!Number.isFinite(ms)) continue;
    const g = groups[ms] || (groups[ms] = { at: ms, curs: [], titles: [] });
    const c = String(e.currency || "").toUpperCase();
    if (c && g.curs.indexOf(c) === -1) g.curs.push(c);
    if (e.title && g.titles.indexOf(e.title) === -1) g.titles.push(e.title);
  }
  return Object.values(groups).sort((a, b) => a.at - b.at);
}
// The group as the app shows it for these currencies (only the releases on them).
export function forCurs(g: News, cs: string[]): News | null {
  return g.curs.some((c) => cs.indexOf(c) !== -1) ? { ...g, curs: g.curs.filter((c) => cs.indexOf(c) !== -1) } : null;
}
const newsName = (g: News) => g.titles.slice(0, 2).join(", ") + (g.titles.length > 2 ? " +" + (g.titles.length - 2) : "") + " (" + g.curs.join("/") + ")";
const minsTo = (ms: number) => String(Math.max(1, Math.round(ms / 60000)));
export function newsLine(key: string, es: boolean, g: News, ms: number, tz: string) {
  return tr(key, es).replace("{M}", minsTo(ms)).replace("{N}", newsName(g)).replace("{T}", parts(tz, g.at).hhmm);
}
export function newsMatters(j: Any, tz: string, g: News, nowMs: number) {
  if (!isTradingDay(j, tz, g.at)) return false;
  if (liveSessionIndex(j, tz, nowMs) >= 0) return true;
  const m = parts(tz, g.at).mins;
  return sessions(j).some((x) => m >= mins(x.start) && m <= mins(x.end));
}

// ---------- what the server knows about the member right now ----------
export type Row = { ticket: number; login: string | null; symbol: string | null; direction: string | null; opened_at: string; risk0: number | null; risk: number | null; be_at: string | null; closed_at: string | null; pnl: number | null; close_reason: string | null; lock_r?: number | null; lock_money?: number | null };
export type Ctx = { userId: string; j: Any; ea: Any[]; copier: boolean; rows: Row[]; now: number };
export async function loadCtx(admin: Any, userId: string): Promise<Ctx | null> {
  const [j, ea, nt] = await Promise.all([
    loadJournal(admin, userId),
    admin.from("ea_settings").select("login, settings, updated_at").eq("user_id", userId).then((r: Any) => r.data || []),
    admin.from("nudge_trades").select("ticket, login, symbol, direction, opened_at, risk0, risk, be_at, closed_at, pnl, close_reason, lock_r, lock_money")
      .eq("user_id", userId).or("opened_at.gte." + new Date(Date.now() - 4 * 86400000).toISOString() + ",closed_at.is.null").then((r: Any) => r.data || []),
  ]);
  if (!j) return null;
  const copier = ea.some((r: Any) => r && r.settings && (r.settings.copy_role === "lead" || r.settings.copy_role === "follow"));
  const all = DRY ? nt.filter((r: Any) => !DRY_ROWS.some((x) => Number(x.ticket) === Number(r.ticket))).concat(DRY_ROWS) : nt;
  return { userId, j, ea, copier, rows: all.map((r: Any) => ({ login: null, risk0: null, risk: null, be_at: null, closed_at: null, pnl: null, close_reason: null, ...r, ticket: Number(r.ticket) })), now: clock() };
}
const todayOf = (ctx: Ctx, iso: string | null) => !!iso && parts(tzOf(ctx.j), Date.parse(iso)).key === parts(tzOf(ctx.j), ctx.now).key;
// The idea a trade belongs to: rows of the same pair and direction opened within 15 s (only while a copier runs).
export function mates(ctx: Ctx, me: Row): Row[] {
  if (!ctx.copier) return [me];
  const at = Date.parse(me.opened_at), c = symCore(me.symbol);
  const m = ctx.rows.filter((r) => symCore(r.symbol) === c && r.direction === me.direction && Math.abs(Date.parse(r.opened_at) - at) <= 15000 && (r.ticket === me.ticket || !sepLogin(ctx, r.login)));
  if (!m.some((r) => r.ticket === me.ticket)) m.push(me);
  return m.sort((a, b) => (Date.parse(a.opened_at) - Date.parse(b.opened_at)) || (a.ticket - b.ticket));
}
export const isCopy = (ctx: Ctx, r: Row) => mates(ctx, r)[0].ticket !== r.ticket;
// Today's closes, oldest first: the live feed's, plus the EA sync's for any the feed missed.
async function closesToday(admin: Any, ctx: Ctx) {
  const tz = tzOf(ctx.j), since = new Date(ctx.now - 36 * 3600 * 1000).toISOString();
  const { data } = await admin.from("trades_inbox").select("ticket, login, symbol, direction, open_time, close_time, pnl").eq("token", ctx.userId).gte("close_time", since);
  const today = parts(tz, ctx.now).key, seen = new Set<string>();
  const out: { ticket: number; at: number; res: string; pnl: number; login: string | null; copy: boolean }[] = [];
  const loginOf: Record<string, string> = {};
  (data || []).forEach((r: Any) => { if (r.login != null) loginOf[String(r.ticket)] = String(r.login); });
  ctx.rows.filter((r) => r.closed_at && r.pnl != null && todayOf(ctx, r.closed_at)).forEach((r) => {
    const login = r.login || loginOf[String(r.ticket)] || null;
    out.push({ ticket: r.ticket, at: Date.parse(r.closed_at!), pnl: Number(r.pnl), login, res: resultOf(Number(r.pnl), accountFor(ctx, login), ctx.j), copy: isCopy(ctx, r) });
    seen.add(String(r.ticket));
  });
  (data || []).forEach((r: Any) => {
    if (seen.has(String(r.ticket)) || !r.close_time || parts(tz, Date.parse(r.close_time)).key !== today) return;
    const login = r.login != null ? String(r.login) : null;
    out.push({ ticket: Number(r.ticket), at: Date.parse(r.close_time), pnl: Number(r.pnl) || 0, login, res: resultOf(Number(r.pnl) || 0, accountFor(ctx, login), ctx.j), copy: false });
  });
  return out.filter((x) => !sepLogin(ctx, x.login)).sort((a, b) => a.at - b.at);   // a separate account's closes count for nothing
}

// ---------- the rules ----------
export type Item = { rule: string; key: string; text: string; alts?: string[] };
function item(rule: string, id: string, text: string, group: Row[] | null, prefix = ""): Item {
  const it: Item = { rule, key: rule + ":" + prefix + id, text };
  if (group && group.length > 1) it.alts = group.map((r) => rule + ":" + prefix + r.ticket);
  return it;
}
function onOpenRules(ctx: Ctx, me: Row, closes: Any[], news: News[]): Item[] {
  const j = ctx.j, es = esOf(j), tz = tzOf(j), c = cfgOf(j), k = String(me.ticket), at = Date.parse(me.opened_at), out: Item[] = [], grp = mates(ctx, me);
  const push = (rule: string, text: string) => out.push(item(rule, k, text, grp));
  // re-entry soon after a loss: the last trade to close before this one lost, within the window
  let last: Any = null;
  closes.forEach((x) => { if (String(x.ticket) !== k && x.at <= at && (!last || x.at > last.at)) last = x; });
  if (last && last.res === "Lose" && (at - last.at) <= c.reentry * 60000) {
    const m = Math.floor((at - last.at) / 60000);
    push("reentry", tr("revenge", es).replace("{M}", m < 1 ? tr("under_min", es) : tr("min", es).replace("{N}", String(m))));
  }
  // outside the plan: an off day, after Finish session, or outside every window
  if (liveSessionIndex(j, tz, ctx.now) < 0) {
    const ss = sessions(j), p = parts(tz, ctx.now); let inWin = -1;
    ss.forEach((s, i) => { if (p.mins >= mins(s.start) && p.mins < mins(s.end)) inWin = i; });
    if (!isTradingDay(j, tz, ctx.now)) push("outside", tr("offday", es));
    else if (inWin >= 0 && endedToday(j, ctx.now).indexOf(inWin) !== -1) {
      const t0 = (j.sel && j.sel[p.key]) || "";
      push("finished", t0 ? tr("finished", es).replace("{T}", t0) : tr("finished_nt", es));
    } else if (ss.length) push("outside", tr("outside", es).replace("{W}", ss.map((s) => s.start + "–" + s.end).join(", ")));
  }
  // over the max trades per day (the trade's account)
  const acc = accountFor(ctx, me.login), rules = (acc && acc.riskRules) || {}, sb = Number(acc && acc.startingBalance) || 0;
  const lim = Number(rules.maxTrades) || 0;
  if (lim > 0) {
    // Per DAY since 11 Oct 2026 (it was "this session", and for a morning per symbol): every trade opened on the
    // member's own day counts, whatever the session or the symbol - as the app's Discipline days and the leaderboard do.
    const dayKey = parts(tz, ctx.now).key;
    const n = ctx.rows.filter((r) => parts(tz, Date.parse(r.opened_at)).key === dayKey && !isCopy(ctx, r) && !sepLogin(ctx, r.login)).length;
    if (n > lim) push("limit", tr("limit", es).replace("{N}", String(n)).replace("{L}", String(lim)));
  }
  // today's bias: none logged (the day's first trade), or this trade goes against it
  const slots = (Array.isArray(j.bs) && j.bs.length) ? j.bs : (j.b ? [j.b] : []), td = parts(tz, ctx.now).key;
  const isT = (v: Any) => { const ms = Date.parse(v); return !!v && Number.isFinite(ms) && parts(tz, ms).key === td; };
  const today = slots.filter((b: Any) => b && (b.direction || b.directionLtf) && (b.sessionDate === td || isT(b.date) || isT(b.copiedAt)));
  const w = symKey(me.symbol);
  let hit = today.find((b: Any) => { const k2 = symKey(b.symbol); return k2 && w && (w.indexOf(k2) === 0 || k2.indexOf(w) === 0); });
  if (!hit && today.length === 1 && !today[0].symbol) hit = today[0];
  if (!today.length) push("no_bias", tr("no_bias", es));
  else if (hit && (me.direction === "long" || me.direction === "short")) {
    let bdir = hit.direction, btf = "HTF";
    if (bdir !== "Bullish" && bdir !== "Bearish") { bdir = hit.directionLtf; btf = "LTF"; }
    if ((bdir === "Bullish" || bdir === "Bearish") && me.direction !== (bdir === "Bullish" ? "long" : "short")) {
      push("against_bias", tr("against_bias", es).replace("{SIDE}", tr(me.direction === "long" ? "w_long" : "w_short", es))
        .replace("{DIR}", tr(bdir === "Bullish" ? "w_bullish" : "w_bearish", es)).replace("{TF}", btf).replace("{SYM}", hit.symbol || me.symbol || ""));
    }
  }
  // opened into red news on this pair's currencies
  if (c.news > 0) {
    const cs = cursOf(me.symbol);
    for (const g0 of news) {
      const g = forCurs(g0, cs);
      if (g && g.at > at && g.at - at <= c.news * 60000) { push("news_open", newsLine("news_open", es, g, g.at - at, tz)); break; }
    }
  }
  // bigger than the plan, and more than the trade just lost (when the risk is already known)
  const big = bigRisk(ctx, me, rules, sb); if (big) out.push(big);
  const up = riskUp(ctx, me, closes); if (up) out.push(up);
  return out;
}
// Risk raised after a loss: the last idea to close before this one lost, and this one risks more than 10% above it
// (the 10% absorbs lot rounding). Copies are left out, so a smaller account's copy is never "the one you lost".
function riskUp(ctx: Ctx, me: Row, closes: Any[]): Item | null {
  const at = Date.parse(me.opened_at), now = Number(me.risk) || Number(me.risk0) || 0; if (!(now > 0)) return null;
  let last: Any = null;
  closes.forEach((x) => { if (!x.copy && x.ticket !== me.ticket && x.at <= at && (!last || x.at > last.at)) last = x; });
  if (!last || last.res !== "Lose") return null;
  const lr = ctx.rows.find((r) => r.ticket === last.ticket), was = lr ? (Number(lr.risk) || Number(lr.risk0) || 0) : 0;
  if (!(was > 0) || !(now > was * 1.1)) return null;
  return item("risk", String(me.ticket), tr("risk_up", esOf(ctx.j)).replace("{NEW}", money(ctx.j, now)).replace("{OLD}", money(ctx.j, was)), mates(ctx, me));
}
function bigRisk(ctx: Ctx, me: Row, rules: Any, sb: number): Item | null {
  const planMax = moneyRule(rules, "maxRiskMode", "maxRiskPct", "maxRiskAmount", sb), risk = Number(me.risk) || Number(me.risk0) || 0;
  if (!(planMax > 0 && risk > planMax * 1.005)) return null;
  return item("big_risk", String(me.ticket), tr("big_risk", esOf(ctx.j)).replace("{R}", money(ctx.j, risk)).replace("{P}", money(ctx.j, planMax)), mates(ctx, me));
}

// ---------- the push itself ----------
let vapidSet = false;
function vapid() {
  if (vapidSet) return;
  webpush.setVapidDetails(Deno.env.get("VAPID_SUBJECT")!, Deno.env.get("VAPID_PUBLIC")!, Deno.env.get("VAPID_PRIVATE")!);
  vapidSet = true;
}
/* The bell's list (22 Dec 2026, supabase/member_notifications.sql): what a member is told stays findable for 30 days, whether or not the
   phone showed it. Never in the way of the push: an error here is dropped. */
type Kept = { kind: string; title: string; body: string; ref?: Any; read?: boolean };
async function keep(admin: Any, userId: string, pref: string, list: Kept[]) {
  try {
    if (DRY || !list.length) return;
    const { data: want } = await admin.rpc("st_notif_wanted", { p_user: userId, p_kind: pref });
    if (want === false) return;
    const now = new Date().toISOString();
    await admin.from("member_notifications").insert(list.map((x) => ({ user_id: userId, kind: x.kind, title: x.title, body: x.body, ref: x.ref || {}, read_at: x.read ? now : null })));
  } catch (_e) { /* the push still goes */ }
}
// a nudge's or trade alert's key says which trade: rule:ticket[:more], rule:P<ticket>, and a copied trade's rule:login:ticket
export function keptRef(rule: string, key: string): Any {
  const p = key.split(":"), t = (/^tr_copy/.test(rule) ? p[2] : p[1] || "").replace(/^P/, "");
  return /^\d{4,}$/.test(t || "") && !/^(ea_|news_soon|news_out|news_fix|idle)/.test(rule) ? { rule, ticket: t } : { rule };
}
async function keepItems(admin: Any, userId: string, kind: string, title: string, items: Item[], seen: (x: Item) => boolean) {
  try {
    const refs = items.map((x) => keptRef(x.rule, x.key)), tks = refs.map((r) => r.ticket).filter(Boolean);
    if (tks.length) {
      const { data } = await admin.from("nudge_trades").select("ticket, symbol").eq("user_id", userId).in("ticket", tks);
      (data || []).forEach((d: Any) => refs.forEach((r) => { if (r.ticket === String(d.ticket)) r.sym = d.symbol; }));
    }
    await keep(admin, userId, kind, items.map((x, i) => ({ kind: /^news_/.test(x.rule) ? "news" : kind, title, body: x.text, ref: refs[i], read: seen(x) })).filter((_x, i) => items[i].rule !== "test"));
  } catch (_e) { /* the push still goes */ }
}
// log: what the bell keeps of it ({ kind, ref }); null when the caller has kept it already (deliver), or nothing should be
export async function sendPush(admin: Any, userId: string, kind: string, title: string, body: string, tag: string, url = "./", type = "", log: { kind?: string; ref?: Any } | null = {}) {
  const kept = log && type !== "hawk" ? keep(admin, userId, kind, [{ kind: log.kind || kind, title, body, ref: log.ref }]) : null;   // beside the push, never before it
  const res = await pushOut(admin, userId, kind, title, body, tag, url, type);
  await kept;
  return res;
}
async function pushOut(admin: Any, userId: string, kind: string, title: string, body: string, tag: string, url: string, type: string) {
  const { data: ok, error } = await admin.rpc("st_push_targets", { p_kind: kind, p_user_ids: [userId], p_channel_id: null });
  if (error || !ok || !ok.length) return "filtered";
  const { data: subs } = await admin.from("push_subscriptions").select("endpoint, subscription").eq("user_id", userId);
  if (!subs || !subs.length) return "no-device";
  vapid();
  let sent = 0;
  for (const s of subs) {
    try {
      await webpush.sendNotification(s.subscription, JSON.stringify({ title, body, url, tag, type: type || kind }), { TTL: 600, urgency: "high" });
      sent++;
    } catch (e: Any) {
      if (e && (e.statusCode === 404 || e.statusCode === 410)) await admin.from("push_subscriptions").delete().eq("endpoint", s.endpoint);
    }
  }
  return sent ? "sent" : "failed";
}

/* Deliver a batch: each key is claimed once (nudge_pushes), the window that showed it is given time to say so
   (seen:<key> in session_voice_claims - any of the idea's tickets counts), and only the unseen ones go to the
   phone, as one notification. */
export async function deliver(admin: Any, userId: string, kind: "nudge" | "trade", items: Item[], es: boolean, waitMs: number, titleKey?: string) {
  if (!items.length) return [];
  items.sort((a, b) => (RANK[a.rule] ?? 9) - (RANK[b.rule] ?? 9));
  if (DRY) return items.map((x) => kind + " " + x.key + (x.alts ? " (" + x.alts.join(",") + ")" : "") + ": " + x.text);
  const day = utcDay(Date.now()), mine: Item[] = [];
  for (const it of items) {
    const { error } = await admin.from("nudge_pushes").insert({ user_id: userId, day, key: it.key, status: "pending" });
    if (!error) mine.push(it);
  }
  if (!mine.length) return [];
  if (waitMs > 0) await sleep(waitMs);
  const keysOf = (x: Item) => (x.alts || []).concat([x.key]);
  const kinds: string[] = [];
  mine.forEach((x) => keysOf(x).forEach((k) => { if (kinds.indexOf("seen:" + k) === -1) kinds.push("seen:" + k); }));
  const days = [day, utcDay(Date.now() - 6 * 3600 * 1000)].filter((d, i, a) => a.indexOf(d) === i);
  const { data: seen } = await admin.from("session_voice_claims").select("kind").eq("user_id", userId).in("day", days).in("kind", kinds);
  const seenSet = new Set((seen || []).map((r: Any) => String(r.kind).slice(5)));
  const wasSeen = (x: Item) => keysOf(x).some((k) => seenSet.has(k));
  const unseen = mine.filter((x) => !wasSeen(x));
  const mark = async (list: Item[], status: string) => { if (list.length) await admin.from("nudge_pushes").update({ status }).eq("user_id", userId).eq("day", day).in("key", list.map((x) => x.key)); };
  await mark(mine.filter(wasSeen), "seen");
  const title = tr(titleKey || (kind === "trade" ? "title_tr" : "title"), es);
  const kept = keepItems(admin, userId, kind, title, mine, wasSeen);
  if (!unseen.length) await kept;
  if (!unseen.length) return mine.map((x) => x.key + "=seen");
  const res = await sendPush(admin, userId, kind, title, unseen.map((x) => x.text).join("\n"), (kind === "nudge" ? "st-nudge-" : "st-trade-") + unseen[0].key, "./", "", null);
  await kept;
  await mark(unseen, res);
  return unseen.map((x) => x.key + "=" + res);
}

// ---------- a prop firm account about to be closed for inactivity (29 Dec 2026, supabase/idle_accounts.sql) ----------
export type Idle = { user_id: string; login: string; name: string; firm: string; es: boolean; never: boolean; last_at: string; days: number | null; trade_by: string | null; idle_days: number; step: number; last_day: string };
export function idleText(r: Idle): string {
  const day = (iso: string, wd: boolean) => new Date(iso + "T12:00:00Z").toLocaleDateString(r.es ? "es" : "en-GB", wd ? { weekday: "short", day: "numeric", month: "short", timeZone: "UTC" } : { day: "numeric", month: "short", timeZone: "UTC" }).replace(",", "");
  const k = r.days == null ? "idle_check" : r.step <= 2 ? "idle_last" : r.never ? "idle_never" : "idle";
  return tr(k, r.es).replace("{A}", () => r.name).replace("{F}", () => r.firm).replace("{N}", String(r.days ?? "")).replace("{I}", String(r.idle_days))
    .replace("{L}", r.last_day ? day(r.last_day, false) : "").replace("{D}", r.trade_by ? day(r.trade_by, true) : "");
}
// one notification a member, a line an account; each account's step is marked first, so it is never told twice
export async function idleTick(admin: Any, now?: string): Promise<Any> {
  const { data, error } = await admin.rpc("st_idle_due", now ? { p_now: now } : {});
  if (error) throw new Error("st_idle_due: " + error.message);
  const by: Record<string, Idle[]> = {}, out: string[] = [];
  for (const r of (data || []) as Idle[]) (by[r.user_id] = by[r.user_id] || []).push(r);
  for (const u of Object.keys(by)) {
    let list = by[u];
    if (!DRY) {
      const { data: mine, error: e2 } = await admin.from("idle_told").upsert(list.map((r) => ({ user_id: u, login: r.login, last_at: r.last_at, step: r.step })), { onConflict: "user_id,login,last_at,step", ignoreDuplicates: true }).select("login");
      if (e2) { out.push("not marked: " + e2.message); continue; }
      list = list.filter((r) => (mine || []).some((m: Any) => m.login === r.login));
    }
    list.sort((a, b) => String(a.trade_by || "9").localeCompare(String(b.trade_by || "9")));
    out.push(...await deliver(admin, u, "nudge", list.map((r) => ({ rule: "idle", key: "idle:" + r.login + ":" + r.step, text: idleText(r) })), list.length > 0 && list[0].es, 0, "title_idle"));
  }
  return { idle: out };
}

// ---------- price alerts (EA 8.99, 17 Oct 2026) ----------
// The EA saw price reach one of the member's alerts. It is marked fired once (whichever terminal reports first; a second
// report finds it no longer active) and goes to the phone straight away. An alert the member set is always sent, open
// window or not, as TradingView's are (Nestor: "these alarms will have to be sent as nudges so i also get them on my phone").
const symShow = (k: string) => (/^[A-Z]{6}$/.test(k) ? k.slice(0, 3) + "/" + k.slice(3) : k);
export function alertText(sym: string, price: number, dir: number, note: string | null, es: boolean, d?: { src?: string; hi?: number | null; px?: number; zx?: string }) {
  const dg = Math.min(6, Math.max(0, (String(price).split(".")[1] || "").length)), src = String((d && d.src) || "line");
  const N = note ? " - " + String(note).slice(0, 120) : "";
  if (src === "line" || src === "price" || !d) return tr(dir > 0 ? "alert_up" : dir < 0 ? "alert_dn" : "alert_at", es).replace("{S}", symShow(sym)).replace("{P}", Number(price).toFixed(dg)).replace("{N}", N);
  // a drawing's (19 Oct 2026): the price it rang at, as the EA saw it (a sloping line's or a zone's edge moves)
  const hiN = Number(d.hi), at = Number.isFinite(Number(d.px)) && Number(d.px) > 0 ? Number(d.px) : Number(price);
  const pdg = /JPY/.test(String(sym)) ? 3 : at < 10 ? 5 : at < 100 ? 3 : 2, P = at.toFixed(pdg), zx = d.zx === "out" ? "out" : "in";   // a drawing's prices are where it was drawn: as the symbol shows them
  const k = src === "hray" ? "alert_hray" : src === "trend" ? "alert_trend" : src === "ray" ? "alert_ray" : src === "channel" ? (zx === "out" ? "alert_cout" : "alert_cin") : (zx === "out" ? "alert_out" : "alert_in");
  const Z = src === "rect" && Number.isFinite(hiN) ? Number(price).toFixed(pdg) + "-" + hiN.toFixed(pdg) : "";
  return tr(k, es).replace("{S}", symShow(sym)).replace("{P}", P).replace("{Z}", Z).replace("{N}", N).replace("  ", " ");
}
// zx: a zone's "in" (entered) or "out" (left), from EA 9.05; anything else for a line
export async function afterAlert(admin: Any, userId: string, id: string, px: number, zx?: string) {
  if (!/^[0-9a-f-]{36}$/i.test(String(id || ""))) return [];
  const q = admin.from("price_alerts"), how = zx === "in" || zx === "out" ? zx : null, cols = "sym, price, dir, note, src, hi";
  const { data: row, error } = await (DRY ? q.select(cols)   // a dry run reads it and changes nothing
    : q.update(Object.assign({ active: false, fired_at: new Date().toISOString(), fired_px: Number.isFinite(px) ? px : null }, how ? { fired_how: how } : {})).select(cols))
    .eq("id", id).eq("user_id", userId).eq("active", true).maybeSingle();
  if (error || !row) return [];
  const { data: jr } = await admin.from("journals").select("s:data->settings").eq("user_id", userId).maybeSingle();
  const es = esOf(jr), key = "alert:" + id, text = alertText(row.sym, row.price, row.dir, row.note, es, { src: row.src, hi: row.hi, px, zx: how || undefined });
  if (DRY) return ["alert " + key + ": " + text];
  await admin.from("nudge_pushes").insert({ user_id: userId, day: utcDay(Date.now()), key, status: "pending" });
  const res = await sendPush(admin, userId, "nudge", tr("title_alert", es), text, "st-alert-" + id, "./", "", { kind: "alert", ref: { sym: row.sym } });
  await admin.from("nudge_pushes").update({ status: res }).eq("user_id", userId).eq("key", key);
  return [key + "=" + res];
}

// ---------- entry points (live-trade) ----------
// Wait until the trade is 30 s old: MT5 fills, then the EA moves the stop onto the real fill a moment later, and the risk announced in
// between is not the trade's (19 Oct 2026: a "risk grew" nudge on a trade nobody touched). live-trade keeps the latest risk while
// settling, so the risk read after this is the one it settled on.
async function settled(admin: Any, userId: string, ticket: number) {
  try {
    const { data } = await admin.from("nudge_trades").select("opened_at").eq("user_id", userId).eq("ticket", ticket).maybeSingle();
    const left = data && data.opened_at ? Date.parse(data.opened_at) + 31000 - Date.now() : 0;
    if (left > 0) await sleep(Math.min(left, 31000));
  } catch (_e) { /* judged as before */ }
}
// A trade the server is seeing for the first time (judged ~8 s later, once the copies and the app have had their say).
export async function afterOpen(admin: Any, userId: string, ticket: number) {
  await sleep(8000); await settled(admin, userId, ticket);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).on) return;
  const me = ctx.rows.find((r) => r.ticket === ticket); if (!me || me.closed_at) return;
  if (isCopy(ctx, me)) return;                      // its first trade is judged instead
  if (sepLogin(ctx, me.login)) return;              // an account kept separate is outside the plan
  const closes = await closesToday(admin, ctx);
  const news = await redNews(admin, ctx.now - 60000, ctx.now + 61 * 60000);
  const items = onOpenRules(ctx, me, closes, news);
  // "No bias" once a day, as in the app: not if the app or the server already raised it today.
  const nb = items.find((x) => x.rule === "no_bias");
  if (nb) {
    const day = utcDay(ctx.now);
    const [a, b] = await Promise.all([
      admin.from("nudge_pushes").select("key").eq("user_id", userId).eq("day", day).like("key", "no_bias:%").limit(1),
      admin.from("session_voice_claims").select("kind").eq("user_id", userId).eq("day", day).like("kind", "seen:no_bias:%").limit(1),
    ]);
    if ((a.data && a.data.length) || (b.data && b.data.length)) items.splice(items.indexOf(nb), 1);
  }
  return await deliver(admin, userId, "nudge", items, esOf(ctx.j), 0);
}

// The risk arrived after the open: over the plan's max per trade.
export async function afterRisk(admin: Any, userId: string, ticket: number) {
  await sleep(8000); await settled(admin, userId, ticket);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).on) return;
  const me = ctx.rows.find((r) => r.ticket === ticket); if (!me || me.closed_at || isCopy(ctx, me) || sepLogin(ctx, me.login)) return;
  const acc = accountFor(ctx, me.login), rules = (acc && acc.riskRules) || {}, sb = Number(acc && acc.startingBalance) || 0;
  const items: Item[] = [], big = bigRisk(ctx, me, rules, sb), up = riskUp(ctx, me, await closesToday(admin, ctx));
  if (big) items.push(big); if (up) items.push(up);
  return await deliver(admin, userId, "nudge", items, esOf(ctx.j), 0);
}

// The stop moved away: an open trade's money at risk grew more than 10% above what it was taken with.
export async function afterWiden(admin: Any, userId: string, ticket: number) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).on) return;
  const me = ctx.rows.find((r) => r.ticket === ticket); if (!me || me.closed_at || isCopy(ctx, me) || sepLogin(ctx, me.login)) return;
  const r0 = Number(me.risk0) || 0, r = Number(me.risk) || 0;
  if (!(r0 > 0 && r > r0 * 1.1)) return;
  return await deliver(admin, userId, "nudge", [item("widen", String(ticket), tr("widen", esOf(ctx.j)).replace("{OLD}", money(ctx.j, r0)).replace("{NEW}", money(ctx.j, r)), mates(ctx, me))], esOf(ctx.j), 0);
}

// A minute in and the EA still reports no stop (only while an EA that sends risk is online).
export async function checkNoStop(admin: Any, userId: string, ticket: number) {
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).on) return;
  if (!ctx.ea.some((r: Any) => ctx.now - Date.parse(r.updated_at) < 10 * 60000)) return;
  const me = ctx.rows.find((r) => r.ticket === ticket); if (!me || me.closed_at || Number(me.risk0) > 0) return;
  const age = ctx.now - Date.parse(me.opened_at); if (age < 60000 || age > 30 * 60000) return;
  if (isCopy(ctx, me) || sepLogin(ctx, me.login)) return;
  return await deliver(admin, userId, "nudge", [item("no_stop", String(ticket), tr("no_stop", esOf(ctx.j)), mates(ctx, me))], esOf(ctx.j), 8000);
}

// A close: a run of losses, and the member's own daily stop on that trade's account.
export async function afterClose(admin: Any, userId: string, ticket: number) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).on) return;
  const es = esOf(ctx.j), me = ctx.rows.find((r) => r.ticket === ticket);
  if (!me || me.pnl == null || isCopy(ctx, me) || sepLogin(ctx, me.login)) return;
  const closes = await closesToday(admin, ctx), mine = closes.find((x) => x.ticket === ticket); if (!mine) return;
  const items: Item[] = [], grp = mates(ctx, me);
  // losses in a row (copies left out; a break-even neither counts nor resets)
  if (mine.res === "Lose") {
    const solo = closes.filter((x) => !x.copy);
    let run = 0;
    for (let i = solo.length - 1; i >= 0; i--) { if (solo[i].res === "Lose") run++; else if (solo[i].res === "Win") break; }
    if (run >= cfgOf(ctx.j).streak) items.push(item("streak", String(ticket), tr("streak", es).replace("{N}", String(run)), grp));
  }
  // the member's own daily stop, on this trade's account
  if (mine.pnl < 0) {
    const acc = accountFor(ctx, mine.login), rules = (acc && acc.riskRules) || {}, sb = Number(acc && acc.startingBalance) || 0;
    const dLim = moneyRule(rules, "maxLossMode", "maxLossPct", "maxLossAmount", sb);
    if (dLim > 0) {
      const net = closes.filter((x) => { const a = accountFor(ctx, x.login); return !acc || !a || a.id === acc.id; }).reduce((s, x) => s + x.pnl, 0);
      const left = dLim - Math.max(0, -net);
      const eaRow = ctx.ea.find((r: Any) => mine.login && String(r.login) === String(mine.login)) || (ctx.ea.length === 1 ? ctx.ea[0] : null);
      const one = (eaRow && Number(eaRow.settings && eaRow.settings.risk_money) > 0) ? Number(eaRow.settings.risk_money) : moneyRule(rules, "maxRiskMode", "maxRiskPct", "maxRiskAmount", sb);
      if (left <= 0) items.push(item("daily_hit", String(ticket), tr("daily_hit", es).replace("{LIM}", money(ctx.j, dLim)), grp, "P"));
      else if (one > 0 && left < one) items.push(item("daily_left", String(ticket), tr("daily_left", es).replace("{LEFT}", money(ctx.j, left)).replace("{LIM}", money(ctx.j, dLim)).replace("{RISK}", money(ctx.j, one)), grp, "P"));
    }
  }
  try { items.push(...await propChecks(admin, ctx, mine, closes, grp, items.length > 0)); } catch (_) { /* no snapshot: skip */ }
  return await deliver(admin, userId, "nudge", items, es, 0);
}

/* Prop-firm limits after a close (as the app's onCloseProp), from the account snapshot the app keeps in
   account_snapshots: per account c = current balance, p = closed-balance peak, n = trading net, f = funded,
   tk = MT5 tickets of its last few days already counted. Today's closes not in tk are added, the way the app
   adds live closes the journal has not imported yet. */
async function propChecks(admin: Any, ctx: Ctx, mine: Any, closes: Any[], grp: Row[], dailyRaised: boolean): Promise<Item[]> {
  const acc = accountFor(ctx, mine.login); if (!acc) return [];
  const { data } = (DRY && DRY_SNAP) ? { data: { snap: DRY_SNAP } } : await admin.from("account_snapshots").select("snap").eq("user_id", ctx.userId).maybeSingle();
  const s = data && data.snap && data.snap[acc.id]; if (!s || !Number.isFinite(Number(s.c))) return [];
  const es = esOf(ctx.j), rules = acc.riskRules || {}, sb = Number(acc.startingBalance) > 0 ? Number(acc.startingBalance) : 0, out: Item[] = [];
  if (!(sb > 0)) return [];
  const counted = new Set((s.tk || []).map(String));
  const mineAcc = closes.filter((x) => { const a = accountFor(ctx, x.login); return a && a.id === acc.id; });
  const un = mineAcc.filter((x) => !counted.has(String(x.ticket))).reduce((t, x) => t + x.pnl, 0);
  const todayNet = mineAcc.reduce((t, x) => t + x.pnl, 0), pnl = Number(mine.pnl) || 0, cur = Number(s.c) + un, k = String(mine.ticket);
  const planMax = moneyRule(rules, "maxRiskMode", "maxRiskPct", "maxRiskAmount", sb);
  const eaRow = ctx.ea.find((r: Any) => mine.login && String(r.login) === String(mine.login)) || (ctx.ea.length === 1 ? ctx.ea[0] : null);
  const one = (eaRow && Number(eaRow.settings && eaRow.settings.risk_money) > 0) ? Number(eaRow.settings.risk_money) : planMax;
  // Max drawdown: less than one full trade above the floor (static / trailing / trailing-lock).
  const ddAmt = moneyRule(rules, "maxDrawdownMode", "maxDrawdownPct", "maxDrawdownAmount", sb);
  if (ddAmt > 0 && pnl < 0 && !dailyRaised) {
    const ddType = rules.ddType || "static", peak = Number(s.p) > 0 ? Number(s.p) : sb;
    const floor = ddType === "trailing" ? peak - ddAmt : (ddType === "trailing_lock" ? Math.min(peak - ddAmt, sb) : sb - ddAmt);
    const room = cur - floor;
    if (one > 0 && room > 0 && room < one) out.push(item("dd_left", k, tr("dd_left", es).replace("{LEFT}", money(ctx.j, room)).replace("{RISK}", money(ctx.j, one)), grp, "P"));
  }
  // Profit target: this close is the one that crossed it (not on a funded account - it has no target).
  const tgt = moneyRule(rules, "profitTargetMode", "profitTargetPct", "profitTargetAmount", sb);
  if (tgt > 0 && pnl > 0 && cur >= sb + tgt && cur - pnl < sb + tgt && !s.f)
    out.push(item("target_hit", k, tr("target_hit", es).replace("{ACC}", acc.name || ""), grp, "P"));
  // Consistency: today's share of the total trading profit crossed 90% of the cap.
  const cap = parseFloat(rules.consistencyPct), total = Number(s.n) + un;
  if (cap > 0 && pnl > 0 && todayNet > 0 && total > 0) {
    const share = todayNet / total * 100, before = (total - pnl > 0) ? ((todayNet - pnl) / (total - pnl) * 100) : 0, thr = cap * 0.9;
    if (share >= thr && before < thr) out.push(item("consistency", k, tr("consistency", es).replace("{P}", String(Math.round(share))).replace("{L}", String(cap)), grp, "P"));
  }
  return out;
}

// ---------- the EA's settings loosened (EA 8.6+ "settings" events; live-trade logs each change) ----------
const num2 = (v: Any) => { const n = Number(v); return Number.isFinite(n) ? String(Math.round(n * 100) / 100) : "—"; };
const UNITS: Record<string, [string, string]> = { pips: ["pips", "pips"], points: ["points", "puntos"], ticks: ["ticks", "ticks"] };
const fmtDist = (v: Any, u: Any, es: boolean) => num2(v) + " " + (UNITS[String(u || "pips")] || UNITS.pips)[es ? 1 : 0];
function fmtRisk(x: Any, j: Any, es: boolean) {
  if (!x) return "—";
  if (x.risk_mode === "lots") return tr("ea_lots", es).replace("{N}", num2(x.fixed_lot));
  if (x.risk_mode === "percent") return tr("ea_pct_now", es).replace("{P}", num2(x.risk_percent)).replace("{M}", money(j, Number(x.risk_money) || 0));
  return money(j, Number(x.risk_amount) || 0);
}
// Only a change that LOOSENS (risk up more than 10%, the daily trade cap raised or turned off, the maximum stop
// widened), and only during a live session or on a day with a loss - as the app's eaChanged. Keyed L<log id>.
export async function afterEaChange(admin: Any, userId: string, logId: number, b: Any, a: Any, atMs: number, login?: Any) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).on || !b || !a) return;
  if (login != null && sepLogin(ctx, login)) return;   // the EA of an account kept separate
  const es = esOf(ctx.j), closes = await closesToday(admin, ctx);
  const prior = closes.filter((x) => x.at <= atMs);
  const lossToday = closes.some((x) => x.res === "Lose"), last = prior[prior.length - 1];
  const afterLoss = !!(last && last.res === "Lose" && atMs >= last.at && atMs - last.at <= 3600000);
  if (liveSessionIndex(ctx.j, tzOf(ctx.j), ctx.now) < 0 && !lossToday) return;
  const tail = " " + tr(afterLoss ? "ea_after_loss" : "ea_plan_q", es), id = "L" + logId, out: Item[] = [];
  const bm = Number(b.risk_money) || 0, am = Number(a.risk_money) || 0;
  const riskUp = (b.risk_mode !== "lots" && a.risk_mode !== "lots" && bm > 0 && am > bm * 1.1)
    || (b.risk_mode === "lots" && a.risk_mode === "lots" && Number(a.fixed_lot) > Number(b.fixed_lot) * 1.1);
  if (riskUp) out.push({ rule: "ea_risk", key: "ea_risk:" + id, text: tr("ea_risk", es).replace("{OLD}", fmtRisk(b, ctx.j, es)).replace("{NEW}", fmtRisk(a, ctx.j, es)) + tail });
  const bt = parseInt(b.max_trades_day, 10) || 0, nt = parseInt(a.max_trades_day, 10) || 0;
  if (bt > 0 && nt === 0) out.push({ rule: "ea_trades", key: "ea_trades:" + id, text: tr("ea_trades_off", es).replace("{OLD}", String(bt)) + tail });
  else if (bt > 0 && nt > bt) out.push({ rule: "ea_trades", key: "ea_trades:" + id, text: tr("ea_trades", es).replace("{OLD}", String(bt)).replace("{NEW}", String(nt)) + tail });
  if (Number(b.sl_max) > 0 && Number(a.sl_max) > Number(b.sl_max) + 1e-9)
    out.push({ rule: "ea_sl", key: "ea_sl:" + id, text: tr("ea_sl", es).replace("{OLD}", fmtDist(b.sl_max, b.unit, es)).replace("{NEW}", fmtDist(a.sl_max, a.unit, es)) + tail });
  return await deliver(admin, userId, "nudge", out, es, 0);
}

// ---------- a copy a Follow account did not take (EA 9.19, 2 Nov 2026) ----------
// The same words as the app's __stCopyFail. Plain, no scolding: it says what happened and why, and nothing about what to do.
const COPY_RC: Record<number, [string, string]> = {
  10026: ["the broker blocks EA trading", "el bróker bloquea el trading con EA"],
  10027: ["Algo Trading is off in its MT5", "el trading algorítmico está desactivado en su MT5"],
  10017: ["trading is disabled on this account", "el trading está desactivado en esta cuenta"],
  10018: ["the market is closed", "el mercado está cerrado"],
  10019: ["there isn't enough free margin", "no hay margen libre suficiente"],
  10014: ["the broker doesn't accept that lot size", "el bróker no acepta ese tamaño de lote"],
  10016: ["the broker doesn't accept those stops", "el bróker no acepta esos stops"],
  10015: ["the price wasn't valid", "el precio no era válido"],
  10004: ["the price changed before it filled", "el precio cambió antes de ejecutarse"],
  10020: ["the price changed before it filled", "el precio cambió antes de ejecutarse"],
  10021: ["the broker had no price for it", "el bróker no tenía precio"],
  10006: ["the broker rejected the order", "el bróker rechazó la orden"],
  10024: ["too many requests went to the broker", "demasiadas peticiones al bróker"],
  10031: ["its MT5 had no connection to the broker", "su MT5 no tenía conexión con el bróker"],
  10033: ["the account reached its limit of orders", "la cuenta llegó a su límite de órdenes"],
  10034: ["the account reached its limit for that symbol", "la cuenta llegó a su límite en ese símbolo"],
  10040: ["the account reached its limit of positions", "la cuenta llegó a su límite de posiciones"],
  10044: ["that symbol only allows closing", "ese símbolo solo permite cerrar"],
  10045: ["the broker's position rules don't allow it", "las normas de posiciones del bróker no lo permiten"],
  10046: ["the broker's position rules don't allow it", "las normas de posiciones del bróker no lo permiten"],
};
const COPY_WHY: Array<[RegExp, string, string]> = [
  [/Lead stop at (break-even|entry)/, "the Lead's stop was already at break-even", "el stop de la Líder ya estaba en break-even"],
  [/lot too small/, "the lot would be too small for its risk", "el lote sería demasiado pequeño para su riesgo"],
  [/not on this account/, "that symbol isn't on the account", "ese símbolo no está en la cuenta"],
  [/opened too long ago/, "the Lead's trade was too old to copy", "la operación de la Líder era demasiado antigua para copiarla"],
  [/price moved/, "the price had moved too far", "el precio se había movido demasiado"],
  [/has no price/, "it had no price for that symbol", "no tenía precio para ese símbolo"],
  [/price differs/, "its price was too far from the Lead's", "su precio estaba demasiado lejos del de la Líder"],
  [/Algo Trading is off/, "Algo Trading is off in its MT5", "el trading algorítmico está desactivado en su MT5"],
  [/EA is OFF/, "its EA is switched off", "su EA está apagado"],
  [/FTMO total/, "your FTMO total is over the maximum", "tu total de FTMO supera el máximo"],
  [/2\+ Leads/, "two accounts are set as Lead", "hay dos cuentas como Líder"],
  [/daily limit/, "its daily limit is reached", "ha llegado a su límite diario"],
];
export function copyReason(rc: number, why: string, es: boolean): string {
  const r = COPY_RC[rc]; if (r) return r[es ? 1 : 0];
  for (const w of COPY_WHY) if (w[0].test(why)) return w[es ? 2 : 1];
  return String(why || "").replace(/^\S+\s+(order\s+|close\s+|cancel\s+)?(refused|skipped)\s*-\s*/, "") || (es ? "el bróker no la aceptó" : "the broker didn't take it");
}
export async function afterCopyFail(admin: Any, userId: string, row: Any) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).trades || sepLogin(ctx, row.login)) return;   // an account kept separate stays quiet
  const { data: still } = await admin.from("copy_refusals").select("ticket").eq("user_id", userId).eq("login", row.login).eq("ticket", row.ticket).maybeSingle();
  if (!still) return;   // copied after all
  const es = esOf(ctx.j), id = (ctx.j.lm || {})[String(row.login)], a = accounts(ctx.j).find((x: Any) => x && x.id === id);
  const name = (a && a.name ? String(a.name) : "MT5 " + row.login).replace(/\s*-\s*(challenge|verification|funded|fase.*|phase.*)$/i, "");
  const sym = symCore(row.symbol) || String(row.symbol || ""), side = tr(row.direction === "short" ? "w_short" : "w_long", es), why = copyReason(row.retcode, row.why, es);
  const text = row.kind === "close"   // EA 9.20: the Lead closed, its copy did not (Nestor, 2 Nov 2026): urgent, plain, and what to do
    ? (es ? `${name} no pudo cerrar su copia de tu ${sym} ${side}: ${why}. La copia sigue abierta: ciérrala en ese MT5.` : `${name} couldn't close its copy of your ${sym} ${side}: ${why}. The copy is still open: close it in that MT5.`)
    : row.kind === "cancel"
    ? (es ? `${name} no pudo cancelar su orden copiada de tu ${sym} ${side}: ${why}. La orden sigue activa: cancélala en ese MT5.` : `${name} couldn't cancel its copied order of your ${sym} ${side}: ${why}. The order is still working: cancel it in that MT5.`)
    : row.kind === "wait"
    ? (es ? `${name} aún no ha copiado tu ${sym} ${side}: ${why}.` : `${name} hasn't copied your ${sym} ${side} yet: ${why}.`)
    : (es ? `${name} no copió tu ${sym} ${side}: ${why}.` : `${name} didn't copy your ${sym} ${side}: ${why}.`);
  return await deliver(admin, userId, "trade", [item(row.kind === "close" || row.kind === "cancel" ? "tr_copyclose" : "tr_copy", String(row.login) + ":" + String(row.ticket), text, null)], es, 0);
}

// ---------- pending orders (EA 9.26, 29 Dec 2026) ----------
// Nestor: "can we create nudges for manually closed trades and anything done manually too" and, on orders placed or cancelled by hand, "do this
// too". The EA says one was placed, moved, cancelled or expired; the app says it on screen from the same row (order_events), under the same key.
const ORD_RULE: Record<string, string> = { placed: "tr_ordnew", moved: "tr_ordmv", cancelled: "tr_ordx", expired: "tr_ordexp" };
export async function afterOrder(admin: Any, userId: string, row: Any) {
  await sleep(8000);
  const rule = ORD_RULE[row.act]; if (!rule) return;
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).trades) return;
  const { data: now } = await admin.from("order_events").select("price").eq("user_id", userId).eq("login", row.login).eq("ticket", row.ticket).eq("act", row.act).maybeSingle();
  if (row.act === "moved" && (!now || Number(now.price) !== Number(row.price))) return;   // moved again since: that one speaks
  const es = esOf(ctx.j), P = Number(row.price).toFixed(row.digits);
  const text = tr(rule, es).replace("{SYM}", symCore(row.symbol) || String(row.symbol || "")).replace("{K}", String(row.kind).replace(/_/g, " ")).replace("{P}", P);
  return await deliver(admin, userId, "trade", [item(rule, row.ticket + (row.act === "moved" ? ":" + P : ""), text, null)], es, 0);
}

// ---------- trade alerts (EA 8.86) ----------
function tradeWords(ctx: Ctx, me: Row, key: string, pnl?: number, x = "") {
  const es = esOf(ctx.j), long = me.direction !== "short", cur = accCurOf(ctx, me);
  return tr(key, es).replace("{SYM}", symCore(me.symbol) || String(me.symbol || ""))
    .replace("{SIDE}", tr(long ? "w_long" : "w_short", es)).replace("{SIDEF}", tr(long ? "w_long_f" : "w_short_f", es))
    .replace("{PNL}", pnl == null ? "" : (pnl > 0 ? "+" : pnl < 0 ? "−" : "") + (cur ? (SYM[cur] || cur + " ") + Math.abs(pnl).toLocaleString("en-GB", { minimumFractionDigits: 2, maximumFractionDigits: 2 }) : money(ctx.j, pnl)))
    .replace("{X}", x);
}
// the account's own currency (27 Oct 2026: OneFunded in $ beside the 70K in £), else the member's
function accCurOf(ctx: Ctx, me: Row): string { try { const a = accountFor(ctx, me.login); return (a && a.currency) || ""; } catch (_e) { return ""; } }
// " · +5.0R · 20.0 pips" for a close: R from the money over the risk it was taken with; the pips from its MT5 deal (trades_inbox, which
// lands a moment after the close), only for a target or a stop in profit
async function closeExtra(admin: Any, ctx: Ctx, me: Row, rule: string, pnl: number): Promise<string> {
  const es = esOf(ctx.j), r0 = Number(me.risk0) || 0, bits: string[] = [];
  if (r0 > 0 && rule !== "tr_beout" && !(rule === "tr_closed" && Math.abs(pnl / r0) < 0.05)) { const r = pnl / r0; bits.push((r >= 0 ? "+" : "−") + Math.abs(r).toFixed(1) + "R"); }
  if (rule === "tr_tp" || rule === "tr_slp") {
    let row: Any = null;
    for (let i = 0; i < 2 && !row; i++) {
      try { const r = await admin.from("trades_inbox").select("entry_price, exit_price, unit_size, dist_unit, direction").eq("token", ctx.userId).eq("ticket", me.ticket).maybeSingle(); row = r && r.data; } catch (_e) { row = null; }
      if (!row && i === 0) await sleep(6000);
    }
    const e = row ? Number(row.entry_price) : 0, xp = row ? Number(row.exit_price) : 0, u = row ? Number(row.unit_size) : 0;
    if (e > 0 && xp > 0 && u > 0) { const d = /^(sell|short)/i.test(String(row.direction || me.direction || "")) ? -1 : 1, pips = d * (xp - e) / u;
      bits.push(Math.abs(pips).toFixed(1) + " " + tr(row.dist_unit === "points" ? "w_points" : "w_pips", es)); }
  }
  return bits.length ? " · " + bits.join(" · ") : "";
}
// Which alert a close is: the broker's take profit, or its stop - at a loss, at break-even, or locked in profit.
export function closeAlert(ctx: Ctx, me: Row): string | null {
  const why = me.close_reason, pnl = Number(me.pnl) || 0;
  if (why === "fol") return "tr_fol";                // EA 9.18: opened on a Follow account, closed
  if (why === "tp") return "tr_tp";
  if (why === "pc") return "tr_pcend";                // the partial-close ladder took the last of it
  if (why === "so") return "tr_so";                   // the broker's margin stop-out
  if (why === "manual" || why === "ea" || why === "other") return "tr_closed";   // by hand, from the app or by the EA (29 Dec 2026)
  if (why !== "sl") return null;                     // no reason sent
  const res = resultOf(pnl, accountFor(ctx, me.login), ctx.j);
  if (res === "Lose") return "tr_sl";
  if (res === "BE") return "tr_beout";
  // A stop past the entry: a break-even offset (a small win) reads as break-even; a trailed stop as profit.
  const r0 = Number(me.risk0) || 0;
  return (me.be_at && (!(r0 > 0) || pnl <= r0 * 0.5)) ? "tr_beout" : "tr_slp";
}
export async function afterBE(admin: Any, userId: string, ticket: number) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).trades) return;
  const me = ctx.rows.find((r) => r.ticket === ticket); if (!me || !me.be_at || isCopy(ctx, me)) return;
  if (me.closed_at) return;                          // already closed: the close says it
  return await deliver(admin, userId, "trade", [item("tr_be", String(ticket), tradeWords(ctx, me, "tr_be"), mates(ctx, me))], esOf(ctx.j), 0);
}
// EA 8.87: the stop moved further into profit ("sl" event). The first move is "moved to break-even" while what it
// locks in is within the account's break-even band (else a tenth of an R); every step past that is a trail alert,
// keyed by the money locked in so each step is its own. A step still inside the band is not news.
export async function afterLock(admin: Any, userId: string, ticket: number, first: boolean) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).trades) return;
  const me = ctx.rows.find((r) => r.ticket === ticket); if (!me || me.closed_at || isCopy(ctx, me)) return;
  const lm = Number(me.lock_money) || 0, r0 = Number(me.risk0) || 0, grp = mates(ctx, me), es = esOf(ctx.j);
  const lr = Number(me.lock_r) > 0 ? Number(me.lock_r) : (r0 > 0 ? lm / r0 : 0);
  const band = beBand(accountFor(ctx, me.login), ctx.j);
  const isBE = band > 0 ? lm <= band : lr <= 0.1;
  if (isBE) {
    if (!first) return;
    return await deliver(admin, userId, "trade", [item("tr_be", String(ticket), tradeWords(ctx, me, "tr_be"), grp)], es, 0);
  }
  const suf = String(Math.round(lm)), rTxt = lr > 0 ? String(Math.round(lr * 10) / 10) : "";
  const text = tradeWords(ctx, me, rTxt ? "tr_trail" : "tr_trail_nr").replace("{R}", rTxt).replace("{M}", money(ctx.j, lm));
  const it: Item = { rule: "tr_trail", key: "tr_trail:" + ticket + ":" + suf, text };
  if (grp.length > 1) it.alts = grp.map((r) => "tr_trail:" + r.ticket + ":" + suf);
  return await deliver(admin, userId, "trade", [it], es, 0);
}
// EA 8.87: part of the trade closed. Keyed by the closing deal, so each partial is its own alert. R from the
// EA (the stamped entry stop), else from the money: banked / (entry risk x share closed).
export async function afterPartial(admin: Any, userId: string, ticket: number, deal: number, pct: number, r: number, pnl: number) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).trades) return;
  const me = ctx.rows.find((x) => x.ticket === ticket); if (!me || isCopy(ctx, me)) return;
  const r0 = Number(me.risk0) || 0;
  let rr = Number(r) || 0;
  if (!(Math.abs(rr) > 0) && r0 > 0 && pct > 0) rr = pnl / (r0 * pct / 100);
  const rTxt = (Number.isFinite(rr) && Math.abs(rr) >= 0.05) ? (rr >= 0 ? "+" : "−") + String(Math.round(Math.abs(rr) * 10) / 10) + "R" : "";
  const text = tradeWords(ctx, me, rTxt ? "tr_part" : "tr_part_nr", pnl).replace("{P}", String(Math.round(pct))).replace("{R}", rTxt);
  return await deliver(admin, userId, "trade", [{ rule: "tr_part", key: "tr_part:" + ticket + ":" + deal, text }], esOf(ctx.j), 0);
}
export async function afterCloseTrade(admin: Any, userId: string, ticket: number) {
  await sleep(8000);
  const ctx = await loadCtx(admin, userId); if (!ctx || !cfgOf(ctx.j).trades) return;
  const me = ctx.rows.find((r) => r.ticket === ticket); if (!me || me.pnl == null || isCopy(ctx, me)) return;
  const rule = closeAlert(ctx, me); if (!rule) return;
  const x = rule === "tr_fol" ? "" : await closeExtra(admin, ctx, me, rule, Number(me.pnl));
  let words = tradeWords(ctx, me, rule, Number(me.pnl), x);
  if (rule === "tr_fol") words = words.replace("{LEAD}", leadName(ctx, me.login));
  return await deliver(admin, userId, "trade", [item(rule, String(ticket), words, mates(ctx, me))], esOf(ctx.j), 0);
}
// the account an account copies, from its EA's last report (ctx.ea): its name in the journal, else its MT5 login
function leadName(ctx: Ctx, login: string | null): string {
  let lead = "";
  (ctx.ea || []).forEach((r: Any) => { if (!lead && r && String(r.login) === String(login || "") && r.settings && r.settings.copy_lead) lead = String(r.settings.copy_lead); });
  if (!lead) return esOf(ctx.j) ? "su Líder" : "its Lead";
  try { const a = accountFor(ctx, lead); if (a && a.name && ((ctx.j && ctx.j.lm) || {})[lead]) return String(a.name); } catch (_e) { /* the login */ }
  return "MT5 " + lead;
}

// Open now: the server's open rows that the EA is still announcing (seen in the last 2 minutes).
async function openNow(admin: Any, ctx: Ctx, userId: string, now: number): Promise<Row[]> {
  const open0 = ctx.rows.filter((r) => !r.closed_at);
  if (!open0.length) return [];
  const { data: lt } = await admin.from("live_trades").select("ticket, seen_at, closed_at").eq("account", userId).in("ticket", open0.map((r) => r.ticket));
  const live = new Set((lt || []).filter((x: Any) => !x.closed_at && x.seen_at && now - Date.parse(x.seen_at) < 120000).map((x: Any) => Number(x.ticket)));
  if (DRY) DRY_ROWS.forEach((x) => { if (!x.closed_at) live.add(Number(x.ticket)); });
  return open0.filter((r) => live.has(r.ticket) && !isCopy(ctx, r) && !sepLogin(ctx, r.login));
}

// ---------- results (12 Oct 2026): the figure of a red release, minutes after it ----------
// Nestor: "if we can get instant actuals can you build nudges with the results indicating previous, forecast and
// actual?" The figure lands in calendar_events.actual (actuals-quick a few minutes after the release, or the
// worker's own read), stamped actual_at by the table's trigger. Whoever the warning was for gets the result: the
// release is on one of their currencies, and it mattered to them - a trade open on it, their session live, or a
// release inside their session window on a day they trade. Red news only, like the warning.
//   news_out: within 12 minutes of the figure landing, and only a figure that landed within 75 minutes of the
//             release (later it is old news). The figures of one release are said together: once they are all in,
//             or four minutes after the first one landed.
//   news_fix: a later read gave a different number (actual_prev) - only to a member who was told the first one.
// The app raises the same keys on screen (news_out:E<releaseMs>:<CUR>:<title>), so a seen claim stops the push.
const RES_FRESH_MS = 12 * 60000, RES_LATE_MS = 75 * 60000, RES_WAIT_MS = 4 * 60000;
const slug = (s: string) => String(s || "").toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
export const resultKey = (atMs: number, cur: string, title: string) => "E" + atMs + ":" + cur + ":" + slug(title);
function resultLine(rule: string, es: boolean, r: Any) {
  const bits: string[] = [];
  if (/\d/.test(r.forecast || "")) bits.push(tr("w_fc", es).replace("{F}", String(r.forecast)));
  if (/\d/.test(r.previous || "")) bits.push(tr("w_pv", es).replace("{P}", String(r.previous)));
  return tr(rule, es).replace("{CUR}", r.currency).replace("{N}", String(r.title)).replace("{A}", String(r.actual))
    .replace("{W}", String(r.actual_prev || "")).replace("{X}", bits.length ? " (" + bits.join(", ") + ")" : "");
}
export async function resultsTick(admin: Any, onlyUser?: string) {
  const now = clock();
  let rows: Any[] = [];
  if (DRY && DRY_EVENTS) rows = DRY_EVENTS;
  else {
    const { data } = await admin.from("calendar_events").select("at, timed, currency, title, impact, forecast, previous, actual, actual_at, actual_prev")
      .gte("at", new Date(now - 4 * 3600000).toISOString()).lte("at", new Date(now).toISOString());
    rows = data || [];
  }
  const num = (r: Any) => /\d/.test(r.forecast || "") || /\d/.test(r.previous || "");
  const byAt: Record<string, Any[]> = {};
  rows.forEach((r) => {
    const ms = Date.parse(r.at);
    if (String(r.impact || "").toLowerCase() !== "high" || r.timed === false || !num(r) || !Number.isFinite(ms)) return;
    (byAt[ms] = byAt[ms] || []).push({ ...r, currency: String(r.currency || "").toUpperCase() });
  });
  const outs: { at: number; rule: string; r: Any }[] = [];
  for (const k of Object.keys(byAt)) {
    const at = Number(k), all = byAt[k], have = all.filter((r) => r.actual && r.actual_at);
    const fresh = have.filter((r) => now - Date.parse(r.actual_at) <= RES_FRESH_MS);
    if (!fresh.length) continue;
    const ready = have.length === all.length || have.some((r) => now - Date.parse(r.actual_at) >= RES_WAIT_MS);
    if (ready) fresh.filter((r) => !r.actual_prev && Date.parse(r.actual_at) - at <= RES_LATE_MS).forEach((r) => outs.push({ at, rule: "news_out", r }));
    fresh.filter((r) => r.actual_prev).forEach((r) => outs.push({ at, rule: "news_fix", r }));
  }
  if (!outs.length) return { results: 0 };
  let users: string[] = [];
  if (onlyUser) users = [onlyUser];
  else {
    const { data: subs } = await admin.from("push_subscriptions").select("user_id");
    users = Array.from(new Set((subs || []).map((r: Any) => String(r.user_id))));
  }
  const sent: string[] = [];
  await Promise.all(users.map(async (userId) => {
    try {
      const ctx = await loadCtx(admin, userId); if (!ctx) return;
      const c = cfgOf(ctx.j); if (!c.on || !(c.news > 0)) return;
      const tz = tzOf(ctx.j), es = esOf(ctx.j);
      const open = await openNow(admin, ctx, userId, now);
      const curs = myCurs(ctx.j);
      open.forEach((o) => cursOf(o.symbol).forEach((x) => { if (curs.indexOf(x) === -1) curs.push(x); }));
      let items: Item[] = [];
      for (const o of outs) {
        const cur = o.r.currency;
        if (curs.indexOf(cur) === -1) continue;
        const holding = open.some((x) => cursOf(x.symbol).indexOf(cur) !== -1);
        if (!holding && !newsMatters(ctx.j, tz, { at: o.at, curs: [cur], titles: [] }, now)) continue;
        items.push({ rule: o.rule, key: o.rule + ":" + resultKey(o.at, cur, o.r.title), text: resultLine(o.rule, es, o.r) });
      }
      // A correction is for someone who was told the first figure.
      const fixes = items.filter((x) => x.rule === "news_fix");
      if (fixes.length && !DRY) {
        const firstKey = (x: Item) => "news_out:" + x.key.slice("news_fix:".length);
        const { data: told } = await admin.from("nudge_pushes").select("key").eq("user_id", userId).in("key", fixes.map(firstKey)).gte("day", utcDay(now - 86400000));
        const toldSet = new Set((told || []).map((t: Any) => String(t.key)));
        items = items.filter((x) => x.rule !== "news_fix" || toldSet.has(firstKey(x)));
      }
      // The app reads the figure within seconds while a release is fresh: give an open window time to claim it.
      const r = await deliver(admin, userId, "nudge", items, es, 30000, "title_res");
      if (r && r.length) sent.push(userId.slice(0, 6) + ":" + r.join(","));
    } catch (_) { /* one member never stops the rest */ }
  }));
  return { results: outs.length, resultUsers: users.length, resultsSent: sent };
}

// ---------- the red-news timer (nudge-cron, every minute while red news is under an hour away) ----------
export async function newsTick(admin: Any) {
  const now = clock(), news = await redNews(admin, now, now + 61 * 60000);
  if (!news.length) return { news: 0 };
  // Members a phone push can reach.
  const { data: subs } = await admin.from("push_subscriptions").select("user_id");
  const everyone = Array.from(new Set((subs || []).map((r: Any) => String(r.user_id))));
  // One light read of every member's own warning window (minutes before a release; most are 15), so the full
  // context - three more reads each - is only loaded for a member whose window a release has entered. Before
  // 12 Oct 2026 every member was loaded on every minute of the hour before a release: about 17 reads a minute,
  // each one a line in the request log.
  let users = everyone;
  if (!DRY && everyone.length) {
    const { data: wins, error: werr } = await admin.from("journals").select("user_id, n:data->settings->nudges").in("user_id", everyone);
    if (!werr && wins) {
      const due = new Set<string>();
      for (const w of wins) {
        const c0 = cfgOf({ s: { nudges: w.n } });
        if (c0.on && c0.news > 0 && news.some((g) => g.at > now && g.at - now <= c0.news * 60000)) due.add(String(w.user_id));
      }
      users = everyone.filter((u) => due.has(u));
    }
  }
  if (!users.length) return { news: news.length, users: 0, sent: [] };
  const out: string[] = [];
  await Promise.all(users.map(async (userId) => {
    try {
      const ctx = await loadCtx(admin, userId); if (!ctx) return;
      const c = cfgOf(ctx.j); if (!c.on || !(c.news > 0)) return;
      const tz = tzOf(ctx.j), es = esOf(ctx.j);
      const open = await openNow(admin, ctx, userId, now);
      const curs = myCurs(ctx.j);
      open.forEach((o) => cursOf(o.symbol).forEach((x) => { if (curs.indexOf(x) === -1) curs.push(x); }));
      const items: Item[] = [];
      for (const g0 of news) {
        if (!(g0.at > now && g0.at - now <= c.news * 60000)) continue;
        const g = forCurs(g0, curs); if (!g) continue;
        const holders = open.filter((o) => cursOf(o.symbol).some((x) => g.curs.indexOf(x) !== -1));
        if (holders.length) holders.forEach((o) => items.push(item("news_hold", String(o.ticket), newsLine("news_hold", es, g, g.at - now, tz), mates(ctx, o))));
        else if (newsMatters(ctx.j, tz, g, now)) items.push({ rule: "news_soon", key: "news_soon:E" + g.at, text: newsLine("news_soon", es, g, g.at - now, tz) });
      }
      // The app shows these on a 20 s timer: give an open window time to claim them first.
      const r = await deliver(admin, userId, "nudge", items, es, 30000);
      if (r && r.length) out.push(userId.slice(0, 6) + ":" + r.join(","));
    } catch (_) { /* one member never stops the rest */ }
  }));
  return { news: news.length, users: users.length, sent: out };
}
