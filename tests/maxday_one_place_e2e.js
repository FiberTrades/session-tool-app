(async function () {
  // Max trades a day is set in ONE place, Settings > Accounts, and the EA stops at it (Nestor, 29 Dec 2026: "i already set my max trades per
  // day in settings accounts, why did i have to change it here from 0 to 1 again?"). EA 9.28: "dn" in the account's rules, every symbol
  // together; the Charts panel shows it and has no box. An older EA keeps the box. Stand-ins only: nothing reaches a real EA.
  // Run: python tests/browser_test.py tests/maxday_one_place_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 200 && !(window.__stPractice && window.__stSB && window.__stLC && window.__stRules && window.__stAccFill); i++) await W(100);
    await W(800);
    try { STCloud.getData()._tourDoneV1 = true; } catch (e) {} document.querySelectorAll('[class^="st-tour"]').forEach(function (e) { e.remove(); });
    var ES = (document.documentElement.lang || '').slice(0, 2) === 'es' || (window._stT && window._stT('a', 'b') === 'b');
    var R = window.__stRules, D = STCloud.getData(), a = D.accounts[0];
    D.mt5LoginMap = { '999': a.id }; a.riskRules = { maxTrades: 1 }; delete a.ruleDay; delete a.ruleBreak;
    ok('the EA gets the account\'s number (dn=1)', /^dn=1;/.test(R._rulesStr(a)), R._rulesStr(a));
    a.riskRules.maxTrades = 3; ok('raised the same day: 1 holds today, 3 from tomorrow', /^dn=1;/.test(R._rulesStr(a)) && R.state(a).pending.dn === 3 && /3/.test(R.soonTrades(a)), R.soonTrades(a));
    delete a.riskRules.maxTrades; ok('cleared the same day: 1 holds today, no limit from tomorrow', /^dn=1;/.test(R._rulesStr(a)) && /no limit|sin límite/.test(R.soonTrades(a)), R.soonTrades(a));
    a.ruleDay.day = '2000-01-01'; ok('...and the next day nothing is sent', R._rulesStr(a) === '' && R.soonTrades(a) === '', R._rulesStr(a));
    a.riskRules.maxTrades = 2; a.ruleDay = null; R._eff(a); a.riskRules.maxTrades = 1; ok('lowered: at once', /^dn=1;/.test(R._rulesStr(a)) && R.soonTrades(a) === '', R._rulesStr(a));

    var now = Math.floor(Date.now() / 1000), un = now + 7200;
    var says = function (cnt, old) { R._eaSet({ s: 'EURUSD', lg: '999', st: { rr: R._rulesStr(a), ru: '0|0|0|0|0|0|0|0|' + un + '|1|2|' + un + '|0.00' + (old ? '' : '|' + cnt + '|' + un) } }); };
    says(0); ok('no trade today: allowed', R.check({ login: '999', symbol: 'EURUSD' }).ok);
    says(1); var c = R.check({ login: '999', symbol: 'XAUUSD' });
    ok('one trade today: refused on any symbol, with when it opens again', !c.ok && c.rule === 'cnt' && c.kind === 'lock' && c.until === un * 1000 && /\(1 (trade|operación)\)/.test(c.why) && c.code === 'rule:cnt:' + un + ':1', c);
    ok('the EA\'s own codes in words, a waiting order too', /\(2 (trades|operaciones)\)/.test(R.codeText('rule:cnt:' + un + ':2')) && /waiting|pendiente/.test(R.codeText('rule:cntw:' + un + ':1')), [R.codeText('rule:cnt:' + un + ':2'), R.codeText('rule:cntw:' + un + ':1')]);
    ok('the "closed elsewhere" row says nothing about it', !/ru-lockline/.test(R.html(a)));
    says(1, true); ok('an EA older than 9.28 does not say its count: nothing refused here', R.check({ login: '999', symbol: 'EURUSD' }).ok);

    // the panel
    var P = window.__stPractice, C = P._cfg(); C.layout = 1; C.tfs = [1, 60, 15, 240]; C.max = false; C.lvCol = false; C.mm = Object.assign({}, C.mm, { col: false, on: true });
    window.__stLcForce = true; document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 250 && !(P._s() && P._s().live && P._panes().length && P._panes()[0].n); k++) await W(100);
    await W(500);
    var S = P._s(), LV = P._lv(), raw = S.sym.raw, set = { active: 1, max_trades_day: 0, pip: 0.0001, risk_mode: 'amount', risk_amount: 500, sl_min: 2, sl_max: 4, tp_on: 1, tp_mode: 'pips', tp_value: 20 };
    LV.set = LV.set || {};
    var show = function (v, st) { S.ea = { raw: raw, lg: '999', v: v }; LV.set[raw + '|999'] = Object.assign({}, set, st || {}); C.mm.maxDay = +LV.set[raw + '|999'].max_trades_day; C.mm.on = true; if (!LV.mmStash) { LV.mmStash = {}; ['mm', 'tgtR', 'tgtOn', 'tgtUnit', 'tgtPx', 'stopPx'].forEach(function (k) { LV.mmStash[k] = JSON.parse(JSON.stringify(C[k] === undefined ? null : C[k])); }); } P._paintMM(); return document.getElementById('stpr-mm'); };
    says(0); var el = show('9.28'), b = el.querySelector('[data-mm="maxset"]');
    ok('EA 9.28: no box, the account\'s number and where it is set', !el.querySelector('[data-mmi="maxd"]') && b && b.textContent === '1' && /Settings, Accounts|Ajustes, Cuentas/.test(el.textContent), [b && b.textContent]);
    el = show('9.28', { active: 0, max_trades_day: 1 }); ok('...the chart\'s old number no longer locks it', P._dayLocked() === false);
    el = show('9.27'); ok('an older EA keeps its box', !!el.querySelector('[data-mmi="maxd"]') && !el.querySelector('[data-mm="maxset"]'));
    a.riskRules = {}; a.ruleDay = null; el = show('9.28'); b = el.querySelector('[data-mm="maxset"]');
    ok('no number set: says so', b && /No limit|Sin límite/.test(b.textContent), b && b.textContent);
    a.riskRules = { maxTrades: 1 }; a.ruleDay = null; R._eff(a); el = show('9.28'); el.querySelector('[data-mm="maxset"]').click(); await W(900);
    var f = document.getElementById('settings-risk-max-trades');
    ok('a click on it opens Settings at that box', f && f.offsetParent !== null && document.activeElement === f && f.value === '1', [!!f, f && f.value, document.activeElement && document.activeElement.id]);
    var soon = document.getElementById('settings-risk-max-trades-soon');
    if (f) { f.value = '4'; f.dispatchEvent(new Event('change', { bubbles: true })); await W(300); }
    f = document.getElementById('settings-risk-max-trades'); soon = document.getElementById('settings-risk-max-trades-soon');
    ok('raised there: saved, and "From tomorrow: 4" under it', a.riskRules.maxTrades === 4 && soon && soon.offsetParent !== null && /4/.test(soon.textContent), [a.riskRules.maxTrades, soon && soon.textContent]);
  } catch (e) { ok('test ran', false, String(e && e.stack || e)); }
  window.__stLcForce = false; try { window.__stPractice.close(); } catch (e) {}
  return out;
})()
