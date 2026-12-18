(async function () {
  // The weekly review opens by itself only once the week's LAST session has ended (18 Dec 2026): saving Thursday's trades on Friday morning
  // opened it with Friday's session still to come. Run: python tests/browser_test.py tests/weeklyprompt_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  await W(2500);
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got }); };
  var R = window.Date, off = 0;
  class FD extends R { constructor() { if (arguments.length) super(...arguments); else super(R.now() + off); } static now() { return R.now() + off; } }
  var at = function (iso) { off = new R(iso).getTime() - R.now(); };
  var keep = JSON.stringify(data), bg = document.getElementById('review-modal-bg');
  var offer = async function () { bg.classList.remove('show'); window.__stOfferWeekly(); await W(800); var o = bg.classList.contains('show'); bg.classList.remove('show'); return o; };
  try {
    window.Date = FD;
    data.settings.sessions = [{ name: 'London', start: '07:00', end: '10:00' }, { name: 'New York', start: '13:00', end: '16:00' }];
    data.settings.tradingDays = [1, 2, 3, 4, 5]; data.weeklyReviews = []; data.weeklyCommitments = {}; data.activatedDays = [];
    data.currentSeries = [{ date: '2026-12-17T08:30:00', result: 'Win', r: 2, pnl: 100, symbol: 'EURUSD', type: 'Long', accountId: (data.accounts[0] || {}).id }];
    ok('the stand-in trade counts on the account', filterByScope(getAllLifetimeTrades()).length === 1);
    data._lastWeeklyPrompt = '';
    at('2026-12-18T06:30:00'); ok('Friday before the session: saving Thursday\'s trades does not open it', !(await offer()));
    at('2026-12-18T09:00:00'); ok('nor during Friday\'s session', !(await offer()));
    at('2026-12-18T11:00:00'); ok('nor between London and New York', !(await offer()));
    ok('and it does not count as shown', data._lastWeeklyPrompt === '', data._lastWeeklyPrompt);
    at('2026-12-17T17:00:00'); ok('nor on Thursday evening', !(await offer()));
    data._lastWeeklyPrompt = '2026-W51';
    at('2026-12-18T16:05:00'); ok('after Friday\'s last session it opens, even if it came up too early that morning', await offer(), data._lastWeeklyPrompt);
    ok('once only', !(await offer()));
    at('2026-12-19T11:00:00'); await offer(); ok('the weekend reminder still comes', /weekend-nudge/.test(data._lastWeeklyPrompt), data._lastWeeklyPrompt);
  } catch (e) { ok('no error', false, String(e && e.stack || e)); }
  window.Date = R; try { data = JSON.parse(keep); } catch (e) {}
  return out;
})()
