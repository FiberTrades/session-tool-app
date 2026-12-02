(async function () {
  // The dimmed blur behind a pop-up message never stays on its own (Nestor, 2 Dec 2026: after a lost trade's message and its nudge were
  // closed, the app stayed blurred with nothing to close). The blur's "show" was added a frame after the message opened; a window in the
  // background waits for that frame, so a quick "it worked" message in between (which clears the blur) was undone once the frame came.
  // Run: python tests/browser_test.py tests/rule_backdrop_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 200 && !document.getElementById('toast'); i++) await W(100);
    await W(800);
    var toast = document.getElementById('toast'), bd = document.getElementById('rule-backdrop');
    if (!bd) { bd = document.createElement('div'); bd.id = 'rule-backdrop'; document.body.appendChild(bd); }
    var cs = function () { var c = getComputedStyle(bd); return [c.opacity, c.pointerEvents]; };
    var blocks = function () { var e = document.elementFromPoint(innerWidth / 2, innerHeight / 2); return e === bd; };
    // a message with its Close button: the blur under it, as before
    toast.classList.remove('toast-autofade'); toast.innerHTML = '<span class="toast-msg">Lost</span><div class="toast-btns"><button type="button" id="toast-dismiss-btn">Close</button></div>';
    toast.classList.add('show', 'with-action', 'toast-rule'); bd.classList.add('show'); await W(400);
    ok('a message with Close: the page behind is dimmed and blurred', cs()[0] === '1' && cs()[1] === 'auto', cs());
    // the stuck state: the blur's show left on, the message gone
    toast.classList.remove('show', 'with-action'); toast.innerHTML = ''; bd.classList.add('show'); await W(400);
    ok('the message gone but the blur\'s show left on: nothing dimmed, nothing blocked', cs()[0] === '0' && cs()[1] === 'none' && !blocks(), [cs(), blocks()]);
    // a light "it worked" message (no Close, fades by itself) with the blur's show left on: the page still usable
    toast.innerHTML = '<span class="toast-msg">Saved</span>'; toast.classList.add('show', 'toast-rule'); await W(400);
    ok('a light message that fades by itself: no blur under it', cs()[0] === '0' && cs()[1] === 'none' && !blocks(), [cs(), blocks()]);
    toast.classList.remove('show', 'toast-rule'); toast.innerHTML = ''; bd.classList.remove('show');
    var src = Array.prototype.map.call(document.scripts, function (s) { return s.textContent; }).join('\n');
    ok('the blur is only switched on, a frame late, while its message with Close is still showing', /requestAnimationFrame\(\(\) => \{ if \(toast\.classList\.contains\('show'\) && toast\.classList\.contains\('with-action'\)\) backdrop\.classList\.add\('show'\)/.test(src));
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
