(async function () {
  // Set up like your Lead (Nestor, 29 Dec 2026: "can the app ask if the new account wants to copy all settings, daily limits, TP targets ,risk
  // etc from the lead account"). Stand-ins only: __stTM.acct is replaced, nothing reaches a real EA.
  // Run: python tests/browser_test.py tests/fromlead_e2e.js   (E2E_LANG=es, E2E_MOBILE=375x812)
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  var acct0, role0, rows0, open0, jp0, rdy0;
  try {
    for (var i = 0; i < 200 && !(window.__stFromLead && window.__stPractice && window.__stTM && window.__stRules && window.__stEA && window.__stLive); i++) await W(100);
    await W(1200); var F = window.__stFromLead, D = STCloud.getData();
    D._tourDoneV1 = true; document.querySelectorAll('[class^="st-tour"]').forEach(function (e) { e.remove(); });
    var lead = D.accounts[0]; lead.status = 'active'; lead.name = 'Lead 70K';
    lead.riskRules = { maxTrades: 1, maxLossMode: 'amount', maxLossAmount: 700, maxRiskMode: 'pct', maxRiskPct: 1, firmDailyMode: 'pct', firmDailyPct: 5, maxDrawdownPct: 10 };
    var mk = function (id, name, rr) { var a = { id: id, name: name, status: 'active', startingBalance: 0, riskRules: rr || {} }; D.accounts.push(a); return a; };
    var ten = mk('t10', 'New 10K', { firmDailyMode: 'pct', firmDailyPct: 3, maxLossMode: 'pct', maxLossPct: 2 }), sev = mk('t70', 'New 70K'), eur = mk('teu', 'New EUR');
    D.mt5LoginMap = { '1': lead.id }; delete D.leadAsk; delete D.fromLead;
    var row = function (lg, sym, size, cur) { return { login: lg, symbol: sym, ea_version: '9.28', updated_at: new Date().toISOString(), settings: { start_bal: size, bal: size, currency: cur, copy_role: lg === '1' ? 'lead' : 'off' } }; };
    var ROWS = { a: row('1', 'EURUSD', 70000, 'GBP'), b: row('2', 'EURUSD.r', 10000, 'GBP'), c: row('3', 'EURUSD', 70000, 'GBP'), d: row('4', 'EURUSD', 35000, 'EUR') };
    rows0 = window.__stEA.rows; window.__stEA.rows = function () { return ROWS; }; rdy0 = window.__stEA.ready; window.__stEA.ready = function () { return true; }; jp0 = window.__stJournalPulled; window.__stJournalPulled = true;
    var OPEN = {}; open0 = window.__stLive.openOn; window.__stLive.openOn = function (lg) { return !!OPEN[lg]; };
    var LS = { risk_mode: 'amount', risk_amount: 500, risk_percent: 1, fixed_lot: 0.1, sl_min: 2, sl_max: 4, tp_on: true, tp_mode: 'pips', tp_value: 20, be_offset_mode: 'rr', be_offset: 0.1, partials: '50/25', ts_unit: 'rr', ts: '1.00', pip: 0.0001, unit: 'pips', exec_key: 'O' };
    var DEF = { risk_mode: 'percent', risk_amount: 100, risk_percent: 1, fixed_lot: 0.01, sl_min: 5, sl_max: 20, tp_on: false, tp_mode: 'rr', tp_value: 2, be_offset_mode: 'pips', be_offset: 0, partials: '', ts_unit: 'rr', ts: '', pip: 0.0001, unit: 'pips', exec_key: 'O' };
    var cp = function (o, x) { return Object.assign(JSON.parse(JSON.stringify(o)), x || {}); };
    // a fake EA: takes "cfg" and reports its settings, as 9.28 does
    var sent = [], NO = {}, EA = {}; acct0 = window.__stTM.acct;
    window.__stTM.acct = function (o) { sent.push(o); if (NO[o.login]) return Promise.resolve({ ok: false, why: NO[o.login] }); var st = EA[o.login + '|' + o.sym];
      o.cp.split(';').forEach(function (x) { var i = x.indexOf('='), k = x.slice(0, i), v = x.slice(i + 1), n = +v; if (k === 'rm') st.risk_mode = v; if (k === 'ra') st.risk_amount = n; if (k === 'rp') st.risk_percent = n; if (k === 'fl') st.fixed_lot = n; if (k === 'mn') st.sl_min = n; if (k === 'mx') st.sl_max = n; if (k === 'tpo') st.tp_on = !!n; if (k === 'tpm') st.tp_mode = v; if (k === 'tpv') st.tp_value = n; if (k === 'beo') st.be_offset = n; if (k === 'bem') st.be_offset_mode = v; if (k === 'ts') st.ts = v; if (k === 'tsu') st.ts_unit = v; if (k === 'pc') st.partials = v; });
      setTimeout(function () { F.set({ s: o.sym, lg: +o.login, st: cp(st) }); }, 120); return Promise.resolve({ ok: true }); };
    var hi = function (lg, sym, x) { var st = EA[lg + '|' + sym] = cp(lg === '1' ? LS : DEF, x); F.set({ s: sym, lg: +lg, st: cp(st) }); };
    var box = function () { return document.getElementById('fl-bg'); }, press = function (k) { box().querySelector('[data-fl="' + k + '"]').click(); };
    var till = async function (f) { for (var i = 0; i < 100 && !f(); i++) await W(100); };
    F._clear(); hi('1', 'EURUSD'); hi('1', 'XAUUSD', { pip: 0.1, risk_amount: 250, sl_max: 40 });
    F._tick(); ok('accounts already here are never asked about', !box() && D.leadAsk['1'] === 1);
    D.mt5LoginMap['2'] = 't10'; F._tick(); ok('not signed in yet: no question', !box());
    hi('2', 'EURUSD.r', { pip: 0.0001 }); F._tick(); var tx = box() ? box().innerText : '';
    ok('signed in: asked, with both names', /New 10K/.test(tx) && /Lead 70K/.test(tx), tx.slice(0, 200));
    ok('500 on 70K is 71 on 10K, and the box says why', /71/.test(tx) && !/500/.test(tx) && /same share|misma parte/.test(tx), tx);
    ok('nothing sent before the answer', sent.length === 0 && !ten.riskRules.maxTrades);
    var m = box().querySelector('.modal').getBoundingClientRect(); ok('the box fits the screen', m.left >= 0 && m.right <= innerWidth + 1 && box().querySelector('.fl-l').scrollWidth <= box().querySelector('.fl-l').clientWidth + 1, [m.left, m.right, innerWidth]);
    press('yes'); await till(function () { return box() && box().querySelector('.fl-r.ok'); }); var e2 = EA['2|EURUSD.r'];
    ok('the chart has the Lead\'s settings', e2.risk_mode === 'amount' && e2.risk_amount === 71 && e2.sl_min === 2 && e2.sl_max === 4 && e2.tp_on && e2.tp_mode === 'pips' && e2.tp_value === 20 && e2.partials === '50/25' && e2.ts === '1.00' && e2.be_offset === 0.1, e2);
    ok('only its own account was written to', sent.length === 1 && sent.every(function (o) { return o.login === '2' && o.a === 'cfg' && !/(^|;)(on|ord|mtd)=/.test(o.cp); }), sent);
    ok('its own rules: 1 trade, daily loss at its size, risk %', ten.riskRules.maxTrades === 1 && ten.riskRules.maxLossMode === 'amount' && ten.riskRules.maxLossAmount === 100 && ten.riskRules.maxRiskPct === 1, ten.riskRules);
    ok('the firm\'s limits are not the Lead\'s', ten.riskRules.firmDailyPct === 3 && ten.riskRules.maxDrawdownPct === undefined, ten.riskRules);
    press('close'); F._tick(); ok('asked once', !box());
    hi('2', 'XAUUSD', { pip: 0.01, unit: 'points' }); F._tick(); await W(500); var x2 = EA['2|XAUUSD'];
    ok('a chart opened later gets its own, in its own units', x2.sl_max === 400 && x2.risk_amount === 35.71 - 0.71 && sent.length === 2, x2); F._tick(); await W(300); ok('...once', sent.length === 2, sent.length);
    D.mt5LoginMap['3'] = 't70'; hi('3', 'EURUSD'); F._tick(); ok('same size: the same amount, no word about size', /500/.test(box().innerText) && !/same share|misma parte/.test(box().innerText), box().innerText);
    press('no'); F._tick(); F._tick(); ok('Not now: nothing changes, not asked again', !box() && sent.length === 2 && !sev.riskRules.maxTrades);
    D.mt5LoginMap['4'] = 'teu'; hi('4', 'EURUSD'); F._tick(); ok('another currency: the same share of its own size', /250/.test(box().innerText), box().innerText);
    NO['4'] = 'off'; press('yes'); await till(function () { return box() && box().querySelector('.fl-r.no'); }); ok('refused by MT5: said, with Try again', !!box().querySelector('.fl-r.no') && !!box().querySelector('[data-fl="yes"]'), box().innerText);
    delete NO['4']; OPEN['4'] = true; var n0 = sent.length; press('yes'); await W(500); ok('a trade open there: its chart is left alone', sent.length === n0 && !!box().querySelector('.fl-r.no'), box().innerText);
    OPEN = {}; press('yes'); await till(function () { return box() && !box().querySelector('.fl-r.no') && box().querySelector('[data-fl="close"]'); }); ok('...and set once it is closed', EA['4|EURUSD'].risk_amount === 250, EA['4|EURUSD']); press('close');
    ROWS.a.settings.copy_role = 'off'; D.mt5LoginMap['5'] = 't70'; D.leadAsk['3'] = Date.now(); F._tick(); ok('no Lead: no question', !box());
    ROWS.a.settings.copy_role = 'lead'; delete D.mt5LoginMap['5']; D.leadAsk['3'] = 1;
    window.__stAccOpen('t70', 'mt5'); await W(700); var b = document.querySelector('[data-sacc-fromlead="3"]'); ok('Settings has it any time', !!b); if (b) { b.click(); await W(200); ok('...and shows the figures first', !!box() && /500/.test(box().innerText) && +getComputedStyle(box()).zIndex > +getComputedStyle(document.getElementById('settings-modal-bg')).zIndex); }
  } catch (e) { ok('test ran', false, String(e && e.stack || e)); }
  try { window.__stFromLead._clear(); window.__stTM.acct = acct0; window.__stEA.rows = rows0; window.__stEA.ready = rdy0; window.__stLive.openOn = open0; window.__stJournalPulled = jp0; } catch (e) {}
  return out;
})()
