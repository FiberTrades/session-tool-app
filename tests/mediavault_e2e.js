// The Media Vault is Nestor's alone (29 Dec 2026: "can you hide the media vault for all users apart from me").
// Run: python tests/browser_test.py tests/mediavault_e2e.js   (E2E_MOBILE=375x812, E2E_LANG=es)
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got }); };
  try {
    for (var i = 0; i < 200 && !(window.STSCHOOL && window.__stAcademyHub); i++) await W(100);
    await W(1000);
    document.querySelectorAll('.tabs .tab').forEach(function (t) { t.style.display = ''; });
    var tab = document.querySelector('.tab[data-page="vault"]'), card = document.querySelector('.vault-hub-card[data-hub="media"]'), ac = document.getElementById('vault-hub-academy'), hub = document.getElementById('vault-hub'), lib = document.getElementById('vault-library');
    // signed in through the app's own sign-in event: the box asks the app who is there
    var SB = window.__stSB, SES = null; SB.auth.getSession = function () { return Promise.resolve({ data: { session: SES }, error: null }); }; SB.auth.getUser = function () { return Promise.resolve({ data: { user: SES && SES.user }, error: null }); };
    var who1 = async function (email) { SES = email ? { access_token: 'test', token_type: 'bearer', user: { id: '33333333-3333-4333-8333-333333333333', email: email, user_metadata: { full_name: 'T' }, app_metadata: {} } } : null;
      if (email) { try { await Promise.race([SB.auth._notifyAllSubscribers('SIGNED_IN', SES), W(6000)]); } catch (e) {} } await W(1200); };
    var go = async function (email) { await who1(email); tab.click(); await W(500); };
    var words = function () { return document.getElementById('page-vault').innerText; };
    for (var m of ['', 'member@example.com', 'mentor@example.com']) {
      await go(m); var who = m || 'signed out';
      ok(who + ': signed in as them', !m || String((window.currentUser || {}).email) === m, (window.currentUser || {}).email);
      ok(who + ': no Media Vault box, no word of it', card.getBoundingClientRect().width === 0 && !/Media Vault|Videoteca|Coming soon|Pr[oó]ximamente/i.test(words()), words().slice(0, 200));
      var a = ac.getBoundingClientRect(), h = hub.getBoundingClientRect();
      ok(who + ': the Academy box takes the whole row', a.width > 0 && Math.abs(a.width - h.width) < 2, [a.width, h.width]);
    }
    card.click(); await W(200);
    ok('a click sent to the hidden box opens nothing', lib.getBoundingClientRect().height === 0 && hub.getBoundingClientRect().height > 0);
    ac.click(); await W(900);
    ok('the member\'s Academy still opens', document.getElementById('vault-academy').getBoundingClientRect().height > 100);
    document.getElementById('vault-back').click(); await W(300);
    ok('...and Back returns to its one box', ac.getBoundingClientRect().width > 0 && card.getBoundingClientRect().width === 0);
    await go('be.o2@hotmail.com');
    ok('Nestor: his Media Vault box is there, beside the Academy', card.getBoundingClientRect().width > 100 && !card.classList.contains('soon') && ac.getBoundingClientRect().width > 100, card.className);
    card.click(); await W(400);
    ok('...and opens', lib.getBoundingClientRect().height > 100 && lib.querySelectorAll('.vault-card').length > 5);
    await who1('member@example.com');
    window.__stAcademyHub(); await W(200);
    ok('another account signed in while it was open: it closes', lib.getBoundingClientRect().height === 0 && card.getBoundingClientRect().width === 0);
  } catch (e) { out.push({ name: 'the test ran', ok: false, got: String(e && e.stack || e) }); }
  return JSON.stringify(out);
})()
