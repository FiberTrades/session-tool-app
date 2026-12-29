// A trade that closes flips its box to the result and says nothing in the middle of the screen (29 Dec 2026, Nestor: "do i still need
// these if i have the nudges? i find them annoying"): the trade alerts say a target or a stop.
(async function () {
  var out = [], ok = function (n, c, g) { out.push({ name: n, ok: !!c, got: g }); }, W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  try {
    var L = window.__stLive, now = Date.now(), iso = function (ms) { return new Date(ms).toISOString(); };
    var realPull = window.STCloud.pullInbox, realDel = window.__stLiveDeleteRow, deleted = [], pulls = 0, inbox = [];
    window.STCloud.pullInbox = function () { pulls++; return Promise.resolve({ data: inbox }); };
    window.__stLiveDeleteRow = function (t) { deleted.push(String(t)); };
    window.__stLiveCloseWatch(); await W(100);
    ok('no trade running: the inbox is not asked', pulls === 0, pulls);
    L.upsert({ ticket: 990101, symbol: 'EURUSD', direction: 'buy', pnl: 0, opened_at: iso(now - 600000), closed_at: null });
    await W(200);
    ok('a running trade shows open', L.isOpen(990101));
    inbox = [{ ticket: 990101, symbol: 'EURUSD', direction: 'buy', pnl: -250, close_time: iso(now - 5000) }];
    window.__stLiveCloseWatch(); await W(600);
    ok('it closes: the box flips to closed', !L.isOpen(990101));
    ok('...its live row is cleared, so a reload does not show it running', deleted.indexOf('990101') >= 0, deleted);
    ok('...and no card in the middle of the screen', !document.getElementById('st-live-note-host') && !document.body.classList.contains('st-live-note-open'));
    var p0 = pulls; window.__stLiveCloseWatch(); await W(100);
    ok('nothing running any more: the inbox is left alone', pulls === p0, [p0, pulls]);
    window.STCloud.pullInbox = realPull; window.__stLiveDeleteRow = realDel;
  } catch (e) { ok('test ran', false, String(e && e.stack || e)); }
  return out;
})()
