// End-to-end test (Nestor, 25 Dec 2026: "is the market open today? i can see the candle countdown working but it also says at the bottom connecting
// to your MT5 and also on the greeting it says"): Christmas Day and New Year's Day are a closed market everywhere, unless prices move.
// Run: python tests/browser_test.py tests/shutday_e2e.js
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  var RealDate = Date;
  try {
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB && window.__stLC && window.__stBankHolidays); i++) await W(100);
    await W(800);
    var B = window.__stBankHolidays, U = function (y, m, d, h) { return new Date(y, m - 1, d, h || 9); };
    var a = B.shut(false, U(2026, 12, 25)), hh = ('0' + new Date(RealDate.UTC(2026, 11, 27, 22)).getHours()).slice(-2);
    ok('Friday Christmas Day: opens on Sunday at 22:00 UTC', a && a.name === 'Christmas Day' && a.opens === RealDate.UTC(2026, 11, 27, 22) && a.when === 'on Sunday at ' + hh + ':00', a);
    var b = B.shut(false, U(2025, 1, 1)); ok('a Wednesday New Year\'s Day: opens that evening', b && b.opens === RealDate.UTC(2025, 0, 1, 22) && /^today at /.test(b.when), b);
    ok('...and once open, no longer said', B.shut(false, new Date(RealDate.UTC(2025, 0, 1, 22, 30))) === null);
    ok('other bank holidays and the days around are not closed', !B.shut(false, U(2026, 12, 24)) && !B.shut(false, U(2026, 12, 28)) && !B.shut(false, U(2026, 10, 12)) && !B.shut(false, U(2027, 12, 25)));
    var n = B.notice(false, U(2026, 12, 23)); ok('the heads-up before it says the market is closed', /Christmas Day.*The forex market is closed all day\./.test(n) && !/liquidity/.test(n), n);
    ok('...Columbus Day still says thinner liquidity', /thinner liquidity/.test(B.notice(false, U(2026, 10, 9))));
    // the greeting, the clock pinned
    var pin = function (t) { var F = function () { var g = arguments; if (!(this instanceof F)) return new RealDate(t).toString(); return g.length ? new (Function.prototype.bind.apply(RealDate, [null].concat([].slice.call(g))))() : new RealDate(t); };
      F.now = function () { return t; }; F.parse = RealDate.parse; F.UTC = RealDate.UTC; F.prototype = RealDate.prototype; window.Date = F; };
    var g = document.getElementById('bias-greeting'), rv = document.querySelector('.bias-greeting[data-greeting-context="review"]');
    var draw = function () { [g, rv].forEach(function (e) { if (e) { e.__greetSeed = null; e.__greetSrcRaw = null; } }); renderBiasGreeting(); return [g, rv].map(function (e) { return e ? e.textContent : ''; }); };
    pin(new RealDate(2026, 11, 25, 9).getTime()); var t = draw(); window.Date = RealDate;
    ok('Session Bias and Session Review: closed today, and when it opens', t.every(function (x) { return /^The forex market is closed today for Christmas Day, .+\. It opens again on Sunday at \d\d:00, so enjoy the day off\./.test(x); }), t);
    ok('...no wider spreads, no second line about today', t.every(function (x) { return !/spreads|Today is Christmas/.test(x); }), t);
    // "Session live" and the weekly rule on Christmas morning
    var ks = JSON.stringify([data.settings.sessions, data.settings.tradingDays, data.activatedDays, data.weeklyCommitments]); data.activatedDays = [];
    data.settings.sessions = [{ name: 'London', start: '08:00', end: '10:00' }]; data.settings.tradingDays = [1, 2, 3, 4, 5];
    pin(new RealDate(2026, 11, 25, 9).getTime()); var lv = isSessionLive(), td = window.__stIsTradingDay(5), lt = window.__stLastTradingDay(); window.Date = RealDate;
    ok('Christmas Day inside the session window: no session live, not a trading day', !lv && !td, [lv, td]); ok('...and that week ends on the Thursday', lt === 4, lt);
    data.settings.tradingDays = [0, 1, 2, 3, 4, 5, 6]; pin(new RealDate(2026, 11, 25, 9).getTime()); lv = window.__stIsTradingDay(5); window.Date = RealDate; ok('...someone who trades weekends (crypto) still trades', lv);
    data.settings.tradingDays = [1, 2, 3, 4, 5]; pin(new RealDate(2026, 10, 20, 9).getTime()); lv = window.__stIsTradingDay(5); lt = window.__stLastTradingDay(); window.Date = RealDate; ok('an ordinary Friday is a trading day and ends the week', lv && lt === 5, [lv, lt]);
    ks = JSON.parse(ks); data.settings.sessions = ks[0]; data.settings.tradingDays = ks[1]; data.activatedDays = ks[2];
    pin(new RealDate(2026, 10, 18, 9).getTime()); t = draw(); window.Date = RealDate; ok('a normal Wednesday: not said', t.every(function (x) { return x && !/market is closed today for/.test(x); }), t);
    // the charts
    var P = window.__stPractice, LC = window.__stLC, LV = P._lv(), fx = { cls: 'fx', raw: 'EURUSD' }, at = function (iso) { LV.toff = RealDate.parse(iso) - RealDate.now(); };
    at('2026-12-25T09:00:00Z'); ok('Live on Christmas Day shows the last session, 24 Dec', P._liveDay(fx) === '2026-12-24', P._liveDay(fx));
    ok('...crypto trades on', P._liveDay({ cls: 'crypto', raw: 'BTCUSD' }) === '2026-12-25');
    at('2026-12-26T12:00:00Z'); ok('the Saturday after: still 24 Dec', P._liveDay(fx) === '2026-12-24');
    at('2026-12-27T22:30:00Z'); ok('Sunday evening, open: Monday', P._liveDay(fx) === '2026-12-28', P._liveDay(fx));
    at('2026-12-23T09:00:00Z'); ok('a normal day: that day', P._liveDay(fx) === '2026-12-23');
    at('2026-12-25T09:00:00Z'); window.__stLcForce = true; await W(1200); window.STCloud.syncToken = 'st-test-shutday'; P._cfg().sym = 'EURUSD'; P._cfg().resume = null; document.querySelector('.tab[data-page="livecharts"]').click(); for (i = 0; i < 100 && !(P._s() && P._s().live && P._panes().length); i++) await W(100); await W(1500);
    var S = P._s(), gi = LC.greetInfo(), bar = Array.prototype.map.call(document.querySelectorAll('span'), function (e) { return e.childElementCount ? '' : e.textContent; }).filter(function (x) { return /Market closed for|Connecting to your MT5/.test(x); });
    ok('the charts\' greeting knows why, and when it opens', gi && gi.shut && gi.shut.name === 'Christmas Day' && /^Sun \d\d:00$/.test(gi.shut.opens), gi);
    ok('the bottom bar says it, not "Connecting to your MT5"', bar.length && bar.every(function (x) { return /^Market closed for Christmas Day · opens Sun \d\d:00/.test(x); }), bar);
    var cds = []; var ax0 = window.__stAxisLbl; P._panes().forEach(function (p) { var o = window.__stAxisLbl(p.series), s0 = o.set; o.set = function (k, v) { if (k === 'cd') cds.push(v); return s0.apply(o, arguments); }; });
    await W(2300); ok('no countdown on a closed market', cds.length > 0 && cds.every(function (v) { return v == null; }), cds.length);
    // prices decide: once they move, it is open
    S.px = { b: 1.07, a: 1.0701, c: RealDate.now(), k: 0 }; ok('a first price is not a move: still closed', P._liveDay(S.sym) === '2026-12-24');
    S.px = { b: 1.0702, a: 1.0703, c: RealDate.now(), k: 1 }; ok('a price that moves: open, Live goes to today', P._liveDay(S.sym) === '2026-12-25' && !LC.greetInfo().shut, P._liveDay(S.sym));
  } catch (e) { out.push({ name: 'ran to the end', ok: false, got: String(e && e.stack || e) }); }
  window.Date = RealDate;
  return out;
})()
