(async function () {
  // Bloomberg TV stays live (22 Dec 2026: "why is this ... not at the end playing live content?" - it played 9 h 58 min behind).
  // A stand-in player: a same-page frame whose commands are read, with the real player's progress messages.
  // Run: python tests/browser_test.py tests/bb_live_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (n, c, g) { out.push({ name: n, ok: !!c, got: g === undefined ? null : g }); };
  var realNow = Date.now, skew = 0;
  try {
    for (var i = 0; i < 200 && document.readyState !== 'complete'; i++) await W(100);
    await W(2500);
    var ifr = document.getElementById('bloomberg-floater-iframe'), cmds = [];
    ifr.src = 'about:blank'; await W(500);
    ifr.contentWindow.addEventListener('message', function (e) { try { var m = JSON.parse(e.data); if (m.func === 'seekTo') cmds.push(m); } catch (x) {} });
    Date.now = function () { return realNow() + skew; };
    var say = async function (behind, ps, o) { o = o || {};
      var end = 12561886, inf = { progressState: { current: end - behind, seekableEnd: o.stale ? end - behind : end, duration: o.stale ? end - behind : end + 3, ingestionTime: Date.now() / 1000 - 20 - behind } };
      if (ps !== undefined) inf.playerState = ps;
      window.dispatchEvent(new MessageEvent('message', { origin: 'https://www.youtube-nocookie.com', source: ifr.contentWindow, data: JSON.stringify({ event: 'infoDelivery', info: inf }) })); await W(60); };
    await say(0, 1); ok('at the live edge: left alone', cmds.length === 0, cmds.length);
    await say(30); ok('30 s behind: left alone', cmds.length === 0, cmds.length);
    await say(35904, 2); ok('paused, 10 h behind: left alone', cmds.length === 0, cmds.length);
    await say(35904, 1); ok('playing again 10 h behind: sent to live', cmds.length === 1 && cmds[0].args[0] > 12561886, cmds);
    await say(35904); ok('...one try at a time', cmds.length === 1, cmds.length);
    await say(0); skew += 9000; await say(300, undefined, { stale: true });
    ok('the player thinks it is live but shows an old picture: sent to live', cmds.length === 2, cmds.length);
    skew += 9000; await say(300, undefined, { stale: true }); var src0 = ifr.src; skew += 9000;
    ok('...tried twice', cmds.length === 3, cmds.length);
    window.dispatchEvent(new MessageEvent('message', { origin: 'https://evil.example', source: ifr.contentWindow, data: '{"event":"infoDelivery","info":{"progressState":{"current":1,"seekableEnd":99999}}}' })); await W(60);
    ok('another site\'s message is ignored', cmds.length === 3, cmds.length);
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  Date.now = realNow;
  return out;
})()
