(async function () {
  // The Eraser (Nestor, 1 Dec 2026: "id like a tool eraser for the charts"): under the cross in the left rail; a click on a drawing deletes it,
  // a drag deletes every drawing it passes over, a locked one stays, Undo brings them back, the cross puts it away. Candles: the stand-ins.
  // Run: python tests/browser_test.py tests/eraser_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    window.__stPlatOff = false;
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB); i++) await W(100);
    await W(1000);
    var P = window.__stPractice;
    try { Object.keys(localStorage).filter(function (k) { return /^st_practice/.test(k); }).forEach(function (k) { localStorage.removeItem(k); }); } catch (e) {}
    var C = P._cfg(); C.layout = 1; C.tfs = [15]; C.look = {}; C.mini = false; C.max = true; C.resume = null; C.mm = Object.assign({}, C.mm, { col: true });
    window.__stLcForce = true; P._cfgSave && P._cfgSave();
    document.querySelectorAll('.stc-gate, #onboarding-modal-bg, .onboarding-modal-bg, #lp-front, [class^="st-tour"]').forEach(function (e) { e.style.setProperty('display', 'none', 'important'); });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 150 && !(P._s() && P._panes().length && P._panes()[0].n > 60 && document.querySelector('[data-plera]')); k++) await W(100); await W(800);
    var pane = function () { return P._panes()[0]; }, DW = P._dr(); DW.list = []; DW.sel = null; P._render();
    var ch = pane().el.querySelector('.stpr-pc'), r = ch.getBoundingClientRect();
    var mev = function (t, xx, yy, b) { var el = document.elementFromPoint(r.left + xx, r.top + yy) || ch; el.dispatchEvent(new MouseEvent(t, { clientX: r.left + xx, clientY: r.top + yy, bubbles: true, cancelable: true, button: 0, buttons: b == null ? (t === 'mouseup' ? 0 : 1) : b })); };
    var at = function (q) { return { x: P._xOfT(0, q.t), y: P._yOf(0, q.price) }; };
    pane().chart.timeScale().scrollToRealTime(); await W(200); var B = pane().bars, nB = B.length, mk = function (o, w) { var bA = B[nB - o], bB = B[nB - o + w], m = (bA.close + bB.close) / 2, sp = Math.abs(bA.high - bA.low) * 2 || 0.002; return { type: 'rect', a: { t: bA.time, price: m + sp }, b: { t: bB.time, price: m - sp }, tfs: null }; };
    var r1 = mk(40, 6), r2 = mk(30, 6), r3 = mk(20, 6); DW.list.push(r1, r2, r3); P._render(); await W(150);
    var mid = function (d) { var A = at(d.a), Bq = at(d.b); return { x: (A.x + Bq.x) / 2, y: (A.y + Bq.y) / 2 }; };
    var eb = document.querySelector('[data-plera]');
    ok('the Eraser button is in the left rail, under the cross', !!eb && eb.previousElementSibling && eb.previousElementSibling.hasAttribute('data-plcur'), eb && eb.outerHTML.slice(0, 80));
    eb.click(); await W(100);
    ok('pressed: the Eraser is on, the cross is not', eb.classList.contains('on') && !document.querySelector('[data-plcur]').classList.contains('on'));
    var m1 = mid(r1); mev('mousemove', m1.x, m1.y, 0); await W(50);
    ok('over a drawing: the eraser cursor', /svg/.test(ch.style.cursor), ch.style.cursor.slice(0, 30));
    mev('mousedown', m1.x, m1.y); mev('mouseup', m1.x, m1.y); await W(100);
    ok('a click on a drawing deletes it', DW.list.length === 2 && DW.list.indexOf(r1) < 0, DW.list.length);
    var m2 = mid(r2), m3 = mid(r3);
    mev('mousedown', m2.x, m2.y); for (var s = 1; s <= 10; s++) { mev('mousemove', m2.x + (m3.x - m2.x) * s / 10, m2.y + (m3.y - m2.y) * s / 10); await W(16); } mev('mouseup', m3.x, m3.y); await W(100);
    ok('a drag across the other two deletes both', DW.list.length === 0, DW.list.length);
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'z', ctrlKey: true, bubbles: true })); await W(150);
    ok('Undo (Ctrl+Z) brings the last one back', DW.list.length === 1, DW.list.length);
    var lk = mk(15, 5); lk.lock = true; DW.list.push(lk); P._render(); await W(100); var ml = mid(lk);
    mev('mousedown', ml.x, ml.y); mev('mouseup', ml.x, ml.y); await W(100);
    ok('a locked drawing stays', DW.list.indexOf(lk) >= 0, DW.list.length);
    var rc = function () { var x = r.width / 2, y = r.height / 2, el = document.elementFromPoint(r.left + x, r.top + y) || ch, o = { clientX: r.left + x, clientY: r.top + y, bubbles: true, cancelable: true, button: 2, buttons: 2 }; el.dispatchEvent(new MouseEvent('mousedown', o)); el.dispatchEvent(new MouseEvent('mouseup', o)); var cm = new MouseEvent('contextmenu', o); el.dispatchEvent(cm); return cm.defaultPrevented; };
    var rcp = rc(); await W(100);
    ok('a right-click puts the Eraser away (back to the cross), with no menu', !eb.classList.contains('on') && document.querySelector('[data-plcur]').classList.contains('on') && !document.querySelector('.stpr-ctx:not([hidden])'), rcp);
    var ab2 = document.querySelector('[data-plair]'); ab2.click(); await W(100); rc(); await W(100);
    ok('...and the AI range too', !ab2.classList.contains('on') && document.querySelector('[data-plcur]').classList.contains('on'));
    // a drawing tool too (9 Dec 2026: "drawing tools are not unselecting themselves when i click on the chart with the right mouse button")
    P._pick('trend'); await W(100); var tOn = DW.tool === 'trend', rct = rc(); await W(100);
    ok('a right-click puts a drawing tool down (back to the cross), with no menu', tOn && DW.tool === 'none' && rct && !document.querySelector('.stpr-ctx:not([hidden])'), [tOn, DW.tool, rct]);
    rc(); await W(150); var cxm = document.querySelector('.stpr-ctx'), cxOn = !!cxm && !cxm.hidden && getComputedStyle(cxm).display !== 'none';
    ok('...and with no tool, a right-click opens the chart\'s menu again', cxOn, cxm && cxm.outerHTML.slice(0, 80));
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); await W(80);
    eb.click(); await W(100);
    document.querySelector('[data-plcur]').click(); await W(100);
    ok('the cross puts the Eraser away', !eb.classList.contains('on') && document.querySelector('[data-plcur]').classList.contains('on'));
    var n0 = DW.list.length, d0 = DW.list[0], md = mid(d0); mev('mousedown', md.x, md.y); mev('mouseup', md.x, md.y); await W(100);
    ok('...and a click on a drawing selects it again, not deletes', DW.list.length === n0, DW.list.length);
    // ---- on the Favourites bar (1 Dec 2026: "can i be able to add eraser and ai range to favourites bar?") ----
    if (eb.classList.contains('on')) document.querySelector('[data-plcur]').click(); await W(80);
    P._cfg().fav = []; eb.querySelector('[data-fav="eraser"]').click(); await W(80); document.querySelector('[data-plair] [data-fav="airange"]').click(); await W(300);
    ok('the stars on the Eraser and AI range add them to favourites', (P._cfg().fav || []).join(',') === 'eraser,airange' && eb.querySelector('.stpr-fav').classList.contains('on'), P._cfg().fav);
    ok('...and pressing a star does not switch the tool on', !eb.classList.contains('on'));
    var bar = null; for (var bw = 0; bw < 20 && !bar; bw++) { bar = Array.prototype.filter.call(document.querySelectorAll('[data-fvt="eraser"]'), function (b) { return b.offsetWidth > 0; })[0]; if (!bar) await W(100); }
    ok('both show on the Favourites bar', !!bar && Array.prototype.some.call(document.querySelectorAll('[data-fvt="airange"]'), function (b) { return b.offsetWidth > 0; }));
    bar.click(); await W(120);
    ok('the bar Eraser switches the Eraser on, lit on the bar and in the rail', eb.classList.contains('on') && (document.querySelector('[data-fvt="eraser"].on') || {}).offsetWidth > 0, [eb.className]);
    Array.prototype.filter.call(document.querySelectorAll('[data-fvt="airange"]'), function (b) { return b.offsetWidth > 0; })[0].click(); await W(120);
    ok('the bar AI range swaps to AI range', !eb.classList.contains('on') && document.querySelector('[data-plair]').classList.contains('on'));
    document.querySelector('[data-plcur]').click(); P._cfg().fav = []; await W(80);
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
