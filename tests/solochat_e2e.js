// End-to-end test: the chat when Live Charts' window has become the app itself (?livecharts=1, after the app window was closed). Nestor,
// 28 Dec 2026, of its empty panel: "i wasnt in community tab and this was never a problem before, fix this". Its place for the chat was
// only given while the Live Charts TAB was the open one, and that window has no tabs. Run through python tests/solochat_run.py.
// Run through python tests/popchat_run.py (a stand-in EA through a local relay; it sizes the pop-up and takes the screenshots).
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var results = [];
  function check(name, cond, got) { results.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); }
  try {
    for (var i0 = 0; i0 < 200 && !(window.__stPractice && window.__stLC && window.__stLiveLine && window.__stSB && window.STCommunity); i0++) await W(100);
    await W(800);
    try { Object.defineProperty(document, 'hidden', { configurable: true, get: function () { return false; } }); } catch (e) {}
    var errs = []; window.addEventListener('error', function (e) { errs.push(String(e.message)); });
    var P = window.__stPractice, LC = window.__stLC, T0 = Date.UTC(2026, 9, 14, 8, 30) / 1000;
    P._lvClock(T0 * 1000 - Date.now());
    window.isSessionLive = function () { return true; };
    window.__stPlatOff = false; window.__stLcForce = true; await W(1200);
    window.STCloud.syncToken = '__TOK__'; window.__stRelayURL = '__RELAY__';
    var ADMIN = 'ccaf6a5e-69ed-443c-8d92-bc7fdd464f49', TROY = '22222222-2222-4222-8222-222222222222', now = Date.now();
    window.currentUser = { id: ADMIN, email: 'be.o2@hotmail.com', user_metadata: { full_name: 'Nestor' } };
    try { Object.defineProperty(window.STCloud, 'userId', { value: ADMIN, configurable: true, writable: true }); } catch (e) {}
    var DB = {
      categories: [{ id: 'cat1', name: 'Trading', position: 0 }],
      channels: [{ id: 'ch-chat', slug: 'session-chat', name: '💬 session-chat', topic: 'Live during the session', access_policy: 'mentorship,bundle,trial', post_policy: 'mentorship,bundle,trial', required_role: null, category_id: 'cat1', position: 1 },
                 { id: 'ch-gen', slug: 'general', name: '👋 general', topic: '', access_policy: 'mentorship,bundle,trial', post_policy: 'mentorship,bundle,trial', required_role: null, category_id: 'cat1', position: 2 }],
      channel_messages: Array.apply(null, Array(40)).map(function (x, i) { return { id: 'f' + i, channel_id: 'ch-chat', sender_id: i % 3 ? TROY : ADMIN, sender_name: i % 3 ? 'Troy' : 'Nestor', body: ['Asia range marked', 'Spread is fine now', 'Patience, no setup yet', 'News at 13:30, careful', 'London open, EUR/USD sweeping the Asia low'][i % 5], created_at: new Date(now - (40 - i) * 60000).toISOString() }; }),
      channel_reactions: [{ channel_id: 'ch-chat', message_id: 'f38', user_id: ADMIN, emoji: '👍' }],
      roles: [{ id: 'r-admin', name: 'Admin', color: '#ffffff', position: 5, is_mod: true }, { id: 'r-pro', name: 'Journal Pro', color: '#5ca413', position: 0 }],
      member_roles: [{ user_id: ADMIN, role_id: 'r-admin' }, { user_id: TROY, role_id: 'r-pro' }], channel_reads: [],
      dm_messages: [{ id: 'd1', sender_id: TROY, recipient_id: ADMIN, body: 'Did you take the London 50%?', created_at: new Date(now - 600000).toISOString() }, { id: 'd2', sender_id: ADMIN, recipient_id: TROY, body: 'Not yet, waiting', created_at: new Date(now - 500000).toISOString() }],
      friendships: [{ requester_id: TROY, addressee_id: ADMIN, status: 'accepted' }]
    };
    (function () { var cv = document.createElement('canvas'); cv.width = 640; cv.height = 400; var g = cv.getContext('2d'); g.fillStyle = '#123456'; g.fillRect(0, 0, 640, 400); g.fillStyle = '#fc52ab'; g.fillRect(40, 40, 200, 120); window.__pcPic = cv.toDataURL('image/png');
      DB.channel_messages.push({ id: 'fgif', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: '', attachment_url: 'https://media.giphy.com/media/abc/giphy.gif', attachment_type: 'image', attachment_name: 'g.gif', created_at: new Date(now - 90000).toISOString() });
      DB.channel_messages.push({ id: 'fdoc', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: '', attachment_url: 'about:blank', attachment_type: 'file', attachment_name: 'notes.pdf', created_at: new Date(now - 75000).toISOString() });
      DB.channel_messages.push({ id: 'fpic', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: '', attachment_url: window.__pcPic, attachment_type: 'image', attachment_name: 'chart.png', created_at: new Date(now - 60000).toISOString() }); })();
    var newestFirst = function () { DB.channel_messages.sort(function (a, b) { return a.created_at < b.created_at ? 1 : -1; }); }; newestFirst();
    var MEMBERS = [{ id: ADMIN, name: 'Nestor', avatar: '', plan: 'comp', paid: true, is_admin: true }, { id: TROY, name: 'Troy', avatar: '', plan: 'comp', paid: true, is_admin: false }];
    var runQ = function (st) {
      var rows = DB[st.table] || [], match = function (r) { return st.filters.every(function (x) { return x[2] === 'in' ? x[1].indexOf(r[x[0]]) > -1 : String(r[x[0]]) === String(x[1]); }); };
      if (st.op === 'insert') { var p = (Array.isArray(st.payload) ? st.payload : [st.payload]).map(function (x) { var row = Object.assign({ id: 'n' + Math.random(), created_at: new Date().toISOString() }, x); (DB[st.table] = DB[st.table] || []).push(row); return row; }); return { data: st.selectAfter ? (st.single ? p[0] : p) : null, error: null, status: 201 }; }
      if (st.op !== 'select') return { data: null, error: null };
      var res = rows.filter(function (r) { return match(r) && (!st.pairs || st.pairs.some(function (pp) { return r.sender_id === pp[0] && r.recipient_id === pp[1]; })); }); return st.single ? { data: res[0] || null, error: null } : { data: res, error: null, count: res.length };
    };
    var Q = function (table) {
      var st = { table: table, filters: [], op: 'select' }, b = {};
      ['select', 'order', 'limit', 'range', 'gte', 'lte', 'lt', 'gt', 'is', 'ilike', 'like', 'or', 'not', 'neq', 'contains', 'filter', 'match', 'textSearch', 'abortSignal', 'returns', 'csv'].forEach(function (k2) { b[k2] = function () { if (k2 === 'select' && st.op !== 'select') st.selectAfter = true; return b; }; });
      b.eq = function (a, v) { st.filters.push([a, v]); return b; }; b['in'] = function (a, v) { st.filters.push([a, v, 'in']); return b; };
      b.or = function (q) { var pr = []; String(q).replace(/and\(sender_id\.eq\.([^,]+),recipient_id\.eq\.([^)]+)\)/g, function (m, x, y) { pr.push([x, y]); }); if (pr.length) st.pairs = pr; return b; };   // a conversation's pair
      b.maybeSingle = b.single = function () { st.single = true; return b; };
      b.insert = function (p) { st.op = 'insert'; st.payload = p; return b; }; b.update = function (p) { st.op = 'update'; st.payload = p; return b; }; b.upsert = function (p) { st.op = 'upsert'; st.payload = p; return b; }; b['delete'] = function () { st.op = 'delete'; return b; };
      b.then = function (res, rej) { return Promise.resolve().then(function () { return runQ(st); }).then(res, rej); }; b['catch'] = function (fn) { return b.then(null, fn); };
      return b;
    };
    var SB = window.__stSB, from0 = SB.from.bind(SB), rpc0 = SB.rpc.bind(SB), COMM = /^(categories|channels|channel_|roles|member_roles|dm_|friend|profiles_public|community|presence|notif)/;
    SB.from = function (t) { return COMM.test(t) ? Q(t) : from0(t); };
    SB.rpc = function (fn, a) { if (fn === 'st_dm_threads') { var by = {}; DB.dm_messages.forEach(function (m) { var pp = m.sender_id === ADMIN ? m.recipient_id : (m.recipient_id === ADMIN ? m.sender_id : null); if (pp && (!by[pp] || m.created_at > by[pp].last_at)) by[pp] = { partner_id: pp, last_at: m.created_at, last_body: m.body }; }); return Promise.resolve({ data: Object.keys(by).map(function (k) { return by[k]; }), error: null }); } if (fn === 'st_admin_ids') return Promise.resolve({ data: [{ id: ADMIN }], error: null }); if (fn === 'st_members') return Promise.resolve({ data: MEMBERS, error: null }); if (fn === 'st_mark_channel_read') return Promise.resolve({ data: null, error: null }); return rpc0(fn, a); };
    var subs = [];
    var fakeChan = function () { var ch = { on: function (ev, f, cb) { if (f && f.table) subs.push({ ev: f.event, table: f.table, filter: f.filter || '', cb: cb }); return ch; }, subscribe: function (cb) { try { cb && cb('SUBSCRIBED'); } catch (e) {} return ch; }, unsubscribe: function () {}, send: function () { return Promise.resolve(); }, track: function () { return Promise.resolve(); }, presenceState: function () { return {}; } }; return ch; };
    var chan0 = SB.channel.bind(SB); SB.channel = function (name) { return /^realtime:stl-|^stl-/.test(String(name)) ? chan0(name) : fakeChan(); };
    var arrive = function (m) { DB.channel_messages.push(m); newestFirst(); subs.forEach(function (s) { if (s.table === 'channel_messages' && s.ev === 'INSERT' && (!s.filter || s.filter === 'channel_id=eq.' + m.channel_id)) { try { s.cb({ new: m }); } catch (e) {} } }); };
    var SESSION = { access_token: 'test', token_type: 'bearer', user: { id: ADMIN, email: 'be.o2@hotmail.com', user_metadata: { full_name: 'Nestor' }, app_metadata: {} } };
    SB.auth.getSession = function () { return Promise.resolve({ data: { session: SESSION }, error: null }); };
    SB.auth.getUser = function () { return Promise.resolve({ data: { user: SESSION.user }, error: null }); };
    try { await Promise.race([SB.auth._notifyAllSubscribers('SIGNED_IN', SESSION), W(8000)]); } catch (e) {}
    await W(2500);
    document.querySelectorAll('.stc-gate.open').forEach(function (e) { e.classList.remove('open'); }); document.querySelectorAll('.modal-bg.show').forEach(function (e) { e.classList.remove('show'); });
    window.STCloud.syncToken = '__TOK__'; window.__stRelayURL = '__RELAY__';
    var css0 = document.createElement('style'); css0.textContent = '#st-nudge, .st-nudge, .st-tour-ov, .st-welcome, .stc-gate, #lp-front, #st-demo-bar, #onboarding-modal-bg, [class^="st-tour"], .dcx-notif-prompt { display: none !important; }'; document.head.appendChild(css0);
    try { localStorage.setItem('st_plat', JSON.stringify({ pn: 'ch', pw: {}, bh: 150, fold: false, tab: 'pos' })); } catch (e) {}
    var acc0 = (data.accounts || [])[0] || {};
    data.accounts.push(Object.assign(JSON.parse(JSON.stringify(acc0)), { id: 'acc-plat', name: 'FTMO 70K', kind: 'challenge', status: 'active', separate: false, startingBalance: 70000, balanceAtSetup: 70000 }));
    data.mt5LoginMap = Object.assign({}, data.mt5LoginMap || {}, { '90001234': 'acc-plat' });
    for (var k = 0; k < 120 && !(P._s() && P._s().live && window.__stPlatChat && window.__stPlatChat.raw()); k++) await W(250);
    var root = function () { return document.getElementById('dcx-root'); }, raw = function () { return window.__stPlatChat.raw(); };
    if (!window.__stPlatChat.open()) window.__stPlatChat.set(true);
    check('Live Charts\' window that became the app itself: no Live Charts tab, no Community tab in it', /livecharts=1/.test(location.search) && !document.querySelector('#page-livecharts.active') && !document.querySelector('#page-community.active') && !!raw(), [location.search, !!raw()]);
    for (k = 0; k < 60 && !(root() && raw() && raw().contains(root()) && root().querySelectorAll('.dcx-msg').length >= 20); k++) await W(250);
    await W(3000);
    var n = raw() && raw().querySelector('.pl-chnote');
    check('its chat panel has the chat, no words in its place', !!(root() && raw() && raw().contains(root())) && !n, [window.__stSessChat.state(), n && n.textContent]);
    var seen = function (e) { if (!e) return false; var q = e.getBoundingClientRect(); if (q.width < 4 || q.height < 4) return false; var t = document.elementFromPoint(q.left + q.width / 2, q.top + Math.min(q.height / 2, 40)); return getComputedStyle(e).visibility === 'visible' && !!t && (t === e || e.contains(t)); };
    var ml = root() && root().querySelector('#dcx-msgs');
    check('...on screen, at its newest message', !!ml && seen(ml) && ml.scrollTop + ml.clientHeight >= ml.scrollHeight - 6, ml && [ml.scrollTop, ml.clientHeight, ml.scrollHeight, getComputedStyle(ml).visibility]);
    if (root() && raw().contains(root())) {
      var inp = root().querySelector('#dcx-input'); inp.value = 'from the charts'; inp.dispatchEvent(new Event('input', { bubbles: true })); root().querySelector('#dcx-send').click(); await W(900);
      check('...a message sent from it', DB.channel_messages.some(function (m) { return m.body === 'from the charts'; }), DB.channel_messages.length);
      var pic = root().querySelector('[data-mid="fpic"] .dcx-media'); if (pic) { pic.scrollIntoView({ block: 'center' }); pic.click(); } await W(600);
      var im = document.getElementById('dcx-img'); check('...a picture opens big over the charts', !!im && im.classList.contains('open') && seen(im), im && [im.className, getComputedStyle(im).visibility]);
      var x = document.getElementById('dcx-img-x'); if (x) x.click(); await W(400); check('...and its X closes it', !!im && !im.classList.contains('open'), im && im.className);
      var yes = 0; window.STChat.confirmDelete(function () { yes++; }); await W(300); var cf = document.getElementById('stchat-confirm');
      check('...the delete question shows there', !!cf && seen(cf), cf && getComputedStyle(cf).visibility); if (cf) cf.querySelector('#stc-cf-ok').click(); await W(200); check('...and is answered there', yes === 1 && !cf.classList.contains('open'), yes);
      var rows = root().querySelectorAll('.dcx-msg'), row = rows[rows.length - 2], st1 = document.createElement('style'); st1.textContent = '.dcx-msg.__pcfocus .dcx-actions{display:flex !important;}'; document.head.appendChild(st1);
      row.scrollIntoView({ block: 'center' }); row.classList.add('__pcfocus'); var more = row.querySelector('.dcx-more'); if (more) { more.getBoundingClientRect(); more.click(); } await W(400);
      var mn = document.getElementById('dcx-menu'); check('...a message\'s menu shows there', !!mn && mn.classList.contains('open') && seen(mn), mn && [mn.className, getComputedStyle(mn).visibility]); if (mn) mn.classList.remove('open');
      var gen = Array.prototype.filter.call(row.querySelectorAll('.dcx-actions button'), function (b) { return !/dcx-more/.test(b.className); }).map(function (b) { return b.className; });
      window.__stSessChat.min(true); await W(500); var shut = !window.__stPlatChat.open(); window.__stSessChat.min(false); await W(2200);
      check('...closed and opened again: still there, at its newest message', shut && raw().contains(root()) && ml.scrollTop + ml.clientHeight >= ml.scrollHeight - 6, [shut, ml.scrollTop, gen]);
      var am = document.querySelectorAll('body > *'), odd = Array.prototype.filter.call(am, function (e) { return e.id !== 'stpr-bg' && getComputedStyle(e).visibility === 'visible' && getComputedStyle(e).display !== 'none' && e.getBoundingClientRect().width > 4 && !/^(SCRIPT|STYLE)$/.test(e.tagName) && seen(e); }).map(function (e) { return e.id || e.className || e.tagName; });
      check('...nothing of the app shows over the charts', !odd.length, odd);
    }
    check('no script errors', !errs.length, errs.slice(0, 4));
  } catch (e) { results.push({ name: 'the test ran', ok: false, got: String(e && e.stack || e) }); }
  return JSON.stringify(results);
})()
