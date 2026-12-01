(async function () {
  // Community (30 Nov 2026): "Troy is typing..." shows just above the message box while someone types in the channel you are
  // looking at (Nestor: "when a user is writing can we see something in here that tells us that?"). Same in-memory database
  // as community_roles_e2e.js. Run: python tests/browser_test.py tests/community_typing_e2e.js
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 200 && !(window.STCommunity && document.readyState === 'complete'); i++) await W(100);
    await W(5000);
    var css = document.createElement('style');
    css.textContent = '#st-nudge, .st-nudge, .st-tour-ov, .modal-bg, .st-welcome, .stc-gate, #lp-front, #st-demo-bar, #onboarding-modal-bg, [class^="st-tour"] { display: none !important; }';
    document.head.appendChild(css);
    var ADMIN = 'ccaf6a5e-69ed-443c-8d92-bc7fdd464f49', TROY = '22222222-2222-4222-8222-222222222222', JAMES = '33333333-3333-4333-8333-333333333333';
    window.currentUser = { id: ADMIN, email: 'be.o2@hotmail.com', user_metadata: { full_name: 'Nestor' } };
    try { Object.defineProperty(window.STCloud, 'userId', { value: ADMIN, configurable: true, writable: true }); } catch (e) {}
    var now = Date.now();
    var R = function (id, name, color, position, mod) { return { id: id, name: name, color: color, position: position, is_mod: !!mod, created_at: new Date(now).toISOString() }; };
    var DB = {
      channels: [{ id: 'ch-chat', slug: 'session-chat', name: '💬 session-chat', access_policy: 'mentorship,bundle,trial', post_policy: 'mentorship,bundle,trial', required_role: null, category_id: null, position: 1 }],
      channel_messages: [{ id: 'm1', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: 'hello', created_at: new Date(now - 7200000).toISOString() }],
      channel_reactions: [],
      roles: [R('r-pro', 'Journal Pro', '#5ca413', 0), R('r-trial', 'Free Trial 👽', '#8b939d', 2), R('r-grad', 'Academy Graduate 🎗', '#e1ff00', 4), R('r-ment', 'Mentorship 💎', '#474df5', 4),
              R('r-admin', 'Admin', '#ffffff', 5, true), R('r-exp', 'Experienced Member 🎓', '#ff4d97', 5), R('r-x1', 'Scalper ⚡', '#22aaff', 6), R('r-x2', 'Swing 🐂', '#ffaa22', 7)],
      member_roles: [{ user_id: ADMIN, role_id: 'r-admin' }, { user_id: TROY, role_id: 'r-pro' }, { user_id: JAMES, role_id: 'r-trial' }]
    };
    // what st_members() returns now: paid and comp members, and a member whose trial is running
    var MEMBERS = [{ id: ADMIN, name: 'Nestor', avatar: '', plan: 'comp', paid: true, is_admin: true }, { id: TROY, name: 'Troy', avatar: '', plan: 'comp', paid: true, is_admin: false },
                   { id: JAMES, name: 'JamesStrategy', avatar: '', plan: null, paid: false, is_admin: false }];
    function run(st) {
      var t = st.table, f = st.filters, rows = DB[t] || [];
      var match = function (r) { return f.every(function (x) { return x[2] === 'in' ? x[1].indexOf(r[x[0]]) > -1 : String(r[x[0]]) === String(x[1]); }); };
      if (st.op === 'insert') { var p = Array.isArray(st.payload) ? st.payload : [st.payload]; p.forEach(function (x) { (DB[t] = DB[t] || []).push(Object.assign({ id: 'n' + Math.random(), created_at: new Date().toISOString() }, x)); }); return { data: st.selectAfter ? p : null, error: null, status: 201 }; }
      if (st.op === 'delete') { DB[t] = rows.filter(function (r) { return !match(r); }); return { data: null, error: null, status: 204 }; }
      if (st.op === 'update' || st.op === 'upsert') return { data: null, error: null };
      var res = rows.filter(match);
      if (st.single) return { data: res[0] || null, error: null };
      return { data: res, error: null, count: res.length };
    }
    function Q(table) {
      var st = { table: table, filters: [], op: 'select' }, b = {};
      ['select', 'order', 'limit', 'range', 'gte', 'lte', 'lt', 'gt', 'is', 'ilike', 'like', 'or', 'not', 'neq', 'contains', 'filter', 'match', 'textSearch', 'abortSignal', 'returns', 'csv'].forEach(function (k) { b[k] = function () { if (k === 'select' && st.op !== 'select') st.selectAfter = true; return b; }; });
      b.eq = function (k, v) { st.filters.push([k, v]); return b; };
      b['in'] = function (k, v) { st.filters.push([k, v, 'in']); return b; };
      b.maybeSingle = b.single = function () { st.single = true; return b; };
      b.insert = function (p) { st.op = 'insert'; st.payload = p; return b; };
      b.update = function (p) { st.op = 'update'; st.payload = p; return b; };
      b.upsert = function (p) { st.op = 'upsert'; st.payload = p; return b; };
      b['delete'] = function () { st.op = 'delete'; return b; };
      b.then = function (res, rej) { return Promise.resolve().then(function () { return run(st); }).then(res, rej); };
      b['catch'] = function (fn) { return b.then(null, fn); };
      return b;
    }
    var C = window.__stSB;
    C.from = function (t) { return Q(t); };
    C.rpc = function (fn) { var d = fn === 'st_admin_ids' ? [{ id: ADMIN }] : fn === 'st_members' ? MEMBERS : null; var p = Promise.resolve({ data: d, error: null }); p.then = p.then.bind(p); return p; };
    var fakeChan = function () { var ch = { on: function () { return ch; }, subscribe: function (cb) { try { cb && cb('SUBSCRIBED'); } catch (e) {} return ch; }, unsubscribe: function () {}, send: function () { return Promise.resolve(); }, track: function () { return Promise.resolve(); }, presenceState: function () { return {}; } }; return ch; };
    var CH = [], SENT = [];
    var fakeChan = function (name) { var ch = { name: name, hs: [], on: function (kind, f, fn) { ch.hs.push({ kind: kind, f: f, fn: fn }); return ch; }, subscribe: function (cb) { try { cb && cb('SUBSCRIBED'); } catch (e) {} return ch; }, unsubscribe: function () {}, send: function (m) { SENT.push(m); return Promise.resolve(); }, track: function () { return Promise.resolve(); }, presenceState: function () { return {}; } }; CH.push(ch); return ch; };
    C.channel = fakeChan; C.removeChannel = function () { return Promise.resolve(); };
    var SESSION = { access_token: 'test', token_type: 'bearer', user: { id: ADMIN, email: 'be.o2@hotmail.com', user_metadata: { full_name: 'Nestor' } }, app_metadata: {} };
    C.auth.getSession = function () { return Promise.resolve({ data: { session: SESSION }, error: null }); };
    C.auth.getUser = function () { return Promise.resolve({ data: { user: SESSION.user }, error: null }); };
    try { await C.auth._notifyAllSubscribers('SIGNED_IN', SESSION); } catch (e) {}
    await W(2500);
    var tab = document.querySelector('.tab[data-page="community"]'); if (tab) tab.click(); await W(3000);
    var last = function (pfx) { for (var i = CH.length - 1; i >= 0; i--) if (CH[i].name.indexOf(pfx) === 0) return CH[i]; return null; };
    var hand = function (ch, ev) { var h = ch && ch.hs.filter(function (x) { return x.f && x.f.event === ev; })[0]; return h && h.fn; };
    for (var k = 0; k < 30 && !(last('community-presence') && last('chan:ch-chat')); k++) await W(300);
    var pres = last('community-presence'), typ = hand(pres, 'typing'), ins = hand(last('chan:ch-chat'), 'INSERT');
    ok('the chat and the typing signal are wired', !!typ && !!ins, CH.map(function (c) { return c.name; }));
    var line = function () { var e = document.getElementById('dcx-typing'); return e ? e.innerText.trim() : null; };
    ok('nobody typing: no line', line() === '', line());
    typ({ payload: { id: TROY, ch: 'ch-chat', name: 'Troy' } }); await W(150);
    ok('Troy types here: "Troy is typing..." shows', /^Troy is typing$/.test(line()), line());
    ok('the moving dots come after the words', (function(){ var o=document.querySelector('#dcx-typing > span'); return !!(o && o.lastElementChild && o.lastElementChild.classList.contains('dcx-tdots')); })());
    var sp = document.querySelector('#dcx-typing > span'), comp = document.querySelector('#dcx-root .dcx-composer');
    var sr = sp && sp.getBoundingClientRect(), cr = comp && comp.getBoundingClientRect();
    ok('sitting just above the message box', !!sr && sr.bottom <= cr.top && cr.top - sr.bottom < 8 && sr.height > 10, sr && [sr.top, sr.bottom, cr.top]);
    ok('on the chat\'s own background, so it reads cleanly', !!sp && getComputedStyle(sp).backgroundColor === getComputedStyle(document.querySelector('#dcx-root .dcx-main')).backgroundColor, sp && getComputedStyle(sp).backgroundColor);
    typ({ payload: { id: JAMES, ch: 'ch-chat', name: 'JamesStrategy' } }); await W(150);
    ok('two at once: both named', /^Troy and JamesStrategy are typing$/.test(line()), line());
    ins({ new: { id: 'm-new', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: 'yep', created_at: new Date().toISOString() } }); await W(200);
    ok('Troy\'s message lands: he is off the line', /^JamesStrategy is typing$/.test(line()), line());
    typ({ payload: { id: TROY, ch: 'ch-elsewhere', name: 'Troy' } }); await W(150);
    ok('typing in another channel does not show here', /^JamesStrategy is typing$/.test(line()), line());
    typ({ payload: { id: TROY, name: 'Troy' } }); await W(150);
    ok('an app from before the update (no channel sent): still shown', /Troy/.test(line()), line());
    await W(5600);
    ok('stops typing: the line goes after 5 seconds', line() === '', line());
    typ({ payload: { id: ADMIN, ch: 'ch-chat', name: 'Nestor' } }); await W(150);
    ok('never shows yourself', line() === '', line());
    var ta = document.getElementById('dcx-input'); ta.focus(); ta.value = 'h'; ta.dispatchEvent(new Event('input', { bubbles: true })); await W(100);
    var s = SENT.filter(function (m) { return m && m.event === 'typing'; }).pop();
    ok('your own typing says which channel', !!s && s.payload.id === ADMIN && s.payload.ch === 'ch-chat' && !!s.payload.name, s);
    ta.value = '';
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
