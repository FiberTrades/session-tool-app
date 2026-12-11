(async function () {
  // The page locks as classes, not html/body:has() (Nestor, 11 Dec 2026: "i feel like the app is running a little slow a bit with a lag"):
  // five :has() rules on the page itself made every change anywhere restyle all ~15,000 elements, 8-10 ms each, on every live price.
  // Run: python tests/browser_test.py tests/pagelocks_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  var de = document.documentElement, ov = function () { return getComputedStyle(document.body).overflow + '/' + getComputedStyle(de).overflow; };
  try {
    for (var i = 0; i < 200 && !window.__stPractice; i++) await W(100); await W(1500);
    document.querySelectorAll('.stc-gate').forEach(function (g) { g.classList.remove('open'); }); var shown = Array.prototype.slice.call(document.querySelectorAll('.modal-bg.show, .dcx-modal.open')); shown.forEach(function (m) { m.classList.remove('show', 'open'); }); await W(50);
    var bad = []; Array.prototype.forEach.call(document.styleSheets, function (ss) { try { (function walk(L) { Array.prototype.forEach.call(L, function (r) { if (r.cssRules && !r.selectorText) walk(r.cssRules); else if (r.selectorText && /(^|,\s*)(html|body)[^\s,>]*:has\(|^body:not\(:has/.test(r.selectorText) && !/\s\S+$/.test(r.selectorText.replace(/:has\([^)]*\)/g, ''))) bad.push(r.selectorText); }); })(ss.cssRules); } catch (e) {} });
    ok('no :has() rule styles <html> or <body> itself', bad.length === 0, bad);
    ok('nothing open: the page scrolls', !de.classList.contains('st-lk-modal') && !/hidden/.test(ov()), [de.className, ov()]);
    var mb = document.createElement('div'); mb.className = 'modal-bg'; document.body.appendChild(mb); await W(30);
    ok('a closed modal added: still scrolls', !de.classList.contains('st-lk-modal'), de.className);
    mb.classList.add('show'); await W(30);
    ok('a modal shown: the page behind it locks', de.classList.contains('st-lk-modal') && /hidden/.test(ov()), [de.className, ov()]);
    mb.remove(); await W(30);
    ok('...and removed: it scrolls again', !de.classList.contains('st-lk-modal') && !/hidden/.test(ov()), [de.className, ov()]);
    var g = document.createElement('div'); g.className = 'stc-gate open'; document.body.appendChild(g); await W(30);
    ok('the gate added open: locked', de.classList.contains('st-lk-gate') && /hidden/.test(ov()), de.className);
    g.classList.remove('open'); await W(30); ok('...closed: unlocked', !de.classList.contains('st-lk-gate'), de.className); g.remove();
    var dm = document.createElement('div'); dm.innerHTML = '<div><div class="dcx-modal open"></div></div>'; document.body.appendChild(dm); await W(30);
    ok('a Community pop-up inside something added: locked', de.classList.contains('st-lk-dcx'), de.className);
    dm.remove(); await W(30); ok('...gone: unlocked', !de.classList.contains('st-lk-dcx'), de.className);
    var tk = document.getElementById('ticker-bar');
    if (tk) { var h0 = tk.hidden; tk.hidden = false; await W(30); var on1 = de.classList.contains('st-tk-on'); tk.hidden = true; await W(30); var on2 = de.classList.contains('st-tk-on'); tk.hidden = h0; await W(30);
      ok('the ticker bar\'s glow follows the bar', on1 && !on2, [on1, on2]); }
    var lc = document.getElementById('page-livecharts'), a0 = lc.classList.contains('active');
    lc.classList.add('active'); document.body.classList.add('st-phfull'); await W(30); var pf = de.classList.contains('st-lk-phfull');
    document.body.classList.remove('st-phfull'); await W(30); var pf2 = de.classList.contains('st-lk-phfull'); if (!a0) lc.classList.remove('active'); await W(30);
    ok('Charts in phone full screen: locked, and out of it: not', pf && !pf2, [pf, pf2]);
    var hid = document.createElement('span'); hid.style.display = 'none'; document.body.appendChild(hid); var ts = [];
    for (var j = 0; j < 9; j++) { hid.textContent = 'x' + j; var t = performance.now(); getComputedStyle(document.body).color; ts.push(performance.now() - t); } hid.remove(); ts.sort(function (a, b) { return a - b; });
    ok('a small change no longer restyles the whole page (under 2 ms)', ts[4] < 2, +ts[4].toFixed(2));
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
