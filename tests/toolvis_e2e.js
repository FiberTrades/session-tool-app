(async function () {
  // Each tool remembers its timeframes (Nestor, 9 Dec 2026: "can the tools/objects remember the time frame selected for them?
  // i am tired of having to change this every day"): OK in a drawing's Visibility window makes that the tool's default for new ones;
  // "All timeframes" clears it; other tools and the trades' boxes are untouched.
  // Run: python tests/browser_test.py tests/toolvis_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    window.__stPlatOff = false;
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB); i++) await W(100);
    await W(1000);
    var P = window.__stPractice;
    try { Object.keys(localStorage).filter(function (k) { return /^st_practice/.test(k); }).forEach(function (k) { localStorage.removeItem(k); }); } catch (e) {}
    var C = P._cfg(); C.layout = 1; C.tfs = [15]; C.dvis = {}; C.max = true; C.resume = null;
    window.__stLcForce = true; P._cfgSave && P._cfgSave();
    document.querySelectorAll('.stc-gate, #onboarding-modal-bg, .onboarding-modal-bg, #lp-front, [class^="st-tour"]').forEach(function (e) { e.style.setProperty('display', 'none', 'important'); });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 150 && !(P._s() && P._panes().length && P._panes()[0].n > 60); k++) await W(100); await W(800);
    var DW = P._dr(); DW.list = []; DW.sel = null; P._render();
    var B = P._panes()[0].bars, n = B.length;
    var mk = function (type) { return P._styleNew({ type: type, a: { t: B[n - 20].time, price: B[n - 20].close }, b: { t: B[n - 10].time, price: B[n - 10].close } }); };
    var d1 = mk('trend'); DW.list.push(d1); P._render();
    ok('before: a new trend line shows on every timeframe', !d1.vis, d1.vis);
    P._visDlg(0); await W(150);
    var dlg = document.querySelector('.stpr-dlgbg'), hb = dlg && dlg.querySelector('[data-k="vis.h.on"]');
    ok('the Visibility window opens with an Hours switch', !!hb);
    hb.checked = false; hb.dispatchEvent(new Event('input', { bubbles: true })); hb.dispatchEvent(new Event('change', { bubbles: true })); await W(80);
    dlg.querySelector('[data-dok]').click(); await W(150);
    ok('OK: the trend line hides on hours', d1.vis && d1.vis.h && d1.vis.h.on === false, d1.vis);
    ok('...and that is now the trend line\'s default', C.dvis && C.dvis.trend && C.dvis.trend.h && C.dvis.trend.h.on === false, C.dvis);
    var d2 = mk('trend');
    ok('a new trend line comes out with the same timeframes', JSON.stringify(d2.vis) === JSON.stringify(d1.vis), d2.vis);
    d2.vis.m.on = false;
    ok('...as its own copy (changing it leaves the default alone)', C.dvis.trend.m.on !== false);
    var d3 = mk('rect');
    ok('other tools keep All timeframes', !d3.vis, d3.vis);
    var saved = JSON.parse(localStorage.getItem(Object.keys(localStorage).filter(function (k) { return /^st_practice.*cfg|^st_practice_cfg/.test(k); })[0] || 'null') || 'null');
    ok('it is saved with the chart settings', !!(saved && saved.dvis && saved.dvis.trend), saved && Object.keys(saved).length);
    P._visDlg(0); await W(150); dlg = document.querySelector('.stpr-dlgbg');
    var rs = dlg.querySelector('[data-dreset]'); rs.click(); await W(80); dlg.querySelector('[data-dok]').click(); await W(150);
    ok('setting a trend line back to All timeframes clears the default', !d1.vis && !(C.dvis || {}).trend, C.dvis);
    ok('...so new trend lines show everywhere again', !mk('trend').vis);
    // a trade's box (Nestor, 17 Dec 2026: "the position tool that comes automatic when i put a trade on also doesnt remember these settings")
    C.ddef = {}; C.dvis = {}; delete C.tbSeeded;
    var tb = { type: 'long', a: { t: B[n - 20].time, price: B[n - 20].close }, b: { t: B[n - 5].time, price: B[n - 20].close }, sl: B[n - 20].close - 0.001, tp: B[n - 20].close + 0.002, trade: 'tb:1' };
    tb.vis = JSON.parse(JSON.stringify(d1.vis || {})); tb.vis = { m: { a: 1, b: 1, on: true }, h: { a: 1, b: 24, on: false }, d: { a: 1, b: 366, on: false }, w: { a: 1, b: 52, on: false }, mo: { a: 1, b: 12, on: false } }; tb.psc = '#123456';
    ok('the first time: the newest box set by hand gives the timeframes and look', P._tbSeed([tb]) && C.dvis.pos && C.dvis.pos.h.on === false && C.ddef.pos && C.ddef.pos.psc === '#123456', [C.dvis.pos, C.ddef.pos]);
    var nb = P._tbLook({ type: 'short', a: tb.a, b: tb.b, trade: 'tb:2' });
    ok('a new trade\'s box comes out with them', nb.vis && nb.vis.m.b === 1 && nb.vis.h.on === false && nb.psc === '#123456', nb);
    ok('...only once (later boxes do not change it)', !P._tbSeed([Object.assign({}, tb, { vis: null })]) && C.dvis.pos.h.on === false);
    DW.list = [tb]; P._render(); P._visDlg(0); await W(150); dlg = document.querySelector('.stpr-dlgbg');
    var dh = dlg.querySelector('[data-k="vis.d.on"]'); dh.checked = true; dh.dispatchEvent(new Event('input', { bubbles: true })); dh.dispatchEvent(new Event('change', { bubbles: true })); await W(80);
    dlg.querySelector('[data-dok]').click(); await W(150);
    ok('a box\'s Visibility OK\'d is the position tool\'s', C.dvis.pos && C.dvis.pos.d.on === true && !C.dvis.long && !C.dvis.tb, C.dvis);
    var hl = mk('long'), hs = mk('short');
    ok('one tool (Nestor, 17 Dec 2026): a Long and a Short drawn by hand come out the same as the trades\' boxes', hl.vis && hl.vis.d.on === true && hs.vis && hs.vis.d.on === true && hl.psc === '#123456' && hs.psc === '#123456', [hl, hs]);
    ok('...and an old Long setting is read as theirs until moved', (function(){ var sv = C.ddef; C.ddef = { long: { psc: '#abcdef' } }; var x = mk('short').psc; C.ddef = sv; return x === '#abcdef'; })());
    // Undo after a trade's box appeared (it is made outside the undo history) left it out, and it then counted as deleted by hand
    DW.list = []; DW.hist = ['[]']; DW.hpos = 0; var u1 = mk('trend'); DW.list.push(u1); P._commit();
    var box = { type: 'long', a: tb.a, b: tb.b, sl: tb.sl, tp: tb.tp, trade: 'tb:99' }; DW.list.push(box);
    P._undoRedo(-1);
    ok('Undo takes back the trend line but keeps the trade\'s box made since', DW.list.length === 1 && DW.list[0].trade === 'tb:99', DW.list.map(function (q) { return q.type + (q.trade || ''); }));
    P._undoRedo(1);
    ok('...and Redo brings the line back beside it', DW.list.length === 2 && DW.list.some(function (q) { return q.trade === 'tb:99'; }), DW.list.map(function (q) { return q.type + (q.trade || ''); }));
    DW.list = []; P._render(); C.dvis = {}; P._cfgSave && P._cfgSave();
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
