// End-to-end test (Nestor, 22 Dec 2026, a greeting reading "I appreciate the detailed brief, but I need to flag a mismatch...": "what is this?").
// The AI's comments about the request are never shown or kept, and the prop firm note is sent only with a line that carries it.
// Run: python tests/browser_test.py tests/greetmeta_e2e.js
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 100 && !(window.STAI && window.STAI.enhanceGreeting && window.__stPropEvents); i++) await W(100);
    await W(500);
    window.__stBankHolidays.shut = function () { return null; }; window.getCalendarContext = function () { return null; };   // on Christmas and New Year's Day the greeting is never sent to the AI (25 Dec 2026): a normal day here
    var BAD = 'I appreciate the detailed brief, but I need to flag a mismatch: the line you\'ve given me ("Morning. You won by waiting.") does not mention a prop firm phase.\n\nPer my instructions, I';
    var reply = BAD, sent = [], rf = window.fetch;
    window.fetch = function (u, o) {
      if (String(u).indexOf('/functions/v1/st-assistant') >= 0) { sent.push(String(o && o.body)); return Promise.resolve(new Response(JSON.stringify({ reply: reply }), { status: 200, headers: { 'Content-Type': 'application/json' } })); }
      return rf.apply(this, arguments);
    };
    window.__stGreetSyncReady = true; window.__stGreetOnScreen = function () { return true; };
    var ev = [], line = 'You passed your TTT 10K Challenge on Mon, 21 Dec, in 20 days (9 trading days). Next step: the Verification.';
    window.__stPropEvents = function () { return ev; }; window.__stPropEventLine = function () { return ev.length ? line : ''; };
    var wipe = function () { data._greetSync = {}; Object.keys(localStorage).forEach(function (k) { if (/^st_ai_greet/.test(k)) localStorage.removeItem(k); }); };
    var n = 0, go = async function (seed, keep) {
      if (!keep) wipe();
      var el = document.createElement('div'); el.textContent = seed; el.__greetSeed = seed; el.__greetSit = 'test' + (++n); document.body.appendChild(el);
      sent = []; window.STAI.enhanceGreeting(el, 'bias');
      for (var k = 0; k < 40 && (!sent.length || /Thinking/.test(el.textContent)); k++) await W(50);
      await W(200); var t = el.textContent; el.remove(); return t;
    };
    var kept = function () { return JSON.stringify(data._greetSync || {}); };
    var S = 'Morning, Nestor. You won by waiting. Wait again.';
    ev = [{ kind: 'passed' }];
    var t = await go(S);
    ok('the request reached the stand-in', sent.length === 1, sent.length);
    ok('a line without the pass: no prop firm note', sent[0] && !/prop firm phase/.test(sent[0]));
    ok('the AI\'s comment is not shown, the app\'s own line is', t === S, t);
    ok('...nor kept for later', !/mismatch/.test(kept()), kept().slice(0, 200));
    reply = 'Morning, Nestor. You passed the TTT 10K. Verification is next.';
    t = await go('Morning, Nestor. ' + line);
    ok('a line with the pass: the note goes with it', sent[0] && /prop firm phase/.test(sent[0]));
    ok('...and a good rewrite is shown', t === reply, t);
    reply = 'x '.repeat(400); t = await go(S); ok('a reply far longer than the line is refused', t === S, t.slice(0, 80));
    // one already kept today, on this or another device, is dropped
    reply = 'Morning, Nestor. Waiting won it. Do it again.';
    wipe(); data._greetSync = { 'bias|en': { day: todayKey(), sig: 'x', text: BAD } };
    t = await go(S, true); ok('a bad one already kept is dropped and written again', t === reply && !/mismatch/.test(kept()), t);
    var good = ['Good line. The line between patience and fear is thin; hold it.', 'Three losses, Nestor. Own them, then follow your rules.', 'You need to wait for the level. Your brief window opens at 08:00.', 'Buenos días, Nestor. La línea entre paciencia y miedo es fina.', 'Two wins down. Draw the line, protect the week.', 'Rough Monday, Nestor. Time to rewrite the week, one clean trade at a time.'];
    for (var g = 0; g < good.length; g++) { reply = good[g]; t = await go(S); ok('real greeting ' + (g + 1) + ' still shown', t === reply, t); }
    var bad = ["Here's the rewritten line: patience wins.", 'The line is about patience, which is what I should rewrite.', 'La línea que me has dado no menciona una cuenta.', 'Following your instructions, patience wins.'];
    for (var b = 0; b < bad.length; b++) { reply = bad[b]; t = await go(S); ok('comment ' + (b + 1) + ' refused', t === S, t); }
  } catch (e) { out.push({ name: 'ran to the end', ok: false, got: String(e && e.stack || e) }); }
  return out;
})()
