(async function () {
  // Trade Replay gets the Eraser and AI range (Nestor, 1 Dec 2026: "Trade Replay is meant to match Replay ... yes"): under the cross in its left rail,
  // the same behaviour as in Charts; AI range sends only candles already played. The assistant is a stand-in (window.STAI.askRange).
  // Run: python tests/browser_test.py tests/trade_replay_tools_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    window.__stPlatOff = false; window.__stLcForce = true;
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB && window.__stReplay && window.__stArKit && window.STAI); i++) await W(100);
    await W(1000);
    var sent = null; window.STAI.askRange = async function (rg) { sent = rg; await W(50); return 'It dropped **8 pips**.\n- one\n- two'; };
    var R = window.__stReplay;
    R.open({ mt5Ticket: 999999933, symbol: 'EURUSD', side: 'short', entryPrice: 1.13215, closePrice: 1.13095, openTime: '2026-10-01T09:00:00Z', closeTime: '2026-10-01T10:00:00Z', slPips: 10 });
    for (var k = 0; k < 120 && !(R._s() && R._s().chart && R._s().bars && R._s().bars.length); k++) await W(100); await W(1000);
    var S = R._s(), chart = document.getElementById('strp-chart'), r = chart.getBoundingClientRect(), ts = S.chart.timeScale();
    var mev = function (t, x, y, b, btn) { var el = document.elementFromPoint(r.left + x, r.top + y) || chart; el.dispatchEvent(new MouseEvent(t, { clientX: r.left + x, clientY: r.top + y, bubbles: true, cancelable: true, button: btn || 0, buttons: b, detail: 1 })); };
    var era = document.querySelector('[data-rera]'), air = document.querySelector('[data-rair]'), cur = document.querySelector('.strp-plcur');
    ok('Trade Replay: the Eraser and AI range under the cross in the left rail', era && air && cur && cur.nextElementSibling === era && era.nextElementSibling === air, [!!era, !!air, !!cur]);
    // ---- the Eraser ----
    var bi = Math.max(5, S.cursor - 25), bp = S.bars[bi].close, sp = 0.0008;
    var d1 = { type: 'rect', a: { idx: bi, price: bp + sp }, b: { idx: bi + 6, price: bp - sp } }; S.drawings.push(d1); S.sel = null; document.getElementById('strp-scrub').dispatchEvent(new Event('input', { bubbles: true })); await W(300);
    var mx = (ts.logicalToCoordinate(bi + 3 + (S._preN || 0)) || 0), my = S.series.priceToCoordinate(bp);
    var lx = ts.logicalToCoordinate(bi + 3); mx = lx; for (var q = 0; q < 300 && !(window.__stReplay._s().drawings.indexOf(d1) >= 0); q++) await W(10);
    era.click(); await W(100);
    ok('the Eraser on, the cross off', era.classList.contains('on') && !cur.classList.contains('on'));
    var n0 = S.drawings.length; var hx = null; for (var xx = 20; xx < r.width - 80 && hx == null; xx += 4) { mev('mousemove', xx, my, 0); if (/svg/.test(chart.style.cursor)) hx = xx; }
    ok('over the rectangle: the eraser cursor', hx != null, chart.style.cursor.slice(0, 20));
    if (hx != null) { mev('mousedown', hx, my, 1); mev('mouseup', hx, my, 0); await W(100); }
    ok('a click deletes it', S.drawings.length === n0 - 1 && S.drawings.indexOf(d1) < 0, [n0, S.drawings.length]);
    mev('mousedown', r.width / 2, r.height / 2, 2, 2); var cm = new MouseEvent('contextmenu', { clientX: r.left + r.width / 2, clientY: r.top + r.height / 2, bubbles: true, cancelable: true, button: 2 }); (document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2) || chart).dispatchEvent(cm); await W(100);
    ok('a right-click puts it away, back to the cross', !era.classList.contains('on') && cur.classList.contains('on'));
    // ---- AI range ----
    air.click(); await W(100);
    var xa = ts.logicalToCoordinate(Math.max(0, S.cursor - 40)), xb = ts.logicalToCoordinate(S.cursor + 30);
    if (xb == null || xb > r.width - 80) xb = r.width - 90;
    mev('mousedown', xa, r.height / 2, 1); for (var s2 = 1; s2 <= 8; s2++) { mev('mousemove', xa + (xb - xa) * s2 / 8, r.height / 2, 1); await W(16); } mev('mouseup', xb, r.height / 2, 0); await W(200);
    var band = document.querySelector('#strp-chart .pl-arb'), pop = document.querySelector('#strp-chart .pl-arp');
    ok('a drag shades the stretch and the card opens', !!band && band.style.display !== 'none' && !!pop && pop.querySelectorAll('[data-arq]').length === 4);
    var qb = pop.querySelector('[data-arq="tech"]'), qr = qb.getBoundingClientRect(); ['pointerdown', 'mousedown'].forEach(function (t) { qb.dispatchEvent(new MouseEvent(t, { clientX: qr.left + 4, clientY: qr.top + 4, bubbles: true, cancelable: true, button: 0, buttons: 1 })); });
    ok('a real press on a question keeps the card', document.querySelector('#strp-chart .pl-arp') === pop);
    qb.click(); for (var w2 = 0; w2 < 40 && !pop.querySelector('.pl-arr'); w2++) await W(100);
    var lastT = S.bars[Math.min(S.cursor, S.bars.length - 1)].time, lastSent = sent && sent.candles.length ? sent.candles[sent.candles.length - 1][0] : null;
    ok('asked: EURUSD, pips, and only candles already played (none past the replay)', sent && sent.symbol === 'EURUSD' && sent.unit === 'pips' && sent.stats.candles <= 41 && sent.stats.candles > 5 && Array.isArray(sent.before) && sent.before.length > 3 && Array.isArray(sent.plan), sent && { n: sent.stats.candles, sym: sent.symbol, last: lastSent });
    ok('the answer shows in the card', !!pop.querySelector('.pl-arr b') && pop.querySelectorAll('.pl-arr li').length === 2);
    cur.click(); await W(100);
    ok('the cross puts it away', !document.querySelector('#strp-chart .pl-arb') && !document.querySelector('#strp-chart .pl-arp') && !air.classList.contains('on'));
    try { document.getElementById('strp-close').click(); } catch (x) {}
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
