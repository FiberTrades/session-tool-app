(async function () {
  // What a member does by hand is said (29 Dec 2026, Nestor: "can we create nudges for manually closed trades and anything done manually too
  // so the app doesnt seem broken?"): a trade closed by hand, from the app or by the EA, a margin stop-out, and the stop or target of an open
  // trade moved, set or taken off - one line per move, not while the EA places its levels, not for a price refresh, break-even's own words
  // left alone. Stand-ins only: nothing is sent anywhere. Run: python tests/browser_test.py tests/manualalerts_e2e.js  (E2E_LANG=es too)
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 200 && !(window.__stNudge && window.__stEA); i++) await W(100);
    await W(2000);
    try { STCloud.getData()._tourDoneV1 = true; } catch (e) {}
    document.querySelectorAll('[class^="st-tour"], .st-greet-pop').forEach(function (e) { e.remove(); });
    var es = window._stT('en', 'es') === 'es';
    var D = STCloud.getData(), A = D.accounts[0];
    A.name = 'Test'; A.currency = 'GBP'; A.riskRules = Object.assign({}, A.riskRules || {}, { beThresholdMode: 'amount', beThresholdAmount: 20 });
    D.accounts = [A]; D.mt5LoginMap = { '90001234': A.id };
    D.settings = D.settings || {}; D.settings.nudges = Object.assign({}, D.settings.nudges || {}, { on: false, trades: true, sound: 'off' });
    window.currentUser = { id: '00000000-0000-0000-0000-0000000000e1', email: 'member@example.com' };
    var claims = []; window._claimSessionAlertCloud = function (k) { claims.push(k); return Promise.resolve('won'); }; try { _claimSessionAlertCloud = window._claimSessionAlertCloud; } catch (e) {}
    var iso = function (ago) { return new Date(Date.now() - ago).toISOString(); };
    var card = function () { var c = document.getElementById('st-nudge'); return c ? c.textContent : ''; };
    var until = async function (re, n) { for (var k = 0; k < (n || 48) && !re.test(card()); k++) await W(250); return re.test(card()); };
    var send = function (tk, o, closed) { var raw = Object.assign({ ticket: tk, login: '90001234', symbol: 'EURUSD', direction: 'long', opened_at: iso(600000), risk: 100, tick_at: iso(0) }, o);
      window.__stNudge.observe(null, { ticket: tk, closed: !!closed, pnl: o.pnl == null ? null : o.pnl, symbol: 'EURUSD', direction: 'long' }, raw); };
    var shut = function (tk, pnl, why) { send(tk, { pnl: pnl, close_reason: why, closed_at: iso(0) }, true); };
    var T = es ? { closed: 'Tu operación larga de EURUSD está cerrada: ', so: /Tu bróker ha cerrado tu operación larga de EURUSD por falta de margen: −£100\.00 · −1\.0R\./, slin: /Stop acercado en tu operación larga de EURUSD, ahora en −0\.5R\./, slout: /Stop alejado en tu operación larga de EURUSD, ahora en −0\.8R\./, slx: /Stop loss quitado de tu operación larga de EURUSD\./, slset: /Stop loss puesto en tu operación larga de EURUSD en −0\.7R\./, tpmv: /Objetivo movido en tu operación larga de EURUSD, ahora en \+3\.0R\./, tpx: /Objetivo quitado/, tpset: /Objetivo puesto en tu operación larga de EURUSD en \+2\.0R\./ }
               : { closed: 'Your EURUSD long is closed: ', so: /Your broker closed your EURUSD long for low margin: −£100\.00 · −1\.0R\./, slin: /Stop moved closer on your EURUSD long, now at −0\.5R\./, slout: /Stop moved further away on your EURUSD long, now at −0\.8R\./, slx: /Stop loss removed from your EURUSD long\./, slset: /Stop loss set on your EURUSD long at −0\.7R\./, tpmv: /Target moved on your EURUSD long, now at \+3\.0R\./, tpx: /Target removed/, tpset: /Target set on your EURUSD long at \+2\.0R\./ };
    var has = function (s) { return card().indexOf(T.closed + s) >= 0; };
    var hit = async function (s) { for (var k = 0; k < 48 && !has(s); k++) await W(250); return has(s); };
    shut(910001, 80, 'manual'); ok('closed by hand: the result, money and R', await hit('+£80.00 · +0.8R.'), card());
    ok('seen on this screen, so the phone does not say it again', claims.some(function (c) { return /^seen:tr_closed:910001/.test(c); }), claims);
    shut(910002, -40, 'ea'); ok('closed from the app or by the EA: said too', await hit('−£40.00 · −0.4R.'), card());
    shut(910003, 2, 'other'); ok('next to nothing: the money, no R', await hit('+£2.00.'), card());
    shut(910004, -100, 'so'); ok('a margin stop-out: the broker closed it', await until(T.so), card());
    shut(910005, 77, null); await W(1500); ok('no reason sent: nothing said', card().indexOf('77') < 0, card());
    // levels
    send(920001, { sl_r: -1, tp_r: 2, opened_at: iso(5000) }); send(920001, { sl_r: -0.6, tp_r: 2, opened_at: iso(6000) });
    send(920002, { sl_r: -1, tp_r: 2 }); send(920002, { sl_r: -1, tp_r: 2, r_now: 0.4 }); send(920002, { sl_r: -0.96, tp_r: 2.05 });
    send(920003, { sl_r: -1, tp_r: 2 }); send(920003, { sl_r: 0.02, tp_r: 2 });
    await W(5000); var c0 = card();
    ok('nothing for the EA placing its levels, a price refresh, a hair\'s move, or a stop at the entry (break-even says that)', !/−0\.6R|920|−1\.0R[^.]|\+0\.0R|, now at|ahora en/.test(c0.replace(T.so, '')), c0);
    send(920004, { sl_r: -1, tp_r: 2 }); for (var s of [-0.9, -0.8, -0.7, -0.6, -0.5]) { send(920004, { sl_r: s, tp_r: 2 }); await W(300); }
    ok('the stop dragged closer: said once, where it was let go', await until(T.slin) && !/−0\.[6-9]R/.test(card()), card());
    send(920004, { sl_r: -0.8, tp_r: 2 }); ok('the stop moved further away', await until(T.slout), card());
    send(920004, { sl_r: null, tp_r: 3 }); ok('the stop removed and the target moved, together', await until(T.slx) && T.tpmv.test(card()), card());
    send(920004, { sl_r: -0.7, tp_r: null }); ok('the stop set again, the target removed', await until(T.slset) && T.tpx.test(card()), card());
    send(920004, { sl_r: -0.7, tp_r: 2 }); ok('the target set', await until(T.tpset), card());
    send(920005, { sl_r: -1, tp_r: 2 }); send(920005, { sl_r: -0.3, tp_r: 2 }); shut(920005, 33, 'manual'); await hit('+£33.00'); await W(4500);
    ok('moved, then closed before it settled: only the close is said', has('+£33.00') && !/−0\.3R/.test(card()), card());
    // pending orders (EA 9.26): the server's rows, a repeat said once, each move its own line, an old one never
    var ord = function (tk, act, px, ago) { window.__stNudge.order({ ticket: String(tk), login: '90001234', act: act, kind: 'buy_limit', symbol: 'EURUSD', price: px, digits: 5, at: iso(ago || 0) }); };
    var n = function (re) { return (card().match(re) || []).length; };
    ord(1, 'placed', 1.1725); ord(1, 'placed', 1.1725); await W(300);
    ok('an order placed: said once', n(es ? /Orden buy limit de EURUSD puesta en 1\.17250\./g : /EURUSD buy limit placed at 1\.17250\./g) === 1, card());
    ord(1, 'moved', 1.173); await W(300); ord(1, 'moved', 1.174); await W(300);
    ok('moved twice: each place', n(es ? /se ha movido a 1\.17[34]00\./g : /buy limit moved to 1\.17[34]00\./g) === 2, card());
    ord(1, 'cancelled', 1.174); await W(300); ok('cancelled', n(es ? /en 1\.17400 est\u00e1 cancelada\./g : /at 1\.17400 is cancelled\./g) === 1, card());
    ok('seen here, so not on the phone, under the server\'s own keys', ['seen:tr_ordnew:1', 'seen:tr_ordmv:1:1.17400', 'seen:tr_ordx:1'].every(function (k) { return claims.indexOf(k) >= 0; }), claims);
    ord(2, 'expired', 1.18); await W(300); ok('expired', n(es ? /1\.18000 ha caducado\./g : /1\.18000 has expired\./g) === 1, card());
    ord(3, 'placed', 1.19, 900000); await W(300); ok('an old one: nothing', card().indexOf('1.19000') < 0, card());
    ord(4, 'x', 1.2);
    D.settings.nudges.trades = false; send(920006, { sl_r: -1, tp_r: 2 }); send(920006, { sl_r: -0.4, tp_r: 2 }); shut(910006, 55, 'manual'); ord(5, 'placed', 1.21); await W(4600);
    ok('Trade alerts off: nothing', !/−0\.4R|55\.00|1\.2/.test(card()), card());
    ok('no nudge history entry', !Object.keys(D.nudgeLog || {}).some(function (d) { return Object.keys(D.nudgeLog[d]).some(function (k) { return /^tr_/.test(k); }); }));
    var R = document.getElementById('st-nudge'), bx = R && R.getBoundingClientRect(); ok('the card stays on the screen', !!bx && bx.left >= 0 && bx.right <= innerWidth + 1 && bx.top >= 0, bx && [bx.left, bx.right, bx.top, innerWidth]);
  } catch (e) { ok('test ran', false, String(e && e.stack || e)); }
  return out;
})()
