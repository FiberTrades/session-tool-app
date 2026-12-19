(async function () {
  // A bias posted up to 5 minutes after the session has started still counts (Nestor, 19 Dec 2026). The scoring is st_rebuild_leaderboard; here:
  // what the Community line says. Run: python tests/browser_test.py tests/biasgrace_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); }; await W(2500);
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got }); };
  var R = window.Date, off = 0, keep = JSON.stringify(data);
  class FD extends R { constructor() { if (arguments.length) super(...arguments); else super(R.now() + off); } static now() { return R.now() + off; } }
  var say = function (iso) { off = new R(iso).getTime() - R.now(); return window.__stCommGreet().replace(/<[^>]+>/g, ''); };
  try {
    window.Date = FD; data.settings.sessions = [{ name: 'New York', start: '13:00', end: '16:00' }, { name: 'London', start: '07:58', end: '10:00' }];
    data.settings.tradingDays = [1, 2, 3, 4, 5]; data.weeklyCommitments = {}; data.biasSlots = []; data.bias.copiedAt = null;
    var a = say('2026-12-21T07:57:30'); ok('before the session: as it was', /before your session/.test(a), a);
    a = say('2026-12-21T07:58:10'); ok('just started: until 08:03 it still counts', /has started/.test(a) && /before 08:03/.test(a) && /\+10/.test(a), a);
    a = say('2026-12-21T08:02:50'); ok('still said at 08:02', /before 08:03/.test(a), a);
    a = say('2026-12-21T08:03:05'); ok('gone at 08:03', !/has started|before your session/.test(a), a);
    data.bias.copiedAt = new R('2026-12-21T07:59:00').toISOString(); a = say('2026-12-21T08:00:00'); ok('posted: not asked again', !/has started/.test(a), a);
  } catch (e) { ok('no error', false, String(e && e.stack || e)); }
  window.Date = R; try { data = JSON.parse(keep); } catch (e) {}
  return out;
})()
