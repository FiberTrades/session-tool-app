(async function () {
  // The admin's freeze recorder (11 Dec 2026, "Pages Unresponsive"): a frame over a second is caught with the script that ran it.
  // Run: python tests/browser_test.py tests/freezerec_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 100 && !window.__stFreezeWatch; i++) await W(100);
    ok('the recorder is on in the app', typeof window.__stFreezeWatch === 'function' && typeof window.__stFreezeQ === 'function');
    await W(500); var n0 = window.__stFreezeQ().length;
    setTimeout(function stFzProbe() { var t = Date.now(); while (Date.now() - t < 1300) {} }, 0);
    for (var k = 0; k < 40 && window.__stFreezeQ().length === n0; k++) await W(100);
    var q = window.__stFreezeQ(), e = q[q.length - 1];
    ok('a 1.3 s freeze is recorded, with how long', q.length > n0 && e && e.dur >= 1200, e && { dur: e.dur, win: e.win });
    ok('...and the script that ran it', !!(e && e.info && e.info.scripts.some(function (s) { return s.ms >= 1200; })), e && e.info && e.info.scripts);
    ok('signed out, nothing is sent (it waits)', window.__stFreezeQ().length >= 1);
  } catch (x) { ok('ran without an error', false, String(x && x.stack || x)); }
  return out;
})()
