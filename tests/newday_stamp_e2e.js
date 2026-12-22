(async function () {
  // The morning question (Nestor, 30 Oct 2026: "this morning i was not asked if i wanted to clear my bias and review from yesterday, why?"). The day was moved on with
  // yesterday's bias still in the form when two copies of the journal differed: the difference read as "today's work". Run: python tests/browser_test.py tests/newday_stamp_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 100 && typeof newAccountBlank !== 'function'; i++) await W(100);
    document.querySelectorAll('.stc-gate.open').forEach(function (g) { g.classList.remove('open'); });
    var css = document.createElement('style'); css.textContent = '.st-tour-ov, .st-welcome, .stc-gate, #lp-front, #st-demo-bar, #onboarding-modal-bg, [class^="st-tour"] { display: none !important; }'; document.head.appendChild(css);
    var yd = new Date(); yd.setDate(yd.getDate() - 1); yd.setHours(8, 0, 0, 0);
    var yKey = yd.getFullYear() + '-' + String(yd.getMonth() + 1).padStart(2, '0') + '-' + String(yd.getDate()).padStart(2, '0');
    var slot = function (dir, when) { return { symbol: 'EUR/USD', sessionName: 'London', sessionIdx: 0, mode: 'Execution', structure: 'Ranging', location: 'Discount Edge', direction: dir, notes: '', tvLinks: [], date: when, copiedAt: when, sessionDate: yKey }; };
    var journal = function (dir, when) { var d = JSON.parse(JSON.stringify(STCloud.getData())); d.biasSlots = [slot(dir, when)]; d.bias = d.biasSlots[0]; d.activeBiasSlot = 0; d.lastSessionDate = yd.toDateString(); return d; };
    var asked = function () { var m = document.getElementById('new-session-modal-bg'); return !!(m && m.classList.contains('show')); };
    window.__stJournalPulled = false;
    STCloud.setData(journal('Bearish', yd.toISOString()));
    window.dispatchEvent(new Event('focus')); await W(50);
    ok('the new day is noticed and the question waits for the journal', window.__stNewDayPending && window.__stNewDayPending() && !asked());
    STCloud.setData(journal('Bearish', yd.toISOString()));              // a first copy
    STCloud.setData(journal('Bullish', yd.toISOString()));              // a second copy that differs: not today's work, nobody touched it today
    window.__stJournalPulled = true; window.__stNewDayAfterPull(); await W(100);
    ok('two copies that differ: yesterday\'s bias still gets the question', asked(), { day: STCloud.getData().lastSessionDate, pending: window.__stNewDayPending() });
    ok('...and the day has not moved on without an answer', STCloud.getData().lastSessionDate === yd.toDateString(), STCloud.getData().lastSessionDate);
    try { document.getElementById('new-session-modal-bg').classList.remove('show'); } catch (e) {}
    // a bias really posted today: no question, and it is left alone
    window.__stJournalPulled = false;
    STCloud.setData(journal('Bearish', new Date().toISOString()));
    window.__stJournalPulled = true; window.__stNewDayAfterPull(); await W(100);
    ok('a bias posted today: no question', !asked(), STCloud.getData().lastSessionDate);
    ok('...and it stays as it is', STCloud.getData().biasSlots[0].direction === 'Bearish', STCloud.getData().biasSlots[0]);
    // unsaved trades in yesterday's review are named before they are cleared, and offered again after (22 Dec 2026: Monday's winner went unnoticed)
    var acc = newAccountBlank('T', 10000, 'personal'), un = function () { var b = document.getElementById('new-session-unsaved'); return b ? b.textContent : ''; };
    var row = function (id, tk, idea) { return { id: id, accountId: acc.id, symbol: 'EUR/USD', result: 'Win', r: '5', risk: '50', actualGross: 250, costs: '0', mt5Ticket: tk, ideaId: idea, openTs: yd.toISOString() }; };
    var withRev = function (rows, saved) { var d = journal('Bearish', yd.toISOString()); d.accounts = [acc]; d.activeAccountId = acc.id; d.viewScope = 'lifetime'; d.history = []; d.currentSeries = saved || []; d.mt5ForceOffer = [];
      d.mt5UserDismissed = rows.map(function (x) { return String(x.mt5Ticket); }); d.review = { sessionDate: yKey, slotIdx: 0, slotSymbol: 'EUR/USD', slotSession: 'London', trades: rows, rice: [], mindset: [], concepts: [], tvLinks: [], reflection: '' }; d.reviewSlots = [d.review]; d.activeReviewSlot = 0; return d; };
    var ask = async function (d) { document.getElementById('new-session-modal-bg').classList.remove('show'); window.__stJournalPulled = false; STCloud.setData(JSON.parse(JSON.stringify(d))); window.dispatchEvent(new Event('focus')); await W(50); STCloud.setData(JSON.parse(JSON.stringify(d))); window.__stJournalPulled = true; window.__stNewDayAfterPull(); await W(100); };
    await ask(withRev([row('s1', 901, '')], [Object.assign(row('s1x', 901, ''), { date: yd.toISOString() })]));
    ok('a review whose trade is saved: asked, with no warning', asked() && !un(), [asked(), un()]);
    await ask(withRev([row('u1', 911, 'k'), row('u2', 912, 'k')]));
    ok('an unsaved trade and its copy: 1 trade named', asked() && /^1 trade in that review/.test(un()), [asked(), un()]);
    var rows = [911, 912, 913].map(function (tk) { return { ticket: tk, login: 1, symbol: 'EURUSD', direction: 'buy', lots: 1, entry_price: 1.1, exit_price: 1.102, open_time: yd.toISOString(), close_time: yd.toISOString(), pnl: 250, costs: 0, sl_pips: 4, risk_gbp: 50, consumed_at: yd.toISOString() }; });
    STCloud.pullInbox = function () { return Promise.resolve({ data: rows }); };
    var said = []; var tst = window.showUndoToast || showUndoToast; showUndoToast = function (m) { said.push(m); };
    document.getElementById('new-session-confirm').click(); await W(200);
    ok('cleared: its two tickets are back on the import list', JSON.stringify(STCloud.getData().mt5ForceOffer) === '["911","912"]', STCloud.getData().mt5ForceOffer);
    maybePromptAutoSync('session-end'); await W(200);
    ok('...and the import prompt offers those two, not the one really imported', said.some(function (m) { return /2 synced trade/.test(m); }), said);
    showUndoToast = tst;
  } catch (e) { out.push({ name: 'test ran', ok: false, got: String(e && e.stack || e) }); }
  return out;
})()
