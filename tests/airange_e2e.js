(async function () {
  // AI range (Nestor, 1 Dec 2026, with TradingView's: "is it possible to build something like this from TV?"): the rail button under the Eraser, a drag across
  // the chart shades that stretch, a card offers three questions and a box; the answer comes into the card; the cross puts it all away. The assistant is a
  // stand-in here (window.STAI.askRange): what it is sent is checked, not what a model says. Candles: the stand-ins.
  // Run: python tests/browser_test.py tests/airange_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    window.__stPlatOff = false; window.__stLcForce = true;
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB && window.STAI); i++) await W(100);
    await W(1000);
    var P = window.__stPractice, sent = null;
    window.STAI.askRange = async function (rg) { sent = rg; await W(50); return 'Price climbed **12 pips** after London opened.\n- First leg at 07:35\n- Pause near the high'; };
    document.querySelectorAll('.stc-gate, #onboarding-modal-bg, .onboarding-modal-bg, #lp-front, [class^="st-tour"]').forEach(function (e) { e.style.setProperty('display', 'none', 'important'); });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 150 && !(P._s() && P._panes().length && P._panes()[0].n > 60 && document.querySelector('[data-plair]')); k++) await W(100); await W(800);
    var p = P._panes()[0], ch = p.el.querySelector('.stpr-pc'), r = ch.getBoundingClientRect();
    var mev = function (t, x, y, b) { var el = document.elementFromPoint(r.left + x, r.top + y) || ch; el.dispatchEvent(new MouseEvent(t, { clientX: r.left + x, clientY: r.top + y, bubbles: true, cancelable: true, button: 0, buttons: b })); };
    var ab = document.querySelector('[data-plair]');
    ok('the AI range button is in the left rail, under the Eraser', ab && ab.previousElementSibling && ab.previousElementSibling.hasAttribute('data-plera'));
    ab.click(); await W(100);
    ok('pressed: on, the cross is not', ab.classList.contains('on') && !document.querySelector('[data-plcur]').classList.contains('on'));
    var n0 = P._dr().list.length, x0 = r.width * 0.3, x1 = r.width * 0.55, y = r.height * 0.5;
    mev('mousedown', x0, y, 1); for (var s = 1; s <= 8; s++) { mev('mousemove', x0 + (x1 - x0) * s / 8, y, 1); await W(16); } mev('mouseup', x1, y, 0); await W(200);
    var band = document.querySelector('.pl-arb'), br = band && band.getBoundingClientRect();
    ok('a drag shades the stretch between the press and the release', br && Math.abs(br.left - (r.left + x0)) < 12 && Math.abs(br.right - (r.left + x1)) < 12, br && [br.left - r.left, br.right - r.left]);
    ok('...and draws nothing on the chart', P._dr().list.length === n0, P._dr().list.length);
    var pop = document.querySelector('.pl-arp');
    ok('the card: four questions (one: does it fit my setups) and a box for your own', pop && pop.querySelectorAll('[data-arq]').length === 4 && !!pop.querySelector('[data-arq="setup"]') && !!pop.querySelector('.pl-arf input'), pop && pop.textContent.slice(0, 90));
    var qb = pop.querySelector('[data-arq="explain"]'), qr = qb.getBoundingClientRect();
    ['pointerdown', 'mousedown'].forEach(function (t) { qb.dispatchEvent(new MouseEvent(t, { clientX: qr.left + 5, clientY: qr.top + 5, bubbles: true, cancelable: true, button: 0, buttons: 1 })); });
    ['pointerup', 'mouseup'].forEach(function (t) { qb.dispatchEvent(new MouseEvent(t, { clientX: qr.left + 5, clientY: qr.top + 5, bubbles: true, cancelable: true, button: 0, buttons: 0 })); });
    ok('a real press on a question keeps the card and the stretch (1 Dec 2026: "it dissaperas")', document.querySelector('.pl-arp') === pop && !!document.querySelector('.pl-arb'));
    var ip = pop.querySelector('.pl-arf input'), irr = ip.getBoundingClientRect(); ['pointerdown', 'mousedown'].forEach(function (t) { ip.dispatchEvent(new MouseEvent(t, { clientX: irr.left + 5, clientY: irr.top + 5, bubbles: true, cancelable: true, button: 0, buttons: 1 })); });
    ok('...a press in the box keeps it too', document.querySelector('.pl-arp') === pop);
    qb.click(); for (var w2 = 0; w2 < 40 && !pop.querySelector('.pl-arr'); w2++) await W(100);
    ok('asked: the stretch goes with the question (symbol, timeframe, candles, numbers in pips)', sent && sent.question === 'Explain this price move' && /EURUSD/.test(sent.symbol) && sent.candles.length > 2 && sent.unit === 'pips' && typeof sent.stats.change === 'number' && sent.candles.length <= 160, sent && { q: sent.question, sym: sent.symbol, tf: sent.tf, n: sent.candles.length, st: sent.stats });
    var nPb = 0; try { nPb = window.__stPb.list().filter(function (x) { return x && x.name; }).length; } catch (x) {}
    ok('...with the candles before it (for the phase) and his setups from the playbook (1 Dec 2026: "use my plan and academy knowledge")', sent && Array.isArray(sent.before) && sent.before.length > 3 && sent.before.length <= 40 && Array.isArray(sent.plan) && sent.plan.length === Math.min(10, nPb), sent && { before: sent.before && sent.before.length, plan: sent.plan && sent.plan.length, nPb: nPb });
    var ans = pop.querySelector('.pl-arr');
    ok('the answer shows in the card, bold and bullets kept', ans && ans.querySelector('b') && ans.querySelectorAll('li').length === 2, ans && ans.innerHTML.slice(0, 120));
    var inp = pop.querySelector('.pl-arf input'); inp.value = 'Why did it stall?'; pop.querySelector('.pl-arf').dispatchEvent(new Event('submit', { bubbles: true, cancelable: true })); for (var w3 = 0; w3 < 40 && sent.question !== 'Why did it stall?'; w3++) await W(100); await W(200);
    ok('your own question goes too', sent.question === 'Why did it stall?');
    document.querySelector('[data-plcur]').click(); await W(100);
    ok('the cross puts it away: no stretch, no card, the button off', !document.querySelector('.pl-arb') && !document.querySelector('.pl-arp') && !ab.classList.contains('on'));
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
