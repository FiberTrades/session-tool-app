(async function () {
  // More timeframes on a phone (Nestor, 2 Dec 2026: "I need to be able to add more timeframes on phone!"): the timeframe sheet ends in a +,
  // which opens the same custom timeframe box as the desktop's; added, the chart goes to it, the bar shows it, and the sheet keeps it.
  // Candles: the stand-ins. Run: E2E_MOBILE=390x844 python tests/browser_test.py tests/phone_tfadd_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    window.__stPlatOff = false;
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB); i++) await W(100);
    await W(1000);
    var P = window.__stPractice;
    try { Object.keys(localStorage).filter(function (k) { return /^st_practice/.test(k); }).forEach(function (k) { localStorage.removeItem(k); }); } catch (e) {}
    var C = P._cfg(); C.layout = 1; C.tfs = [15]; C.ctf = []; C.look = {}; C.mini = false; C.resume = null;
    window.__stLcForce = true; P._cfgSave && P._cfgSave();
    document.querySelectorAll('.stc-gate, #onboarding-modal-bg, .onboarding-modal-bg, #lp-front, [class^="st-tour"]').forEach(function (e) { e.style.setProperty('display', 'none', 'important'); });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 150 && !(P._s() && P._panes().length && P._panes()[0].n > 60); k++) await W(100); await W(800);
    var win = document.getElementById('stpr-win'), tfb = win.querySelector('[data-phtf]');
    ok('a phone: the phone layout (' + innerWidth + 'x' + innerHeight + ')', win.classList.contains('plph'), win.className);
    tfb.click(); await W(300);
    var add = document.querySelector('.ph-tfg [data-phtfadd]');
    ok('the timeframe sheet ends in a +', !!add && add.parentNode.lastElementChild === add && add.getBoundingClientRect().width > 30);
    add.click(); await W(300);
    var inp = document.getElementById('stpr-tfn'), ir = inp && inp.getBoundingClientRect();
    ok('the +: the custom timeframe box, on the screen', inp && ir.left >= 0 && ir.right <= innerWidth && ir.top >= 0 && ir.bottom <= innerHeight, ir && [ir.left, ir.right, ir.top, ir.bottom]);
    // a tap on the chart outside the box closes it (Nestor, 3 Dec 2026: "I need this box to go away when i click outside it on the chart")
    var mnu = document.getElementById('stpr-menu'), pane = win.querySelector('.stpr-pane'), pr = pane.getBoundingClientRect(), tx = pr.left + 40, ty = pr.top + 60;
    var hitEl = document.elementFromPoint(tx, ty), tch = new Touch({ identifier: 1, target: hitEl, clientX: tx, clientY: ty });
    hitEl.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, cancelable: true, clientX: tx, clientY: ty, pointerType: 'touch' }));
    hitEl.dispatchEvent(new TouchEvent('touchstart', { bubbles: true, cancelable: true, touches: [tch], targetTouches: [tch], changedTouches: [tch] })); await W(300);
    ok('a tap on the chart outside the box closes it', !!pane.contains(hitEl) && !mnu.classList.contains('show'), [pane.contains(hitEl), mnu.className]);
    tfb.click(); await W(300); document.querySelector('.ph-tfg [data-phtfadd]').click(); await W(300); inp = document.getElementById('stpr-tfn');
    var ib = inp.getBoundingClientRect(); inp.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, clientX: ib.left + 5, clientY: ib.top + 5, pointerType: 'touch' })); await W(200);
    ok('...a tap inside the box keeps it open', mnu.classList.contains('show'));
    inp.value = '2'; var mb = document.querySelector('[data-tfu="1"]'); if (mb) mb.click(); await W(100);
    document.querySelector('[data-tfok]').click();
    for (var w = 0; w < 60 && P._panes()[0].tf !== 2; w++) await W(100); await W(600);
    ok('Add: the chart is on 2 minutes', P._panes()[0].tf === 2, P._panes()[0].tf);
    ok('...the box shut, the bar\'s button reads 2m', !document.getElementById('stpr-menu').classList.contains('show') && /2m/.test(tfb.textContent), tfb.textContent);
    tfb.click(); await W(300);
    var two = document.querySelector('.ph-tfg [data-phtfv="2"]');
    ok('...and the sheet keeps it, lit, in its place by length', !!two && two.classList.contains('on') && two.nextElementSibling && two.nextElementSibling.getAttribute('data-phtfv') === '5', two && two.parentNode.textContent);
    document.querySelector('.ph-tfg [data-phtfv="15"]').click(); for (var w2 = 0; w2 < 60 && P._panes()[0].tf !== 15; w2++) await W(100); await W(300);
    tfb.click(); await W(300); document.querySelector('.ph-tfg [data-phtfadd]').click(); await W(300);
    var x = document.querySelector('[data-tfx="2"]'); ok('the box lists yours with an x to take one off', !!x);
    if (x) x.click(); await W(300);
    tfb.click(); await W(300);
    ok('...taken off, it leaves the sheet', !document.querySelector('.ph-tfg [data-phtfv="2"]') && (P._cfg().ctf || []).indexOf(2) < 0);
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
