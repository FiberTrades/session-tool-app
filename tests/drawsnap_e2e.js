(async function () {
  // A drawing's point sits on the candle that holds its moment on every timeframe (Nestor, 18 Dec 2026: "on the 15m candles this line is touching
  // the bottom of the candle but on a higher TF the line doesnt touch the candle"). Run: python tests/browser_test.py tests/drawsnap_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    window.__stPlatOff = false;
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB); i++) await W(100);
    await W(1000); var P = window.__stPractice;
    try { Object.keys(localStorage).filter(function (k) { return /^st_practice/.test(k); }).forEach(function (k) { localStorage.removeItem(k); }); } catch (e) {}
    var C = P._cfg(); C.layout = 1; C.tfs = [60]; C.ddef = {}; C.dvis = {}; C.max = true; C.resume = null; window.__stLcForce = true; P._cfgSave && P._cfgSave();
    document.querySelectorAll('.stc-gate, #onboarding-modal-bg, .onboarding-modal-bg, #lp-front, [class^="st-tour"]').forEach(function (e) { e.style.setProperty('display', 'none', 'important'); });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 150 && !(P._s() && P._panes().length && P._panes()[0].n > 60); k++) await W(100); await W(800);
    var DW = P._dr(), p = P._panes()[0], B = p.bars, n = B.length; DW.list = []; DW.sel = null;
    ok('the chart is on 1h', p.tf === 60 && B[n - 20].time - B[n - 21].time === 3600, p.tf);
    var bx = function (j) { return p.chart.timeScale().logicalToCoordinate(j); }, near = function (a, b) { return a != null && b != null && Math.abs(a - b) < 0.6; };
    var j = n - 20, t = B[j].time, lo = B[j].low, X = function (d, q) { return P._kxd(0, d).P(q || d.a).x; };
    var h = { type: 'hray', a: { t: t + 900, price: lo } };
    ok('a horizontal ray from the 00:15 candle starts on the 1h candle that holds it', near(X(h), bx(j)), [X(h), bx(j), bx(j + 1)]);
    h.a.t = t + 2700; ok('...and from the 00:45 one, the same candle, not the next', near(X(h), bx(j)), [X(h), bx(j)]);
    ok('its stored time is untouched', h.a.t === t + 2700);
    DW.list = [h]; P._render(); await W(100); var y = p.series.priceToCoordinate(lo), ht = P._hit(0, bx(j), y);
    ok('a press on that candle\'s low takes it by its start', ht && ht.part === 'a', ht);
    h.a.t = t; ok('a point already on a candle stays put', near(X(h), bx(j)));
    var tr = { type: 'trend', a: { t: t + 900, price: lo }, b: { t: B[j + 8].time + 1800, price: lo + 0.001 } }, b1 = P._bbox(0, tr);
    ok('a trend line: both ends on their candles', near(b1.x0, bx(j)) && near(b1.x1, bx(j + 8)), [b1.x0, b1.x1, bx(j), bx(j + 8)]);
    var rc = { type: 'rect', a: { t: t + 900, price: lo }, b: { t: t + 2700, price: lo + 0.001 } }, b2 = P._bbox(0, rc);
    ok('a box inside one candle keeps its width', b2.x1 - b2.x0 > 1, b2);
    var pen = { type: 'brush', pts: [{ t: t + 900, price: lo }] }; ok('a freehand stroke stays where it was drawn', X(pen, pen.pts[0]) > bx(j) + 0.6);
    var tb = { type: 'long', trade: 'tb:1', a: { t: t + 1800, price: lo }, b: { t: B[j + 5].time, price: lo }, sl: lo - 0.001, tp: lo + 0.002 }, b3 = P._bbox(0, tb);
    ok('a trade\'s own box keeps its exact fill time', b3.x0 > bx(j) + 0.6, [b3.x0, bx(j)]);
    var lg = JSON.parse(JSON.stringify(tb)); delete lg.trade; ok('a Long drawn by hand starts on its candle', near(P._bbox(0, lg).x0, bx(j)));
  } catch (e) { ok('no error', false, String(e && e.stack || e)); }
  return out;
})()
