// ============================================================
//  Session Terminal : live-trade  (Supabase Edge Function)
//
//  The MT5 EA POSTs a LIVE status event here (open / close). This
//  function mirrors ingest-trade's auth exactly:
//    1. looks up the account by its sync_token (per-user secret)
//    2. checks that account is on a PAID plan (any tier) or still inside its free trial
//    3. writes to live_trades (service role), keyed by the real UUID
//
//  Event types:
//    { event:"open",  token, ticket, symbol, direction, lots?, risk?, login? }
//        -> upsert a row (direction = 'long' | 'short')
//           lots / risk (money lost at the stop) from EA 8.6, stored only
//           when sent - so an older EA, or a re-announce with the stop at
//           break-even, never nulls a value already stored.
//    { event:"close", token, ticket, pnl, reason?, login? }
//        -> set pnl + closed_at (and, EA 8.86, why it closed: sl / tp / so / manual / ea) on that ticket's row
//    { event:"be", token, ticket, login, symbol, direction }   (EA 8.86)
//        -> the stop reached the entry: be_at on that ticket's row (the first time only)
//    { event:"sl", token, ticket, login, symbol, direction, sl, lock_r, lock_money }   (EA 8.87)
//        -> the stop moved further into profit (break-even, the trailing ladder, or by hand): what is locked
//           in now; the first one also stamps be_at
//    { event:"partial", token, ticket, deal, login, symbol, direction, lots, left, pct, r, pnl }   (EA 8.87)
//        -> part of the trade closed: the share of the original size, the R and the money of that deal
//    { event:"alert", token, id, px, symbol, login[, zx] }   (EA 8.99; zx "in" / "out": a zone entered or left, EA 9.05)
//        -> price reached one of the member's price alerts: marked fired once and pushed to the phone (afterAlert)
//    { event:"copy_fail", token, login, ticket, lead, symbol, direction, lots, retcode, kind, why }   (EA 9.19; or { ..., ok:true } to take it back)
//        -> a Follow account did not take a Lead trade (ticket = the Lead's position): one row in copy_refusals, which the app
//           shows at once, and a trade alert on the phone unless a window showed it
//    { event:"settings", token, login, symbol, ea_version, settings:{...} }   (EA 8.6; 8.83 adds copy_*)
//        -> the EA's own settings right now (risk, stop limits, take profit,
//           break-even, daily trade cap): upsert ea_settings, and when a real
//           setting changed, one ea_settings_log row naming what changed.
//           Sent at start, on every change, and every 5 min as a backstop -
//           the repeat logs nothing, because nothing changed.
//
//  BE / win / lose is decided in the APP (from your risk rules),
//  not here — this only stores the raw money P&L.
//
//  Phone nudges + trade alerts (2 Oct 2026, see ../_shared/nudges.ts): every open / close / be also
//  updates nudge_trades (the server's own memory of the member's trades - live_trades is cleared by
//  the app) and, after the response, judges the event a few seconds later and pushes to the phone
//  whatever no open window showed.
//
//  Deploy with "Verify JWT" turned OFF (the sync_token in the body
//  is the security check, same as ingest-trade).
// ============================================================

import { createClient } from "jsr:@supabase/supabase-js@2";
import { afterAlert, afterBE, afterClose, afterCloseTrade, afterCopyFail, afterEaChange, afterLock, afterOpen, afterOrder, afterPartial, afterRisk, afterWiden, checkNoStop, utcDay } from "../_shared/nudges.ts";

// deno-lint-ignore no-explicit-any
declare const EdgeRuntime: { waitUntil(p: Promise<any>): void } | undefined;
// Work that runs after the EA has its answer (the EA never waits on the nudges).
const SETTLE_MS = 30000;   // a trade's first 30 s: the EA re-anchoring its stop onto the fill (19 Oct 2026)
function later(what: string, p: Promise<unknown>) {
  const q = p.then((r) => { if (r && (r as unknown[]).length) console.log("nudge", what, JSON.stringify(r)); })
    .catch((e) => console.error("nudge", what, String(e && (e as Error).stack || e)));
  try { if (typeof EdgeRuntime !== "undefined" && EdgeRuntime) EdgeRuntime.waitUntil(q); } catch (_) { /* local runs */ }
}
const FRESH_MS = 5 * 60 * 1000;   // an open older than this is history, not news (as in the app)
const TRIAL_DAYS = 14;            // keep in step with ingest-trade and with TRIAL_DAYS in app.html

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: cors() });
  }
  if (req.method !== "POST") {
    return json({ error: "method not allowed" }, 405);
  }

  let body: any;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad json" }, 400);
  }

  const { token, event, ticket } = body ?? {};
  const ticketStr = (ticket === undefined || ticket === null) ? "" : String(ticket).trim();
  const isSettings = event === "settings";          // no ticket: it describes the EA, not a trade
  const isAlert = event === "alert";                // no ticket either: a price alert of the member's
  if (
    !token ||
    (event !== "open" && event !== "close" && event !== "be" && event !== "sl" && event !== "partial" && event !== "copy_fail" && event !== "order" && !isSettings && !isAlert) ||
    (!isSettings && !isAlert && (!ticketStr || ticketStr === "0" || ticketStr === "null" || ticketStr === "undefined"))
  ) {
    return json({ error: "empty or malformed live event" }, 400);
  }

  // 1. Resolve the sync_token to an account (same as ingest-trade).
  const { data: prof, error: pErr } = await admin
    .from("profiles")
    .select("id, is_paid, created_at, trial_days, trial_ended_at")
    .eq("sync_token", String(token))
    .maybeSingle();
  if (pErr)  return json({ error: "profile lookup failed" }, 500);
  if (!prof) return json({ error: "unknown token" }, 403);

  // 2. Paid on any tier, OR still inside the free trial (12 Oct 2026, Nestor: "give free trial access too").
  //    The live feed used to need a paid plan while the trade sync next door (ingest-trade) already let a trial
  //    in: a trial member saw their closed trades arrive but never a live card or a live nudge - the very things
  //    the adverts show under "Free for fourteen days". Same rule as the app's trialExpired(): the trial runs
  //    trial_days (14 unless set) from created_at, and an unreadable signup date fails OPEN.
  if (prof.is_paid !== true) {
    const created = prof.created_at ? Date.parse(String(prof.created_at)) : NaN;
    const days = Number(prof.trial_days) > 0 ? Number(prof.trial_days) : TRIAL_DAYS;
    const ended = prof.trial_ended_at ? Date.parse(String(prof.trial_ended_at)) : NaN;   // ended early by the admin (profiles.trial_ended_at, Settings > Business > End trial, 22 Oct 2026)
    const expired = (Number.isFinite(created) && Date.now() >= created + days * 86400000) || (Number.isFinite(ended) && Date.now() >= ended);
    if (expired) return json({ error: "live status requires a paid plan" }, 402);
  }

  const userId = String(prof.id); // real account UUID

  // A price alert reached (EA 8.99): the EA has its answer at once; the alert is marked and pushed straight after.
  if (isAlert) {
    const id = String(body.id ?? "").trim().slice(0, 40), px = Number(body.px), zx = String(body.zx ?? "").slice(0, 3);
    if (!/^[0-9a-f-]{36}$/i.test(id)) return json({ error: "bad alert id" }, 400);
    later("alert", afterAlert(admin, userId, id, px, zx));
    return json({ ok: true });
  }

  // A copy a Follow account did not take (EA 9.19, 2 Nov 2026: OneFunded's "AutoTrading disabled by server" on 30 Oct, and the app silent).
  if (event === "copy_fail") {
    const login = String(body.login ?? "").trim().slice(0, 32);
    if (!login) return json({ error: "no login" }, 400);
    if (body.ok === true) {   // the copy was there after all, or got copied once it could
      await admin.from("copy_refusals").delete().eq("user_id", userId).eq("login", login).eq("ticket", ticketStr);
      return json({ ok: true });
    }
    const row = {
      user_id: userId, login, ticket: ticketStr.slice(0, 32), lead: String(body.lead ?? "").slice(0, 32) || null,
      symbol: String(body.symbol ?? "").slice(0, 32) || null, direction: body.direction === "short" ? "short" : "long",
      lots: Number.isFinite(Number(body.lots)) ? Number(body.lots) : null, retcode: Math.trunc(Number(body.retcode)) || 0,
      kind: ["refused", "skip", "wait", "close", "cancel"].includes(body.kind) ? body.kind : "refused", why: String(body.why ?? "").slice(0, 200),
      at: new Date().toISOString(),
    };
    const { error: cErr } = await admin.from("copy_refusals").upsert(row, { onConflict: "user_id,login,ticket" });
    if (cErr) return json({ error: cErr.message }, 500);
    await admin.from("copy_refusals").delete().eq("user_id", userId).lt("at", new Date(Date.now() - 7 * 86400000).toISOString());
    later("copy", afterCopyFail(admin, userId, row));
    return json({ ok: true });
  }

  // A pending order placed, moved, cancelled or expired (EA 9.26, 29 Dec 2026): one row per order and what happened, kept 7 days.
  if (event === "order") {
    const login = String(body.login ?? "").trim().slice(0, 32), act = String(body.act ?? ""), kind = String(body.kind ?? ""), price = Number(body.price);
    if (!login || !["placed", "moved", "cancelled", "expired"].includes(act) || !/^(buy|sell)_(limit|stop|stop_limit)$/.test(kind) || !(price > 0)) return json({ error: "bad order event" }, 400);
    const row = {
      user_id: userId, login, ticket: ticketStr.slice(0, 32), act, kind, symbol: String(body.symbol ?? "").slice(0, 32) || null, price,
      digits: Math.min(8, Math.max(0, Math.trunc(Number(body.digits)) || 0)), lots: Number.isFinite(Number(body.lots)) ? Number(body.lots) : null, at: new Date().toISOString(),
    };
    const { data: was } = await admin.from("order_events").select("price").eq("user_id", userId).eq("login", login).eq("ticket", row.ticket).eq("act", act).maybeSingle();
    if (was && (act !== "moved" || Number(was.price) === price)) return json({ ok: true });   // a repeat
    const { error: oErr } = await admin.from("order_events").upsert(row, { onConflict: "user_id,login,ticket,act" });
    if (oErr) return json({ error: oErr.message }, 500);
    await admin.from("order_events").delete().eq("user_id", userId).lt("at", new Date(Date.now() - 7 * 86400000).toISOString());
    later("order", afterOrder(admin, userId, row));
    return json({ ok: true });
  }

  if (isSettings) {
    const login = String(body.login ?? "").trim().slice(0, 32);
    const symbol = (typeof body.symbol === "string") ? body.symbol.trim().slice(0, 32) : "";
    const settings = (body.settings && typeof body.settings === "object" && !Array.isArray(body.settings)) ? body.settings : null;
    if (!login || !settings) return json({ error: "empty settings" }, 400);
    const { data: prev, error: rErr } = await admin
      .from("ea_settings")
      .select("settings")
      .eq("user_id", userId).eq("login", login).eq("symbol", symbol)
      .maybeSingle();
    if (rErr) return json({ error: rErr.message }, 500);
    const { error: uErr } = await admin
      .from("ea_settings")
      .upsert({
        user_id: userId, login, symbol, settings,
        ea_version: (typeof body.ea_version === "string") ? body.ea_version.slice(0, 16) : null,
        updated_at: new Date().toISOString(),
      }, { onConflict: "user_id,login,symbol" });
    if (uErr) return json({ error: uErr.message }, 500);
    // The first snapshot is a baseline, not a change - there is nothing to compare it with.
    const changed = prev ? changedKeys(prev.settings, settings) : [];
    if (changed.length) {
      const { data: lRow, error: lErr } = await admin
        .from("ea_settings_log")
        .insert({ user_id: userId, login, symbol, changed, before: prev!.settings, after: settings })
        .select("id, changed_at")
        .maybeSingle();
      if (lErr) return json({ error: lErr.message }, 500);
      // Loosening the EA mid-session or after a loss: a phone nudge too (as the app's eaChanged).
      if (lRow) later("ea", afterEaChange(admin, userId, Number(lRow.id), prev!.settings, settings, Date.parse(lRow.changed_at) || Date.now(), login));
    }
    return json({ ok: true, changed }, 200);
  }

  if (event === "open") {
    const dir = (body.direction === "short" || body.direction === "sell") ? "short" : "long";
    const row = {
      account:   userId,
      ticket:    Number(ticket),
      symbol:    (typeof body.symbol === "string") ? body.symbol : null,
      direction: dir,
      pnl:       null,
      closed_at: null,
      // Every re-announce (every 20s while the EA runs) refreshes this, so an old seen_at means the
      // EA / PC / MT5 is off and the app says so instead of showing the trade as active.
      seen_at:   new Date().toISOString(),
    } as Record<string, unknown>;
    const lots = numOrNull(body.lots), risk = numOrNull(body.risk), login = loginOf(body.login);
    if (lots !== null && lots > 0) row.lots = lots;
    if (risk !== null && risk > 0) row.risk = risk;
    if (login) row.login = login;
    // Upsert so a re-sent "open" (EA restart) doesn't create duplicates.
    const { error } = await admin
      .from("live_trades")
      .upsert(row, { onConflict: "account,ticket", ignoreDuplicates: false });
    if (error) return json({ error: error.message }, 500);
    try { await rememberOpen(userId, Number(ticket), row.symbol as string | null, dir, login, (risk !== null && risk > 0) ? risk : null); }
    catch (e) { console.error("nudge open", String(e)); }
    return json({ ok: true }, 200);
  }

  if (event === "partial") {
    const t = Number(ticket), at = new Date().toISOString(), login = loginOf(body.login);
    const deal = Number(body.deal) || 0, pct = numOrNull(body.pct) ?? 0, r = numOrNull(body.r) ?? 0, pnl = numOrNull(body.pnl) ?? 0;
    const dir = (body.direction === "short" || body.direction === "sell") ? "short" : "long";
    try {
      const { data: nt } = await admin.from("nudge_trades").select("ticket").eq("user_id", userId).eq("ticket", t).maybeSingle();
      if (!nt) {
        const openedAt = await liveOpenedAt(userId, t);
        await admin.from("nudge_trades").insert({ user_id: userId, ticket: t, login, symbol: strOrNull(body.symbol), direction: dir, opened_at: openedAt });
      }
      await admin.from("live_trades").update({ part_at: at, part_deal: deal, part_pct: pct, part_r: r, part_pnl: pnl }).eq("account", userId).eq("ticket", t);
      if (deal) later("partial", afterPartial(admin, userId, t, deal, pct, r, pnl));
    } catch (e) { console.error("nudge partial", String(e)); }
    return json({ ok: true }, 200);
  }

  if (event === "sl") {
    const t = Number(ticket), at = new Date().toISOString(), login = loginOf(body.login);
    const sl = numOrNull(body.sl), lockR = numOrNull(body.lock_r), lockM = numOrNull(body.lock_money);
    const dir = (body.direction === "short" || body.direction === "sell") ? "short" : "long";
    try {
      const { data: nt } = await admin.from("nudge_trades").select("be_at, closed_at, lock_sl, direction").eq("user_id", userId).eq("ticket", t).maybeSingle();
      if (nt && nt.closed_at) return json({ ok: true }, 200);
      const d = ((nt && nt.direction) || dir) === "short" ? -1 : 1;
      // The EA re-announces after a restart: only a stop FURTHER than the last one known is a new step.
      if (nt && nt.lock_sl != null && sl !== null && (sl - Number(nt.lock_sl)) * d <= 0) return json({ ok: true }, 200);
      const first = !nt || !nt.be_at;
      const lock: Record<string, unknown> = { lock_sl: sl, lock_r: (lockR !== null && lockR > 0) ? lockR : null, lock_money: lockM };
      if (!nt) {
        const openedAt = await liveOpenedAt(userId, t);
        const { error: iErr } = await admin.from("nudge_trades").insert({ user_id: userId, ticket: t, login, symbol: strOrNull(body.symbol), direction: dir, opened_at: openedAt, be_at: at, ...lock });
        if (iErr) return json({ ok: true }, 200);
      } else {
        await admin.from("nudge_trades").update(first ? { ...lock, be_at: at } : lock).eq("user_id", userId).eq("ticket", t);
      }
      // The app's copy: be_at and lock_at carry the SAME time on the first move, which is how it tells the first.
      const lv: Record<string, unknown> = { lock_r: lock.lock_r, lock_money: lockM, lock_at: at };
      if (first) lv.be_at = at;
      await admin.from("live_trades").update(lv).eq("account", userId).eq("ticket", t);
      later("trail", afterLock(admin, userId, t, first));
    } catch (e) { console.error("nudge sl", String(e)); }
    return json({ ok: true }, 200);
  }

  if (event === "be") {
    const t = Number(ticket), at = new Date().toISOString(), login = loginOf(body.login);
    await admin.from("live_trades").update({ be_at: at }).eq("account", userId).eq("ticket", t).is("be_at", null);
    try {
      const { data: nt } = await admin.from("nudge_trades").select("be_at, closed_at").eq("user_id", userId).eq("ticket", t).maybeSingle();
      if (!nt) {
        const dir = (body.direction === "short" || body.direction === "sell") ? "short" : "long";
        const openedAt = await liveOpenedAt(userId, t);
        const { error: iErr } = await admin.from("nudge_trades").insert({ user_id: userId, ticket: t, login, symbol: strOrNull(body.symbol), direction: dir, opened_at: openedAt, be_at: at });
        if (!iErr) later("be", afterBE(admin, userId, t));
      } else if (!nt.be_at && !nt.closed_at) {
        await admin.from("nudge_trades").update({ be_at: at }).eq("user_id", userId).eq("ticket", t).is("be_at", null);
        later("be", afterBE(admin, userId, t));
      }
    } catch (e) { console.error("nudge be", String(e)); }
    return json({ ok: true }, 200);
  }

  // event === "close": stamp the money P&L + close time on that ticket's row.
  const closedAt = new Date().toISOString(), reason = reasonOf(body.reason), cLogin = loginOf(body.login);
  const upd: Record<string, unknown> = { pnl: numOrNull(body.pnl), closed_at: closedAt };
  if (reason) upd.close_reason = reason;
  if (cLogin) upd.login = cLogin;
  const { error } = await admin
    .from("live_trades")
    .update(upd)
    .eq("account", userId)
    .eq("ticket", Number(ticket));
  if (error) return json({ error: error.message }, 500);
  try { await rememberClose(userId, Number(ticket), numOrNull(body.pnl), closedAt, reason, cLogin); }
  catch (e) { console.error("nudge close", String(e)); }
  return json({ ok: true }, 200);
});

// ---- The server's memory of the member's trades (nudge_trades), and the checks each event starts ----
async function liveOpenedAt(userId: string, t: number) {
  const { data } = await admin.from("live_trades").select("opened_at").eq("account", userId).eq("ticket", t).maybeSingle();
  return (data && data.opened_at) || new Date().toISOString();
}
async function rememberOpen(userId: string, t: number, symbol: string | null, dir: string, login: string | null, risk: number | null) {
  const { data: nt } = await admin.from("nudge_trades").select("opened_at, risk0, risk, login, closed_at").eq("user_id", userId).eq("ticket", t).maybeSingle();
  if (!nt) {
    // First sight. A position the feed lost and the EA re-announced keeps its row, so it is never "new" again.
    const openedAt = await liveOpenedAt(userId, t);
    const { error } = await admin.from("nudge_trades").insert({ user_id: userId, ticket: t, login, symbol, direction: dir, opened_at: openedAt, risk0: risk, risk });
    if (!error && Date.now() - Date.parse(openedAt) <= FRESH_MS) later("open", afterOpen(admin, userId, t));
    return;
  }
  if (nt.closed_at) return;
  const set: Record<string, unknown> = {};
  if (login && !nt.login) set.login = login;
  const age = Date.now() - Date.parse(nt.opened_at);
  // The first 30 s are the trade SETTLING (19 Oct 2026): MT5 fills, then the EA moves the stop onto the real fill 50 ms later, and a
  // risk announced in between (a 4.7-pip stop that became 4.0) is not the trade's. While settling, the latest figure is the risk it was
  // taken with; after that the largest one is kept, as before.
  const settling = age < SETTLE_MS;
  const firstRisk = risk !== null && !(Number(nt.risk0) > 0);
  if (risk !== null && (firstRisk || (settling && Number(nt.risk0) !== risk))) { set.risk0 = risk; set.risk = risk; }
  else if (risk !== null && risk > (Number(nt.risk) || 0)) set.risk = risk;
  if (Object.keys(set).length) await admin.from("nudge_trades").update(set).eq("user_id", userId).eq("ticket", t);
  // The risk arrived after the open (the stop goes on a moment after the fill): judged once the trade has settled (afterRisk waits).
  if (firstRisk && age <= FRESH_MS) later("risk", afterRisk(admin, userId, t));
  // The stop moved away: more than 10% above the risk the trade was taken with (each new high is checked once) - never while settling.
  if (!settling && !set.risk0 && set.risk && Number(nt.risk0) > 0 && (set.risk as number) > Number(nt.risk0) * 1.1) later("widen", afterWiden(admin, userId, t));
  // A minute in, still announced, never a stop: once per trade (a quick look before the full check).
  if (risk === null && !(Number(nt.risk0) > 0) && age >= 60000 && age <= 30 * 60000) {
    const { data: done } = await admin.from("nudge_pushes").select("key").eq("user_id", userId).eq("day", utcDay(Date.now())).eq("key", "no_stop:" + t).maybeSingle();
    if (!done) later("no_stop", checkNoStop(admin, userId, t));
  }
}
async function rememberClose(userId: string, t: number, pnl: number | null, closedAt: string, reason: string | null, login: string | null) {
  const { data: nt } = await admin.from("nudge_trades").select("closed_at, login").eq("user_id", userId).eq("ticket", t).maybeSingle();
  if (nt && nt.closed_at) return;                                   // a repeat
  if (!nt) {
    const { data: lt } = await admin.from("live_trades").select("symbol, direction, opened_at, risk").eq("account", userId).eq("ticket", t).maybeSingle();
    const { error } = await admin.from("nudge_trades").insert({
      user_id: userId, ticket: t, login, symbol: lt ? lt.symbol : null, direction: lt ? lt.direction : null,
      opened_at: (lt && lt.opened_at) || closedAt, risk0: lt && lt.risk > 0 ? lt.risk : null, risk: lt && lt.risk > 0 ? lt.risk : null,
      closed_at: closedAt, pnl, close_reason: reason,
    });
    if (error) return;
  } else {
    const set: Record<string, unknown> = { closed_at: closedAt, pnl, close_reason: reason };
    if (login && !nt.login) set.login = login;
    await admin.from("nudge_trades").update(set).eq("user_id", userId).eq("ticket", t).is("closed_at", null);
  }
  if (pnl === null) return;
  later("close", afterClose(admin, userId, t));
  later("trade", afterCloseTrade(admin, userId, t));
}
function strOrNull(v: unknown) { return (typeof v === "string" && v.trim()) ? v.trim().slice(0, 32) : null; }
function loginOf(v: unknown) { const x = (v === undefined || v === null) ? "" : String(v).trim(); return /^\d{1,20}$/.test(x) && x !== "0" ? x : null; }
function reasonOf(v: unknown) { const x = String(v ?? ""); return ["sl", "tp", "so", "manual", "ea", "pc", "fol", "other"].indexOf(x) !== -1 ? x : null; }   // fol: EA 9.18, opened on a Follow account

// Values that move on their own - risk in money follows the balance on a % setting, the day's
// trade count and the currency are facts about the moment - are sent for display, never counted
// as a CHANGE to the settings. So is the trade copier's state (EA 8.83: role, the Lead a Follow
// account copies, how many follow accounts a Lead has) - it is how the app groups copies, not a
// risk setting the member changed. Nor is where the EA runs (EA 9.11, 23 Oct 2026: "cloud" - on Session Terminal's server),
// nor the account's broker, server and first deposit (EA 9.12: what the Accounts tab reads from MT5), its balance and total deposits (EA 9.23).
const VOLATILE = new Set(["risk_money", "trades_today", "currency", "copy_role", "copy_lead", "copy_followers", "cloud", "company", "server", "start_bal", "bal", "dep_total"]);
function changedKeys(a: any, b: any): string[] {
  const out: string[] = [];
  const keys = new Set([...Object.keys(a ?? {}), ...Object.keys(b ?? {})]);
  for (const k of keys) {
    if (VOLATILE.has(k)) continue;
    if (JSON.stringify(a?.[k] ?? null) !== JSON.stringify(b?.[k] ?? null)) out.push(k);
  }
  return out.sort();
}

function numOrNull(v: unknown): number | null {
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}

function cors() {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "authorization, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  };
}

function json(obj: unknown, status: number) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { "content-type": "application/json", ...cors() },
  });
}