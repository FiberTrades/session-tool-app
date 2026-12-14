// End-to-end test: GIFs in Live Charts' own window still hold after ten seconds once the app has reloaded (Nestor, 14 Dec 2026: "why isnt the
// gif in charts chat stopping after a few times?"). That window outlives the app's reload with the old page's marks on it, its listeners dead.
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); }, results = [];
  function check(name, cond, got) { results.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); }
  try {
    for (var i = 0; i < 200 && !(window.__stGifWire && window.STCommunity && window.__stFreezeWatch); i++) await W(100);
    var mk = function () { var f = document.createElement('iframe'); f.style.cssText = 'position:fixed;left:0;top:0;width:300px;height:300px;z-index:99999;visibility:visible'; document.body.appendChild(f); return f; };
    var add = function (d, u) { var b = d.createElement('div'); b.innerHTML = window._gifWrap(u, '<img src="' + u + '">'); d.body.appendChild(b); return b.querySelector('.stgif'); };
    var u = location.origin + '/tests/fixtures/anim.gif';
    var f = mk(), v = f.contentWindow, d = f.contentDocument, dead = 0;
    // what the app's last load left on the window: its marks, and an observer nobody answers
    d.__stGifWired = 1; v.__stFzOn = 1; v.__stGifObs = { observe: function () { dead++; }, unobserve: function () {} };
    window.__stGifWire(d);
    check('a window marked by the app’s last load is set up again', typeof d.__stGifWired === 'object', typeof d.__stGifWired);
    var n = 0, ael = d.addEventListener; d.addEventListener = function () { n++; return ael.apply(d, arguments); };
    window.__stGifWire(d); check('...and only once in the same load', n === 0, n);
    var po = 0, PO = v.PerformanceObserver; v.PerformanceObserver = function (cb) { po++; return new PO(cb); };
    window.__stFreezeWatch(v, 'chart1'); window.__stFreezeWatch(v, 'chart1');
    check('the freeze recorder watches it again too, once', po === 1, po);
    var g = add(d, u + '?r=' + Math.random()), t0 = Date.now(); await W(1500);
    check('a new GIF there plays at first', !g.classList.contains('stgif-ready'), g.className);
    for (i = 0; i < 60 && !g.classList.contains('stgif-ready'); i++) await W(250);
    check('...and holds still after its ten seconds', g.classList.contains('stgif-ready') && Date.now() - t0 > 7000 && g.querySelector('canvas').width > 0, [g.className, dead, Date.now() - t0]);
    // ten seconds that were running in a window now closed: counted again where the GIF is
    var f2 = mk(); window.__stGifWire(f2.contentDocument); var g2 = add(f2.contentDocument, u + '?r=' + Math.random()); await W(1500);
    check('(its ten seconds are running there)', !!g2.__stgifT, g2.__stgifT);
    var row = g2.parentNode; d.body.appendChild(row); f2.remove(); window.__stGifSweep(d.body); await W(300); if (!g2.__stgifT) window.__stGifSweep(d.body);
    for (i = 0; i < 60 && !g2.classList.contains('stgif-ready'); i++) await W(250);
    check('a GIF whose window closed early holds still in the next one', g2.classList.contains('stgif-ready'), g2.className);
    f.remove();
  } catch (e) { results.push({ name: 'the test ran', ok: false, got: String(e && e.stack || e) }); }
  return JSON.stringify(results);
})()
