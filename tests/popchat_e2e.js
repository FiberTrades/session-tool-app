// End-to-end test: the Charts chat in Live Charts' own window (Nestor, 27 Oct 2026: "this is on an external window, the chat seems
// broken" - an unstyled panel, a huge emoji, the call button over the channel name - and "it wasnt scrolled all the way down either when
// i opened it"). The chat in the app window first (its look measured), then Live Charts popped out: the same chat there, looking the
// same, at its newest message, new messages and the menu working there; it stays there whatever tab the app shows, goes to the
// Community tab when that opens, and comes home with Live Charts. The Community on an in-memory database (as chatread_e2e.js).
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
    try { var C = P._cfg(); C.layout = 1; C.lv = {}; C.tfs = [15, 1, 60, 240]; C.syms = []; C.mini = false; C.resume = null; delete C.lookDk; C.look = {}; } catch (e) {}
    try { localStorage.setItem('st_plat', JSON.stringify({ pn: 'ch', pw: {}, bh: 150, fold: false, tab: 'pos' })); } catch (e) {}
    var acc0 = (data.accounts || [])[0] || {};
    data.accounts.push(Object.assign(JSON.parse(JSON.stringify(acc0)), { id: 'acc-plat', name: 'FTMO 70K', kind: 'challenge', status: 'active', separate: false, startingBalance: 70000, balanceAtSetup: 70000 }));
    data.mt5LoginMap = Object.assign({}, data.mt5LoginMap || {}, { '90001234': 'acc-plat' });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 120 && !(P._s() && P._s().live && LC.state().fresh && P._panes()[0] && P._panes()[0].bars && P._panes()[0].bars.length); k++) await W(250);
    var root = function () { return document.getElementById('dcx-root') || (window.__stChatDoc && window.__stChatDoc.getElementById('dcx-root')); };
    for (k = 0; k < 60 && !(root() && root().classList.contains('dcx-plat') && root().querySelectorAll('.dcx-msg').length >= 20); k++) await W(250);
    await W(2000);
    // its look in the app window, to hold the pop-out's to
    var look = function (r) { var d = r.ownerDocument, wv = d.defaultView, g = function (s) { return r.querySelector(s); }, cs = function (e) { return e ? wv.getComputedStyle(e) : {}; };
      var hd = g('.dcx-main-head'), tt = g('#dcx-ch-title'), em = tt && tt.querySelector('img'), cp = g('.dcx-composer'), snd = g('#dcx-send'), cb = g('#dcx-callbtn'), tx = g('.dcx-msg .dcx-text');
      return { css: !!d.getElementById('dcx-css'), head: hd ? Math.round(hd.getBoundingClientRect().height) : 0, headFlex: cs(hd).display, title: cs(tt).fontSize, emoji: em ? Math.round(em.getBoundingClientRect().height) : 0,
        call: cb ? cs(cb).display : 'none', comp: cp ? Math.round(cp.getBoundingClientRect().height) : 0, send: snd ? Math.round(snd.getBoundingClientRect().width) : 0, text: cs(tx).fontSize, bg: cs(g('.dcx-main')).backgroundColor }; };
    var atEnd = function (r) { var ml = r && r.querySelector('#dcx-msgs'); return !!ml && ml.scrollHeight > ml.clientHeight + 50 && ml.scrollTop + ml.clientHeight >= ml.scrollHeight - 6; };
    var L0 = look(root());
    check('the chat in the app window: styled, the emoji small, no call button, at its newest message', L0.css && L0.emoji > 0 && L0.emoji <= 24 && L0.call === 'none' && L0.headFlex === 'flex' && atEnd(root()), L0);
    // a reply to a long message and a big emoji, in a narrow panel: every message inside it (2 Dec 2026, Nestor: "why is this chat getting cut off on the right? this wasnt happening before")
    arrive({ id: 'plong', channel_id: 'ch-chat', sender_id: ADMIN, sender_name: 'Nestor', body: 'but also when lows are broken price isnt always going to keep going lower, sometimes it ranges first and then the real move comes after', created_at: new Date().toISOString() });
    arrive({ id: 'prep', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: 'yep its a tricky one', reply_to: 'plong', created_at: new Date().toISOString() });
    arrive({ id: 'pemo', channel_id: 'ch-chat', sender_id: ADMIN, sender_name: 'Nestor', body: '\ud83e\udd21', created_at: new Date().toISOString() });
    arrive({ id: 'pwrap', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: 'i reckon its for another inhiation down pull back to 50% and we didnt break on the recent bull move', created_at: new Date().toISOString() });
    await W(1200); var swin = document.getElementById('stpr-win'); if (swin) swin.style.setProperty('--pl-rw', '264px'); await W(600); r1 = root();
    var r1x = 0, r1 = root(), slot1 = document.querySelector('.plat-right .pl-chslot') || r1.parentNode, sr = slot1.getBoundingClientRect(), over = Array.prototype.filter.call(r1.querySelectorAll('.dcx-msg, .dcx-text, .dcx-reply-ref, .dcx-composer'), function (e) { var b = e.getBoundingClientRect(); return b.width && b.right > sr.right + 1; }).map(function (e) { return e.className + ':' + Math.round(e.getBoundingClientRect().right); });
    check('...a narrow panel, a reply to a long message, a big emoji: every message and the box inside it', over.length === 0 && r1.getBoundingClientRect().right <= sr.right + 1, [Math.round(sr.left), Math.round(sr.right), Math.round(r1.getBoundingClientRect().right), over.slice(0, 4)]);
    // The DMs in the Charts chat panel (Nestor, 2 Dec 2026: "can i also get in here the DMs?" ... "make sure they work exactly the same as the session-chat")
    var dmFlow = async function (d, rr, where) {
      var q = function (x) { return d.querySelector(x); }, vis = function (e) { if (!e) return false; var b = e.getBoundingClientRect(); return b.width > 0 && b.height > 0; }, slotX = d.querySelector('.plat-right .pl-chslot');
      var env = rr.querySelector('#dcx-dm-btn'), mt = rr.querySelector('#dcx-mtoggle');
      check(where + ': an envelope in the chat header, just left of the members button', vis(env) && mt && env.getBoundingClientRect().right <= mt.getBoundingClientRect().left + 2 && mt.getBoundingClientRect().left - env.getBoundingClientRect().right < 14, env && [env.getBoundingClientRect().right, mt && mt.getBoundingClientRect().left]);
      var mn = rr.querySelector('.st-sc-minbtn'); check(where + ': no minimise arrow in the chat header', !mn || mn.getBoundingClientRect().width === 0);
      env.click(); for (var k3 = 0; k3 < 40 && !(q('#stdm-list .stdm-conv')); k3++) await W(150); await W(300);
      var dm = q('#stdm'), cv = q('#stdm-list .stdm-conv[data-pid="' + TROY + '"]');
      check(where + ': pressed, the DMs fill the chat panel (the list, Troy in it) instead of #session-chat', dm && slotX && slotX.contains(dm) && vis(dm) && !vis(rr) && vis(cv) && Math.abs(dm.getBoundingClientRect().width - slotX.getBoundingClientRect().width) < 3, dm && [!!slotX && slotX.contains(dm), vis(dm), vis(rr), !!cv]);
      cv.click(); for (var k4 = 0; k4 < 40 && !(q('#stdm-msgs .dcx-msg')); k4++) await W(150); await W(400);
      var th = q('#stdm-msgs'), cp = q('#stdm-composer'), sn = q('#stdm-send');
      check(where + ': Troy\'s conversation opens in the panel, top to bottom: his messages, the message box and Send whole inside it', vis(th) && Math.abs(q('#stdm-title').getBoundingClientRect().top - slotX.getBoundingClientRect().top) < 30 && cp.getBoundingClientRect().bottom > slotX.getBoundingClientRect().bottom - 40 && /London 50%/.test(th.textContent) && vis(cp) && vis(sn) && sn.getBoundingClientRect().right <= slotX.getBoundingClientRect().right + 1 && !vis(q('.stdm-side')), th && th.textContent.slice(0, 80));
      var n0 = DB.dm_messages.length, ta = q('#stdm-input'); ta.value = 'In at the 50%, stop under the box'; ta.dispatchEvent(new d.defaultView.Event('input', { bubbles: true })); sn.click();
      for (var k5 = 0; k5 < 40 && DB.dm_messages.length === n0; k5++) await W(100); await W(500);
      check(where + ': a message sent from there goes to Troy and shows in the conversation', DB.dm_messages.length === n0 + 1 && DB.dm_messages[DB.dm_messages.length - 1].recipient_id === TROY && /stop under the box/.test(th.textContent), [n0, DB.dm_messages.length]);
      var rb = th.querySelector('.dcx-msg .dcx-more, .dcx-msg [data-act="react"], .dcx-msg .mi-react');
      check(where + ': its messages have the same actions as #session-chat (react, reply, more)', !!th.querySelector('.dcx-msg') && !!rb, th.querySelector('.dcx-msg') && th.querySelector('.dcx-msg').className);
      q('#stdm-back').click(); await W(300);
      check(where + ': the arrow back: the list again', vis(q('#stdm-list')) && !vis(th));
      q('#stdm-tochat').click(); await W(500);
      check(where + ': its # arrow: back to #session-chat, the DMs put away', vis(rr) && !vis(q('#stdm')) && rr.querySelectorAll('.dcx-msg').length > 10);
    };
    await dmFlow(document, root(), 'Charts, app window');
    // A picture in the chat opens big in the window it was clicked in (Nestor, 2 Nov 2026: "i am clicking on this image and its not opening? why?").
    // A real mouse-like click on the picture, and elementFromPoint proves the big picture is on top, not just "open" behind the chart.
    var picOpens = async function (r, label) {
      var d = r.ownerDocument, wv = d.defaultView, ml = r.querySelector('#dcx-msgs'), im = r.querySelector('[data-mid="fpic"] .dcx-media');
      check(label + ': the picture is in the chat', !!im, !!im);
      if (!im) return;
      im.scrollIntoView({ block: 'center' }); await W(200);
      var fire = function (el, t) { el.dispatchEvent(new wv.MouseEvent(t, { bubbles: true, cancelable: true, view: wv, clientX: 5, clientY: 5 })); };
      var seen = function () { var o = d.getElementById('dcx-img'), i = d.getElementById('dcx-img-el'); if (!o || !o.classList.contains('open') || !i) return null; var q = i.getBoundingClientRect(), top = d.elementFromPoint(q.left + q.width / 2, q.top + q.height / 2); return { w: Math.round(q.width), h: Math.round(q.height), top: !!(top && top.closest && top.closest('#dcx-img')), src: (i.getAttribute('src') || '').slice(0, 22) }; };
      fire(im, 'mousedown'); fire(im, 'mouseup'); im.click(); await W(500);
      var v = seen();
      check(label + ': clicked, it opens big in this window, on top of everything', !!v && v.top && v.w >= 500 && /^data:image\/png/.test(v.src), v);
      window.__pcLb = label;
      d.dispatchEvent(new wv.KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); await W(200);
      check(label + ': Esc closes it', !seen(), seen());
      im = r.querySelector('[data-mid="fpic"] .dcx-media'); im.click(); await W(300);
      var o = d.getElementById('dcx-img-wrap'), wasOpen = !!seen();
      if (o) o.click(); await W(250);
      check(label + ': opens again, a click on the dark around it closes it', wasOpen && !seen(), [wasOpen, seen()]);
      var fi = r.querySelector('[data-mid="fdoc"] .dcx-file');
      if (fi) { fi.click(); await W(300); }
      var lb = d.getElementById('stchat-lb'), lbOn = !!lb && lb.classList.contains('open') && (function () { var q = lb.getBoundingClientRect(); var tp = d.elementFromPoint(q.left + q.width / 2, q.top + 8); return q.width > 500 && !!tp && !!tp.closest('#stchat-lb'); })();
      check(label + ': a document opens in this window too, Esc closes it', !!fi && lbOn, [!!fi, !!lb, lb && lb.className]);
      d.dispatchEvent(new wv.KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); await W(150);
      check(label + ': ...closed', !!lb && !lb.classList.contains('open'));
      var gi = r.querySelector('[data-mid="fgif"] .dcx-media');
      if (gi) { gi.click(); await W(250); }
      check(label + ': a GIF still does not open it', !!gi && !seen(), [!!gi, seen()]);
      var at = r.querySelector('#dcx-msgs'); at.scrollTop = at.scrollHeight;
    };
    await picOpens(root(), 'the app window');
    // Live Charts in a window of its own
    var wo = window.open, satW = null;
    window.open = function (u, n, f) { satW = wo.call(window, u, n, f); return satW; };
    P._lcPop(); window.open = wo;
    for (k = 0; k < 140 && !(P._stage().on && satW && P._panes()[0].el.ownerDocument === satW.document && P._panes()[0].n > 30); k++) await W(150);
    for (k = 0; k < 80 && satW && satW.innerWidth < 1024; k++) await W(150);
    window.__pcSat = satW;
    var sd = satW && satW.document;
    for (k = 0; k < 60 && !(sd && sd.getElementById('dcx-root') && sd.getElementById('dcx-root').querySelectorAll('.dcx-msg').length >= 20); k++) await W(250);
    await W(2500);
    var r1 = sd && sd.getElementById('dcx-root'), slot1 = sd && sd.querySelector('.plat-right .pl-chslot');
    check('Live Charts in its own window: the chat moves there, into its Chat panel', !!r1 && !!slot1 && slot1.contains(r1) && r1.classList.contains('dcx-plat') && !document.getElementById('dcx-root'), [!!r1, !!slot1]);
    var L1 = r1 ? look(r1) : {};
    check('...looking as it does in the app window: its sheet there, the header, the emoji small, no call button over the name, the message box, the text', L1.css && L1.head === L0.head && L1.headFlex === 'flex' && L1.title === L0.title && L1.emoji === L0.emoji && L1.call === 'none' && L1.comp === L0.comp && L1.send === L0.send && L1.text === L0.text && L1.bg === L0.bg, [L0, L1]);
    check('...at its newest message', atEnd(r1), r1 && [r1.querySelector('#dcx-msgs').scrollTop, r1.querySelector('#dcx-msgs').clientHeight, r1.querySelector('#dcx-msgs').scrollHeight]);
    var pr = slot1 && slot1.getBoundingClientRect(), cq = r1 && r1.querySelector('.dcx-composer').getBoundingClientRect(), sq = r1 && r1.querySelector('#dcx-send').getBoundingClientRect();
    check('...its message box and Send whole inside the panel', cq && sq && sq.right <= cq.right && cq.right <= pr.right + 1 && cq.bottom <= pr.bottom + 1 && sq.width >= 30, cq && [cq.right, cq.bottom, sq.right, pr.right, pr.bottom]);
    arrive({ id: 'pnew1', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: 'Price tapped the 50% - in?', created_at: new Date().toISOString() });
    await W(1500);
    // a chart window that outlived the app window's reload keeps an older copy of the chat's look: replaced (2 Dec 2026: "chat changes are not there")
    sd.querySelectorAll('style#dcx-css').forEach(function (x, k) { if (k) x.remove(); else { x.removeAttribute('data-stsat'); x.textContent = x.textContent.split('.dcx-root.dcx-embed.dcx-plat #dcx-dm-btn{').join('.x-old{'); } });
    var envVis = function () { var e = r1.querySelector('#dcx-dm-btn'); return !!e && e.getBoundingClientRect().width > 0; };
    var hid0 = !envVis(); await W(3200);
    check('Live Charts in its own window, with the old look left from before a reload: the current one replaces it, the envelope shows', hid0 && envVis() && sd.querySelectorAll('style#dcx-css').length === 1, [hid0, envVis(), sd.querySelectorAll('style#dcx-css').length]);
    await dmFlow(sd, r1, 'Live Charts in its own window');
    var lastTx = function (r) { var t = r && r.querySelectorAll('.dcx-msg .dcx-text'); return t && t.length ? t[t.length - 1].textContent : ''; };
    check('...a new message arrives there, the chat still at its end', /tapped the 50%/.test(lastTx(r1)) && atEnd(r1), lastTx(r1));
    // a Spanish message there: its English only, never the Spanish first (2 Nov 2026), as the app window is behind it
    var tr0 = window.stTranslateText, S0 = 'creo que el precio va a subir mucho hoy', E0 = 'I think the price will go up a lot today', trSeen = [];
    window.stTranslateText = function (t) { return new Promise(function (ok) { setTimeout(function () { ok(t === S0 ? E0 : t); }, 300); }); };
    var msg1 = r1.querySelector('#dcx-msgs'), obs1 = new satW.MutationObserver(function () { trSeen.push(msg1.textContent); }); obs1.observe(msg1, { childList: true, subtree: true, characterData: true });
    arrive({ id: 'psp1', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: S0, created_at: new Date().toISOString() });
    await W(1000); obs1.disconnect(); window.stTranslateText = tr0;
    check('...a Spanish message in that window: its English, the Spanish never on screen, the chat at its end', msg1.textContent.indexOf(E0) >= 0 && !trSeen.some(function (x) { return x.indexOf(S0) >= 0; }) && atEnd(r1), lastTx(r1));
    // The X with the chart window's own buttons lying over it, after the app window was reloaded: that window kept the old page's mark (2 Dec 2026: "i cant close this photo in the charts chat the X doesnt work")
    sd.defaultView.__stOvWired = true;
    var pim = r1.querySelector('[data-mid="fpic"] .dcx-media'); pim.scrollIntoView({ block: 'center' }); await W(200); pim.click(); await W(500);
    var pov = sd.getElementById('dcx-img'), px = sd.getElementById('dcx-img-x'), pq = px && px.getBoundingClientRect();
    var cover = sd.createElement('div'); cover.style.cssText = 'position:fixed;z-index:2147483647;left:' + (pq.left - 10) + 'px;top:' + (pq.top - 10) + 'px;width:' + (pq.width + 20) + 'px;height:' + (pq.height + 20) + 'px;'; sd.body.appendChild(cover);
    var pwv = sd.defaultView, cx = pq.left + pq.width / 2, cy = pq.top + pq.height / 2, tgt = sd.elementFromPoint(cx, cy);
    tgt.dispatchEvent(new pwv.MouseEvent('click', { bubbles: true, cancelable: true, view: pwv, clientX: cx, clientY: cy })); await W(300);
    check('Live Charts\' window, after an app reload, something over the X: the X still closes the picture', pov && tgt === cover && !pov.classList.contains('open'), [pov && pov.className, tgt === cover]);
    cover.remove();
    // Delete / Remove image from the chat in a chart window: the question opens in that window, not the app window behind (2 Dec 2026)
    var cfYes = 0; window.STChat.confirmDelete(function () { cfYes++; }, { title: 'Remove image', msg: 'Remove the image from this message? The words stay.', ok: 'Remove' }); await W(250);
    var cfp = sd.getElementById('stchat-confirm'), cfa = document.getElementById('stchat-confirm'), cfc = cfp && cfp.querySelector('.cf-card'), cfq = cfc && cfc.getBoundingClientRect();
    var cfTop = cfq && cfc.contains(sd.elementFromPoint(cfq.left + cfq.width / 2, cfq.top + cfq.height / 2));
    check('Live Charts\' window: Remove image asks in that window, on top, not in the app window', !!cfp && cfp.classList.contains('open') && cfTop && !(cfa && cfa.classList.contains('open')), [!!cfp, cfp && cfp.className, cfTop, cfa && cfa.className]);
    cfp.querySelector('#stc-cf-ok').click(); await W(200);
    check('...Remove there does it and shuts the question', cfYes === 1 && !cfp.classList.contains('open'), [cfYes, cfp.className]);
    window.STChat.confirmDelete(function () { cfYes++; }); await W(200); cfp.querySelector('#stc-cf-cancel').click(); await W(200);
    check('...Cancel there shuts it, nothing deleted', cfYes === 1 && !cfp.classList.contains('open'), [cfYes, cfp.className]);
    await picOpens(r1, 'Live Charts\' window');
    var rows = r1.querySelectorAll('.dcx-msg'), row = rows[rows.length - 1], more = row && row.querySelector('.dcx-more');
    var st1 = sd.createElement('style'); st1.textContent = '.dcx-msg.__pcfocus .dcx-actions{display:flex !important;}'; sd.head.appendChild(st1);   // its hover toolbar, as under the mouse
    if (row) { row.classList.add('__pcfocus'); more = row.querySelector('.dcx-more'); if (more) { more.getBoundingClientRect(); more.click(); } }   // in one go: a redraw between would drop the class
    await W(500);
    var mn = sd.getElementById('dcx-menu'), mr = mn && mn.getBoundingClientRect();
    check('...its message menu opens there, in that window', mn && mn.classList.contains('open') && mr.width > 100 && mr.left >= 0 && mr.right <= satW.innerWidth + 1, mn && [mn.className, mr && mr.left, mr && mr.right, more && JSON.stringify(more.getBoundingClientRect()), JSON.stringify(r1.getBoundingClientRect()), mn.style.cssText, mn.parentNode && mn.parentNode.className, window.__stZ && window.__stZ(), satW.getComputedStyle(mn).position]);
    if (mn) mn.classList.remove('open');
    window.__pcShot = 'pop';
    // the app window on another tab: the chat stays out there
    document.querySelector('.tab[data-page="review"]').click(); await W(3500);
    check('the app window on another tab: the chat stays in Live Charts\' window', !!sd.getElementById('dcx-root') && slot1.contains(sd.getElementById('dcx-root')), !!sd.getElementById('dcx-root'));
    // the Community tab takes it; back to another tab, Live Charts' window has it again
    document.querySelector('.tab[data-page="community"]').click(); await W(3500);
    var pc = document.getElementById('page-community');
    check('the Community tab opened in the app window: the chat goes there, whole', !!document.getElementById('dcx-root') && pc.contains(document.getElementById('dcx-root')) && !document.getElementById('dcx-root').classList.contains('dcx-embed'), !!document.getElementById('dcx-root'));
    var cn = slot1.querySelector('.pl-chnote'); check('...and Live Charts\' window says where it is', !!cn && /^The chat is open in the Community tab/.test(cn.textContent), cn && cn.textContent);
    await picOpens(document.getElementById('dcx-root'), 'the Community tab');
    document.querySelector('.tab[data-page="review"]').click(); await W(3500);
    var r2 = sd.getElementById('dcx-root');
    check('...another tab: those words gone', !slot1.querySelector('.pl-chnote'));
    check('...another tab: back in Live Charts\' window, styled, at its newest message', !!r2 && slot1.contains(r2) && look(r2).emoji === L0.emoji && atEnd(r2), !!r2);
    // the pop-out's light theme
    satW.document.querySelector('.plat-top [data-pltheme]').click(); await W(1200);
    check('its light theme there: the chat light too', /255, 255, 255/.test(satW.getComputedStyle(r2.querySelector('.dcx-main')).backgroundColor), satW.getComputedStyle(r2.querySelector('.dcx-main')).backgroundColor);
    satW.document.querySelector('.plat-top [data-pltheme]').click(); await W(800);
    check('no script errors', !errs.length, errs.slice(0, 4));
  } catch (e) { results.push({ name: 'the test ran', ok: false, got: String(e && e.stack || e) }); }
  return JSON.stringify(results);
})()
