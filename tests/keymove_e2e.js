// End-to-end test (Nestor, 22 Dec 2026: "can i move objects when selected with the keyboard arrows?"): the arrow keys move the selected drawings
// on the charts and in Trade Replay. Run: python tests/browser_test.py tests/keymove_e2e.js
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  var key = function (k, o, tg) { var ev = new KeyboardEvent('keydown', Object.assign({ key: k, code: k, bubbles: true, cancelable: true }, o || {})); (tg || document.body).dispatchEvent(ev); return ev; };
  var J = function (x) { return JSON.stringify(x); };
  try {
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB && window.__stDrawBar && window.__stReplay); i++) await W(100);
    await W(800);
    var P = window.__stPractice;
    try { Object.keys(localStorage).filter(function (k) { return /^st_practice|^st_magnet/.test(k); }).forEach(function (k) { localStorage.removeItem(k); }); } catch (e) {}
    var C = P._cfg(); C.layout = 2; C.tfs = [5, 15, 60, 240]; C.mini = false; C.dwHide = false; C.dwLock = false; C.news = false;
    await P.open({ symbol: 'EURUSD', day: '2026-10-01' }); for (var k = 0; k < 100 && !(P._s() && P._panes().length > 1 && P._panes()[0].n && P._panes()[1].n); k++) await W(100);
    var fr = document.getElementById('lp-front'); if (fr) fr.style.display = 'none';
    P._jump('london'); await W(500);
    var DW = P._dr(), p = P._panes()[0], B = p.bars, n = B.length, t = function (b) { return B[n - b].time; }, pr = B[n - 20].close, S = P._s();
    DW.at = p; DW.list = [P._styleNew({ type: 'rect', a: { t: t(30), price: pr + 0.0010 }, b: { t: t(20), price: pr } }), P._styleNew({ type: 'hline', price: pr }), P._styleNew({ type: 'long', a: { t: t(25), price: pr }, b: { t: t(10), price: pr }, sl: pr - 0.001, tp: pr + 0.002 })];
    DW.hist = [J(DW.list)]; DW.hpos = 0; DW.sel = 0; DW.multi = null;
    var o = JSON.parse(J(DW.list)), now0 = S.now, tol = 1e-9;
    var ev = key('ArrowRight');
    ok('right: one candle on, prices as they were', DW.list[0].a.t === t(29) && DW.list[0].b.t === t(19) && DW.list[0].a.price === o[0].a.price, DW.list[0]);
    ok('...the replay does not step, the page does not scroll', S.now === now0 && ev.defaultPrevented);
    key('ArrowLeft', { shiftKey: true });
    ok('Shift + left: ten candles back', DW.list[0].a.t === t(39) && DW.list[0].b.t === t(29));
    key('ArrowUp'); var up = DW.list[0].a.price - o[0].a.price, tick = Math.pow(10, -S.digits), one = Math.abs(p.series.coordinateToPrice(100) - p.series.coordinateToPrice(101));
    ok('up: the smallest step that shows, on both points', up >= tick - tol && up <= Math.max(tick, one + tick) && Math.abs(DW.list[0].b.price - o[0].b.price - up) < tol, [up, one, tick]);
    ok('presses in a row: one step to undo', DW.hist.length === 2 && DW.hpos === 1, [DW.hist.length, DW.hpos]);
    P._undoRedo(-1); ok('Ctrl+Z puts it back where it was', J(DW.list[0].a) === J(o[0].a) && J(DW.list[0].b) === J(o[0].b), DW.list[0]);
    DW.sel = 1; DW.multi = null; key('ArrowDown'); ok('a horizontal line goes down', DW.list[1].price < pr);
    var h = DW.hist.length; key('ArrowRight'); await W(100); ok('...right leaves it, with nothing to undo, and steps the replay', DW.hist.length === h && S.now > now0, [now0, S.now]); now0 = S.now;
    DW.sel = 2; key('ArrowUp'); var L = DW.list[2], e1 = L.a.price - pr;
    ok('a Long: entry, stop and target together', e1 > 0 && Math.abs(L.sl - (pr - 0.001) - e1) < tol && Math.abs(L.tp - (pr + 0.002) - e1) < tol, L);
    DW.sel = null; DW.multi = [0, 1]; var b4 = JSON.parse(J(DW.list)); key('ArrowUp'); ok('several selected move together', DW.list[0].a.price > b4[0].a.price && DW.list[1].price > b4[1].price && J(DW.list[2]) === J(b4[2]));
    DW.multi = null; DW.sel = 0; DW.list[0].lock = true; b4 = J(DW.list); key('ArrowUp'); ok('a locked one stays', J(DW.list) === b4); delete DW.list[0].lock;
    var inp = document.createElement('input'); document.body.appendChild(inp); b4 = J(DW.list); key('ArrowRight', {}, inp); ok('typing in a box: nothing moves', J(DW.list) === b4); inp.remove();
    DW.sel = null; b4 = J(DW.list); key('ArrowRight'); await W(100); ok('nothing selected: right steps the replay, as before', J(DW.list) === b4 && S.now > now0, [now0, S.now]);
    ok('the shortcuts list says it', P._keyRows().some(function (r) { return /Move the selected drawing/.test(r[1]); }));
    try { (P._close || P.close)(); } catch (e) {} await W(300);
    // ---- Trade Replay ----
    var R = window.__stReplay;
    R.open({ mt5Ticket: 999999934, symbol: 'EURUSD', side: 'short', entryPrice: 1.13215, closePrice: 1.13095, openTime: '2026-10-01T09:00:00Z', closeTime: '2026-10-01T10:00:00Z', slPips: 10 });
    for (k = 0; k < 120 && !(R._s() && R._s().chart && R._s().bars && R._s().bars.length); k++) await W(100); await W(800);
    var Q = R._s(), bi = Math.max(12, Q.cursor - 25), bp = Q.bars[bi].close, d1 = { type: 'rect', a: { idx: bi, price: bp + 0.0008 }, b: { idx: bi + 6, price: bp } };
    Q.drawings = [d1]; Q.history = [JSON.parse(J([d1]))]; Q.hpos = 0; Q.sel = 0; Q.selMulti = null; var c0 = Q.cursor;
    key('ArrowRight'); ok('Trade Replay, right: one candle on', Q.drawings[0].a.idx === bi + 1 && Q.drawings[0].b.idx === bi + 7 && Q.cursor === c0, Q.drawings[0]);
    key('ArrowLeft', { shiftKey: true }); key('ArrowDown'); ok('...Shift ten, down lower', Q.drawings[0].a.idx === bi - 9 && Q.drawings[0].b.price < bp, Q.drawings[0]);
    ok('...one step to undo', Q.history.length === 2, Q.history.length);
    document.getElementById('strp-undo').click(); ok('...and it goes back', Q.drawings[0].a.idx === bi && Q.drawings[0].b.price === bp, Q.drawings[0]);
  } catch (e) { out.push({ name: 'ran to the end', ok: false, got: String(e && e.stack || e) }); }
  return out;
})()
