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
    DW.list = []; P._render(); C.dvis = {}; P._cfgSave && P._cfgSave();
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
