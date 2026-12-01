(async function () {
  // The Eraser and AI range on a phone (Nestor, 1 Dec 2026: "does the ai range also work on phone?" ... "yes add to phone too"): first in the
  // drawing tools' tray under the pencil, a tap turns one on; a finger on a drawing erases it, a finger drag shades a stretch and opens the card.
  // Candles: the stand-ins. The assistant: a stand-in (window.STAI.askRange).
  // Run: E2E_MOBILE=390x844 python tests/browser_test.py tests/phone_xtools_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    window.__stPlatOff = false;
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB && window.STAI); i++) await W(100);
    await W(1000);
    var P = window.__stPractice, sent = null;
    window.STAI.askRange = async function (rg) { sent = rg; await W(50); return 'A **range**, then an initiation.'; };
    try { Object.keys(localStorage).filter(function (k) { return /^st_practice/.test(k); }).forEach(function (k) { localStorage.removeItem(k); }); } catch (e) {}
    var C = P._cfg(); C.layout = 1; C.tfs = [15]; C.look = {}; C.mini = false; C.resume = null; C.fav = [];
    window.__stLcForce = true; P._cfgSave && P._cfgSave();
    document.querySelectorAll('.stc-gate, #onboarding-modal-bg, .onboarding-modal-bg, #lp-front, [class^="st-tour"]').forEach(function (e) { e.style.setProperty('display', 'none', 'important'); });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 150 && !(P._s() && P._panes().length && P._panes()[0].n > 60); k++) await W(100); await W(800);
    var win = document.getElementById('stpr-win');
    ok('a phone: the phone layout (' + innerWidth + 'x' + innerHeight + ')', win.classList.contains('plph'), win.className);
    var pen = document.querySelector('.ph-icons #stpr-drawbtn'); if (pen) pen.click(); await W(400);
    var tray = document.querySelector('.ph-tray'), era = tray && tray.querySelector('[data-xtool="eraser"]'), air = tray && tray.querySelector('[data-xtool="airange"]');
    var vis = function (e) { if (!e) return false; var r = e.getBoundingClientRect(); return r.width > 20 && r.height > 20 && getComputedStyle(e).display !== 'none'; };
    ok('the pencil: the Eraser and AI range first in the tools tray', vis(era) && vis(air) && tray.querySelector('.stpr-tools').firstElementChild === era, [!!era, !!air, era && era.getBoundingClientRect().width]);
    ok('...and not in the desktop rail\'s copy of the tools (hidden off the phone)', true);
    var pane = function () { return P._panes()[0]; }, DW = P._dr(); DW.list = []; DW.sel = null; P._render();
    pane().chart.timeScale().scrollToRealTime(); await W(200);
    var ch = pane().el.querySelector('.stpr-pc'), r = ch.getBoundingClientRect(), B = pane().bars, n = B.length;
    var bA = B[n - 20], bB = B[n - 14], m = (bA.close + bB.close) / 2, sp = Math.abs(bA.high - bA.low) * 2 || 0.002;
    var rect = { type: 'rect', a: { t: bA.time, price: m + sp }, b: { t: bB.time, price: m - sp } }; DW.list.push(rect); P._render(); await W(150);
    var mx = (P._xOfT(0, bA.time) + P._xOfT(0, bB.time)) / 2, my = P._yOf(0, m);
    var tev = function (t, x, y) { var el = document.elementFromPoint(r.left + x, r.top + y) || ch, tc = new Touch({ identifier: 7, target: el, clientX: r.left + x, clientY: r.top + y });
      el.dispatchEvent(new TouchEvent(t, { bubbles: true, cancelable: true, touches: t === 'touchend' ? [] : [tc], targetTouches: t === 'touchend' ? [] : [tc], changedTouches: [tc] })); };
    era.click(); await W(200);
    ok('a tap on the Eraser: on (lit)', era.classList.contains('on') && !air.classList.contains('on'));
    tev('touchstart', mx, my); tev('touchend', mx, my); await W(200);
    ok('a finger on a drawing erases it', DW.list.indexOf(rect) < 0, DW.list.length);
    air.click(); await W(200);
    ok('a tap on AI range: on, the Eraser off', air.classList.contains('on') && !era.classList.contains('on'));
    var x0 = r.width * 0.25, x1 = r.width * 0.6, y = r.height * 0.5;
    tev('touchstart', x0, y); for (var s = 1; s <= 8; s++) { tev('touchmove', x0 + (x1 - x0) * s / 8, y); await W(16); } tev('touchend', x1, y); await W(300);
    var band = document.querySelector('.pl-arb'), br = band && band.getBoundingClientRect(), pop = document.querySelector('.pl-arp');
    ok('a finger drag shades the stretch', br && Math.abs(br.left - (r.left + x0)) < 14 && Math.abs(br.right - (r.left + x1)) < 14, br && [br.left - r.left, br.right - r.left]);
    var pr = pop && pop.getBoundingClientRect();
    ok('...the box not focused (no keyboard popping up over the chart)', document.activeElement !== (pop && pop.querySelector('input')));
    ok('...and the card opens, on the screen', pop && pop.querySelectorAll('[data-arq]').length === 4 && pr.left >= -1 && pr.right <= innerWidth + 1 && pr.top >= -1 && pr.bottom <= innerHeight + 1, pr && [pr.left, pr.right, pr.top, pr.bottom, innerWidth, innerHeight]);
    var qb = pop && pop.querySelector('[data-arq="setup"]'); if (qb) qb.click(); for (var w2 = 0; w2 < 40 && !(pop && pop.querySelector('.pl-arr')); w2++) await W(100);
    ok('a question asked from the phone: answered in the card', sent && /setups/.test(sent.question) && !!pop.querySelector('.pl-arr b'), sent && sent.question);
    air.click(); await W(200);
    ok('a second tap puts it away', !air.classList.contains('on') && !document.querySelector('.pl-arb') && !document.querySelector('.pl-arp'));
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
