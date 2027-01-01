// Two-step sign-in (1 Jan 2027). The app's own supabase-js runs; only the server's answers are stand-ins (window.fetch), so nothing live is touched.
// Run: python tests/browser_test.py tests/twostep_e2e.js   (E2E_MOBILE=375x812, E2E_LANG=es, E2E_STEP... see window.__tsStop)
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); }, $ = function (id) { return document.getElementById(id); };
  var out = [], ok = function (n, c, got) { out.push({ name: n, ok: !!c, got: got === undefined ? null : got }); };
  var until = async function (f, ms) { for (var t = 0; t < (ms || 6000); t += 50) { try { if (f()) return true; } catch (e) {} await W(50); } return false; };
  try {
    await until(function () { return window.__stSB && $('stc-g-code') && $('stc-mfa'); }, 20000); await W(1200);
    var sb = window.__stSB, es = document.documentElement.lang === 'es', uid = '00000000-0000-0000-0000-0000000000b2', real = window.fetch;
    var S = { factors: [], aal: 'aal1', rec: null, log: [], n: 0 };
    var b64 = function (o) { return btoa(JSON.stringify(o)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); };
    var user = function () { var u = { id: uid, aud: 'authenticated', role: 'authenticated', email: 'two@example.com', created_at: new Date().toISOString(), app_metadata: {}, user_metadata: {}, identities: [{}] }; if (S.factors.length) u.factors = JSON.parse(JSON.stringify(S.factors)); return u; };
    var sess = function () { var e = Math.floor(Date.now() / 1000) + 3600; return { access_token: b64({ alg: 'HS256', typ: 'JWT' }) + '.' + b64({ sub: uid, role: 'authenticated', aal: S.aal, exp: e, n: ++S.n }) + '.c2ln', token_type: 'bearer', expires_in: 3600, expires_at: e, refresh_token: 'r' + S.n, user: user() }; };
    var J = function (o, st) { return Promise.resolve(new Response(JSON.stringify(o), { status: st || 200, headers: { 'Content-Type': 'application/json', 'x-supabase-api-version': '2024-01-01' } })); };
    window.fetch = function (u, o) {
      var url = String(u && u.url || u), m = ((o && o.method) || 'GET').toUpperCase(), b = {}; if (url.indexOf('figozyxoyobixadhqewr') < 0) return real.apply(this, arguments);
      try { b = JSON.parse((o && o.body) || '{}'); } catch (e) {} var p = url.split('.co')[1]; S.log.push(m + ' ' + p.split('?')[0]);
      if (/^\/auth\/v1\/token\?grant_type=password/.test(p)) { if (b.password !== 'right-pass') return J({ code: 'invalid_credentials', message: 'Invalid login credentials' }, 400); S.aal = 'aal1'; return J(sess()); }
      if (/^\/auth\/v1\/token/.test(p)) { if (!S.factors.length) S.aal = 'aal1'; return J(sess()); }
      if (/^\/auth\/v1\/user/.test(p)) return J(user());
      if (p === '/auth/v1/factors') { S.pend = { id: 'f1', factor_type: 'totp', status: 'unverified', friendly_name: b.friendly_name }; return J({ id: 'f1', type: 'totp', friendly_name: b.friendly_name, totp: { qr_code: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9"><path d="M0 0h3v3H0zM6 0h3v3H6zM0 6h3v3H0zM4 4h2v2H4z"/></svg>', secret: 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP', uri: 'otpauth://totp/Session%20Terminal:two@example.com?secret=JBSWY3DP&issuer=Session%20Terminal' } }); }
      if (/challenge$/.test(p)) return J({ id: 'c1', type: 'totp', expires_at: Math.floor(Date.now() / 1000) + 300 });
      if (/verify$/.test(p)) { if (b.code !== '246810') return J({ code: 'mfa_verification_failed', message: 'Invalid TOTP code entered' }, 422); S.aal = 'aal2'; S.factors = [{ id: 'f1', factor_type: 'totp', status: 'verified' }]; return J(sess()); }
      if (m === 'DELETE' && /factors\/f1$/.test(p)) { S.factors = []; return J({ id: 'f1' }); }
      if (/^\/auth\/v1\/logout/.test(p)) return J({}, 200);
      if (S.factors.length && S.aal !== 'aal2' && !/st_mfa_recover/.test(p) && /^\/rest/.test(p)) { S.refused = (S.refused || 0) + 1; return J({ code: 'PT403', message: 'mfa_required' }, 403); }
      if (/st_mfa_new_recovery/.test(p)) { S.rec = 'A1B2C-D3E4F-A1B2C-D3E4F'; return J(S.rec); }
      if (/st_mfa_recover/.test(p)) { var y = S.rec && String(b.p_code).replace(/-/g, '').toUpperCase() === S.rec.replace(/-/g, ''); if (y) { S.rec = null; S.factors = []; } return J(!!y); }
      if (/\/profiles\?/.test(p)) return J({ id: uid, is_paid: true, plan: 'comp', created_at: new Date().toISOString(), sync_token: 'x' });
      return J([]);
    };
    var reloads = 0, rt = []; window.__stMfaReload = function () { reloads++; }; var ra = sb.realtime.setAuth.bind(sb.realtime); sb.realtime.setAuth = function (k) { var a = null; try { a = JSON.parse(atob(k.split('.')[1])).aal; } catch (e) {} rt.push(a); return ra(k); };
    var gate = $('stc-g-main').closest('.stc-gate'); gate.style.removeProperty('display');   // the runner hides it for every other test
    var open = function () { return gate.classList.contains('open'); }, shown = function (id) { var e = $(id); return !!(e && e.offsetParent); };
    var login = function (pw) { if (!$('stc-g-login').classList.contains('active')) $('stc-g-login').click(); $('stc-g-email').value = 'two@example.com'; $('stc-g-pass').value = pw; $('stc-g-login').click(); };
    var type = function (id, v) { var e = $(id); e.value = v; e.dispatchEvent(new Event('input', { bubbles: true })); };
    ok('signed out: the sign-in screen, no code asked', open() && shown('stc-g-email') && !shown('stc-g-code'));
    login('right-pass'); ok('two-step off: the password alone signs in, as before', await until(function () { return !open() && window.currentUser && window.currentUser.id === uid; }), [open(), $('stc-g-msg').textContent]);
    // turning it on
    await W(800); $('settings-gear').click(); await W(500); var pn = document.querySelector('.settings-nav-item[data-section="profile"]'); if (pn) pn.click(); await W(300);
    document.querySelectorAll('.modal-bg.open').forEach(function (m) { if (m.id !== 'settings-modal-bg') m.classList.remove('open'); });
    ok('Settings > Profile offers it', shown('stc-mfa-on') && $('stc-mfa').textContent.indexOf(es ? 'Verificación en dos pasos' : 'Two-step sign-in') === 0, $('stc-mfa').textContent);
    $('stc-mfa-on').click(); ok('Turn on: the first step opens in the page', await until(function () { return shown('stc-mfa-code'); }));
    var coarse = matchMedia('(pointer: coarse)').matches; $('stc-mfa').scrollIntoView({ block: 'center' }); await W(200);
    if (coarse) ok('on a phone: a button to the authenticator app, and the key to copy', shown('stc-mfa-app') && /^otpauth:/.test($('stc-mfa-app').getAttribute('href')) && !$('stc-mfa-qr') && shown('stc-mfa-key'));
    else ok('on a PC: the QR code is drawn, and the key to copy', shown('stc-mfa-qr') && $('stc-mfa-qr').complete && $('stc-mfa-qr').naturalWidth > 0 && shown('stc-mfa-key'), $('stc-mfa-qr') && $('stc-mfa-qr').src.slice(0, 60));
    var box = $('stc-mfa').getBoundingClientRect(), wide = [].filter.call($('stc-mfa').querySelectorAll('*'), function (e) { return e.getBoundingClientRect().right > Math.min(innerWidth, box.right) + 1; });
    ok('nothing sticks out', !wide.length, wide.map(function (e) { return e.id || e.tagName; }));
    if (window.__tsStop === 'setup') return JSON.stringify(out);
    $('stc-mfa-code').value = '111111'; $('stc-mfa-ok').click(); await until(function () { return /30/.test($('stc-mfa-msg').textContent); });
    ok('a wrong code says so and nothing is turned on', /30/.test($('stc-mfa-msg').textContent) && !S.factors.length, $('stc-mfa-msg').textContent);
    $('stc-mfa-code').value = '246 810'; $('stc-mfa-ok').click(); ok('the right code: the recovery code is shown', await until(function () { return shown('stc-mfa-rec'); }) && $('stc-mfa-rec').textContent === 'A1B2C-D3E4F-A1B2C-D3E4F', $('stc-mfa').textContent);
    ok('...still signed in, no sign-in screen', !open() && window.currentUser && window.currentUser.id === uid);
    ok('turning it on hands the live feed the full session, with no reload', rt[rt.length - 1] === 'aal2' && reloads === 0, [rt, reloads]);
    try { window.STCloud && document.querySelector('#settings-gear') && $('settings-gear').click(); } catch (e) {} await W(400);
    ok('opening Settings again does not lose the recovery code', shown('stc-mfa-rec')); if (window.__tsStop === 'rec') return JSON.stringify(out);
    $('stc-mfa-saved').click(); await W(100); ok('then it reads On, with Turn off and a new code', shown('stc-mfa-off') && shown('stc-mfa-new') && !$('stc-mfa-rec'));
    await sb.auth.refreshSession(); await W(300); ok('the hourly refresh asks for nothing', !open() && shown('stc-mfa-off'));
    // a session with only the password
    S.aal = 'aal1'; await sb.auth.refreshSession(); ok('a session without the code: the code screen comes up', await until(function () { return open() && shown('stc-g-code'); }) && !shown('stc-g-email'));
    type('stc-g-code', '246810'); ok('the code brings the app back', await until(function () { return !open(); }) && window.currentUser.id === uid);
    ok('...starting it again, so nothing keeps the password-only session', reloads === 1 && rt[rt.length - 1] === 'aal2', [reloads, rt]);
    // sign in from the start
    window.__userInitiatedSignOut = false; sessionStorage.setItem('st_sess_recover', '9'); sessionStorage.setItem('st_sess_recover_t', String(Date.now())); await sb.auth.signOut({ scope: 'local' });
    ok('signed out: email and password again', await until(function () { return open() && shown('stc-g-email'); }));
    S.log = []; S.refused = 0; login('wrong'); await W(500); ok('a wrong password never reaches the code', shown('stc-g-email') && !shown('stc-g-code'));
    login('right-pass'); ok('right password: the code is asked', await until(function () { return shown('stc-g-code'); })); await W(700);
    ok('...and nobody is signed in yet', open() && !window.currentUser && !S.log.some(function (l) { return /profiles|journals/.test(l); }), [!!window.currentUser, S.log]);
    if (window.__tsStop === 'gate') return JSON.stringify(out);
    type('stc-g-code', '111111'); ok('a wrong code is refused', await until(function () { return /30/.test($('stc-g-mmsg').textContent); }) && open() && !window.currentUser, $('stc-g-mmsg').textContent);
    $('stc-g-mlost').click(); await W(50); ok('lost phone: asks for the recovery code', /XXXXX/.test($('stc-g-code').placeholder) && $('stc-g-code').maxLength === 24);
    type('stc-g-code', '00000-00000-00000-00000'); $('stc-g-mgo').click(); await until(function () { return $('stc-g-mmsg').classList.contains('err'); }); ok('a wrong recovery code is refused', open() && S.factors.length === 1, $('stc-g-mmsg').textContent);
    type('stc-g-code', 'a1b2c-d3e4f-a1b2c-d3e4f'); $('stc-g-mgo').click(); ok('the right one signs in and turns two-step off', await until(function () { return !open() && window.currentUser; }) && S.factors.length === 0, $('stc-g-mmsg').textContent);
    await W(300); ok('...and Settings offers it again', !!$('stc-mfa-on'), $('stc-mfa').textContent);
    // password reset with two-step on
    S.factors = [{ id: 'f1', factor_type: 'totp', status: 'verified' }]; S.aal = 'aal1'; await sb.auth.refreshSession(); await until(function () { return shown('stc-g-code'); });
    ok('the screen starts on the app code, empty', $('stc-g-code').value === '' && !/XXXXX/.test($('stc-g-code').placeholder));
    type('stc-g-code', '246810'); await until(function () { return !open(); });
    $('stc-mfa-off').click(); await W(50); ok('Turn off asks once more', S.factors.length === 1 && /\?/.test($('stc-mfa-off').textContent)); $('stc-mfa-off').click();
    ok('...then it is off', await until(function () { return S.factors.length === 0 && $('stc-mfa-on'); }), $('stc-mfa').textContent);
    ok('still signed in', !open() && !!window.currentUser);
  } catch (e) { ok('the test ran to the end', false, String(e && e.stack || e)); }
  return JSON.stringify(out);
})()
