(async function () {
  // Bloomberg TV (30 Nov 2026: "muting itself from time to time"): when YouTube's live player comes back muted on its own (a stream
  // hiccup restarts it with the embed's mute=1), the app puts the sound back and keeps the trader's choice; a mute done in the player
  // itself (focus inside it) is still the trader's and is kept. Fakes the player's infoDelivery messages.
  // Run: python tests/browser_test.py tests/bb_selfmute_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (n, c, g) { out.push({ name: n, ok: !!c, got: g === undefined ? null : g }); };
  try {
    for (var i = 0; i < 200 && document.readyState !== 'complete'; i++) await W(100);
    await W(3000);
    var say = function (muted) { window.dispatchEvent(new MessageEvent('message', { origin: 'https://www.youtube-nocookie.com', data: JSON.stringify({ event: 'infoDelivery', info: { muted: muted } }) })); };
    var snd = function () { return !!(data.settings && data.settings.bloombergSound); };
    if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
    say(false); await W(50);
    ok('sound turned on in the player: remembered', snd(), snd());
    say(true); await W(50);
    ok('the player mutes itself: the choice is kept (sound on)', snd(), snd());
    ok('...and the app noticed and put the sound back', (window.__bbSelfMutes || 0) >= 1, window.__bbSelfMutes);
    var ifr = document.querySelector('.bloomberg-floater iframe');
    ok('the player is there', !!ifr);
    var fl = document.querySelector('.bloomberg-floater'); fl.hidden = false; var n0 = window.__bbSelfMutes; ifr.setAttribute('tabindex', '0'); ifr.focus(); await W(50);
    ok('focus is in the player', document.activeElement === ifr, document.activeElement && document.activeElement.tagName);
    say(true); await W(50);
    ok('the trader mutes it in the player (focus inside): saved as sound off', !snd() && window.__bbSelfMutes === n0, [snd(), window.__bbSelfMutes, n0]);
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
