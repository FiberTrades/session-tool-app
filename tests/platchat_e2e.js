// End-to-end test: the Charts platform's rail panels - Watchlist, Trade Manager, Chat, Today, Object tree, one at a time in the whole
// column (Nestor, 26 Oct 2026, TradingView's) - and the chat in it (25 Oct 2026: "can we add the community icon here so i can chat whilst
// i look at the chart? literally move the chat and all its functions from session live tab to here"). The Community's own chat moves into
// its panel (a sheet on a phone); Today holds the session clock, red / medium news, bank holidays and
// the risk budget. Run through python tests/platchat_run.py (a stand-in EA through a local relay, as platform_run.py).
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var results = [];
  function check(name, cond, got) { results.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); }
  try {
    for (var i0 = 0; i0 < 200 && !(window.__stPractice && window.__stLC && window.__stLiveLine && window.__stSB && window.STCommunity); i0++) await W(100);
    await W(800);
    try { Object.defineProperty(document, 'hidden', { configurable: true, get: function () { return false; } }); } catch (e) {}
    var errs = []; window.addEventListener('error', function (e) { errs.push(String(e.message)); });
    var P = window.__stPractice, LC = window.__stLC, T0 = Date.UTC(2026, 9, 14, 8, 30) / 1000, phoneNow = innerWidth < 760 || (innerHeight < 500 && matchMedia('(pointer: coarse)').matches);   // a phone on its side too
    P._lvClock(T0 * 1000 - Date.now());
    window.isSessionLive = function () { return true; };
    window.__stPlatOff = false; window.__stLcForce = true; await W(1200);
    document.querySelectorAll('.stc-gate.open').forEach(function (e) { e.classList.remove('open'); }); document.querySelectorAll('.modal-bg.show').forEach(function (e) { e.classList.remove('show'); });
    window.STCloud.syncToken = '__TOK__'; window.__stRelayURL = '__RELAY__';
    // signed in as the admin, the Community on an in-memory database (as community_roles_e2e.js); the chart's own calls go to the real client
    var ADMIN = 'ccaf6a5e-69ed-443c-8d92-bc7fdd464f49', TROY = '22222222-2222-4222-8222-222222222222', now = Date.now();
    window.currentUser = { id: ADMIN, email: 'be.o2@hotmail.com', user_metadata: { full_name: 'Nestor' } };
    try { Object.defineProperty(window.STCloud, 'userId', { value: ADMIN, configurable: true, writable: true }); } catch (e) {}
    var DB = {
      categories: [{ id: 'cat1', name: 'Trading', position: 0 }],
      channels: [{ id: 'ch-chat', slug: 'session-chat', name: '💬 session-chat', topic: 'Live during the session', access_policy: 'mentorship,bundle,trial', post_policy: 'mentorship,bundle,trial', required_role: null, category_id: 'cat1', position: 1 },
                 { id: 'ch-gen', slug: 'general', name: '👋 general', topic: '', access_policy: 'mentorship,bundle,trial', post_policy: 'mentorship,bundle,trial', required_role: null, category_id: 'cat1', position: 2 }],
      channel_messages: [{ id: 'm1', channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: 'London open, EUR/USD sweeping the Asia low', created_at: new Date(now - 600000).toISOString() },
                         { id: 'm2', channel_id: 'ch-chat', sender_id: ADMIN, sender_name: 'Nestor', body: 'Waiting for the 50% before I take it', created_at: new Date(now - 300000).toISOString() }]
        .concat(Array.apply(null, Array(24)).map(function (x, i) { return { id: 'f' + i, channel_id: 'ch-chat', sender_id: i % 2 ? TROY : ADMIN, sender_name: i % 2 ? 'Troy' : 'Nestor', body: ['Asia range marked', 'Spread is fine now', 'Patience, no setup yet', 'News at 13:30, careful'][i % 4], created_at: new Date(now - 3600000 - (24 - i) * 60000).toISOString() }; })),
      channel_reactions: [], roles: [{ id: 'r-admin', name: 'Admin', color: '#ffffff', position: 5, is_mod: true }, { id: 'r-pro', name: 'Journal Pro', color: '#5ca413', position: 0 }],
      member_roles: [{ user_id: ADMIN, role_id: 'r-admin' }, { user_id: TROY, role_id: 'r-pro' }]
    };
    DB.channel_messages.sort(function (a, b) { return a.created_at < b.created_at ? 1 : -1; });   // newest first, as the database's order() hands them
    var MEMBERS = [{ id: ADMIN, name: 'Nestor', avatar: '', plan: 'comp', paid: true, is_admin: true }, { id: TROY, name: 'Troy', avatar: '', plan: 'comp', paid: true, is_admin: false }];
    var chDown = true;   // the channel list doesn't arrive at first (28 Dec 2026, a connection dropping packets)
    var runQ = function (st) {
      if (chDown && st.table === 'channels' && st.op === 'select') return { data: null, error: { message: 'TypeError: Failed to fetch' } };
      var rows = DB[st.table] || [], match = function (r) { return st.filters.every(function (x) { return x[2] === 'in' ? x[1].indexOf(r[x[0]]) > -1 : String(r[x[0]]) === String(x[1]); }); };
      if (st.op === 'insert') { var p = Array.isArray(st.payload) ? st.payload : [st.payload]; p.forEach(function (x) { (DB[st.table] = DB[st.table] || []).push(Object.assign({ id: 'n' + Math.random(), created_at: new Date().toISOString() }, x)); }); return { data: st.selectAfter ? p : null, error: null, status: 201 }; }
      if (st.op !== 'select') return { data: null, error: null };
      var res = rows.filter(match); return st.single ? { data: res[0] || null, error: null } : { data: res, error: null, count: res.length };
    };
    var Q = function (table) {
      var st = { table: table, filters: [], op: 'select' }, b = {};
      ['select', 'order', 'limit', 'range', 'gte', 'lte', 'lt', 'gt', 'is', 'ilike', 'like', 'or', 'not', 'neq', 'contains', 'filter', 'match', 'textSearch', 'abortSignal', 'returns', 'csv'].forEach(function (k2) { b[k2] = function () { if (k2 === 'select' && st.op !== 'select') st.selectAfter = true; return b; }; });
      b.eq = function (a, v) { st.filters.push([a, v]); return b; }; b['in'] = function (a, v) { st.filters.push([a, v, 'in']); return b; };
      b.maybeSingle = b.single = function () { st.single = true; return b; };
      b.insert = function (p) { st.op = 'insert'; st.payload = p; return b; }; b.update = function (p) { st.op = 'update'; st.payload = p; return b; }; b.upsert = function (p) { st.op = 'upsert'; st.payload = p; return b; }; b['delete'] = function () { st.op = 'delete'; return b; };
      b.then = function (res, rej) { return Promise.resolve().then(function () { return runQ(st); }).then(res, rej); }; b['catch'] = function (fn) { return b.then(null, fn); };
      return b;
    };
    var SB = window.__stSB, from0 = SB.from.bind(SB), rpc0 = SB.rpc.bind(SB), COMM = /^(categories|channels|channel_|roles|member_roles|dm_|friend|profiles_public|community|presence|notif)/;
    SB.from = function (t) { return COMM.test(t) ? Q(t) : from0(t); };
    SB.rpc = function (fn, a) { if (fn === 'st_admin_ids') return Promise.resolve({ data: [{ id: ADMIN }], error: null }); if (fn === 'st_members') return Promise.resolve({ data: MEMBERS, error: null }); return rpc0(fn, a); };
    var subs = [];   // the Community's realtime subscriptions, so a test message arrives as Supabase would hand it
    var fakeChan = function () { var ch = { on: function (ev, f, cb) { if (f && f.table) subs.push({ ev: f.event, table: f.table, filter: f.filter || '', cb: cb }); return ch; }, subscribe: function (cb) { try { cb && cb('SUBSCRIBED'); } catch (e) {} return ch; }, unsubscribe: function () {}, send: function () { return Promise.resolve(); }, track: function () { return Promise.resolve(); }, presenceState: function () { return {}; } }; return ch; };
    var chan0 = SB.channel.bind(SB); SB.channel = function (name) { return /^realtime:stl-|^stl-/.test(String(name)) ? chan0(name) : fakeChan(); };
    var SESSION = { access_token: 'test', token_type: 'bearer', user: { id: ADMIN, email: 'be.o2@hotmail.com', user_metadata: { full_name: 'Nestor' }, app_metadata: {} } };
    SB.auth.getSession = function () { return Promise.resolve({ data: { session: SESSION }, error: null }); };
    SB.auth.getUser = function () { return Promise.resolve({ data: { user: SESSION.user }, error: null }); };
    try { await SB.auth._notifyAllSubscribers('SIGNED_IN', SESSION); } catch (e) {}
    await W(2500);
    document.querySelectorAll('.stc-gate.open').forEach(function (e) { e.classList.remove('open'); }); document.querySelectorAll('.modal-bg.show').forEach(function (e) { e.classList.remove('show'); });
    window.STCloud.syncToken = '__TOK__'; window.__stRelayURL = '__RELAY__';   // again: signing in may have read the account's own
    var css0 = document.createElement('style'); css0.textContent = '#st-nudge, .st-nudge, .st-tour-ov, .st-welcome, .stc-gate, #lp-front, #st-demo-bar, #onboarding-modal-bg, [class^="st-tour"] { display: none !important; }'; document.head.appendChild(css0);
    try { var C = P._cfg(); C.layout = 1; C.lv = {}; C.tfs = [15, 1, 60, 240]; C.syms = []; C.mini = false; C.resume = null; delete C.lookDk; C.look = {}; } catch (e) {}
    try { localStorage.removeItem('st_plat'); localStorage.removeItem('st_platchat_ch'); } catch (e) {}
    var acc0 = (data.accounts || [])[0] || {};
    data.accounts.push(Object.assign(JSON.parse(JSON.stringify(acc0)), { id: 'acc-plat', name: 'FTMO 70K', kind: 'challenge', status: 'active', separate: false, startingBalance: 70000, balanceAtSetup: 70000 }));
    data.mt5LoginMap = Object.assign({}, data.mt5LoginMap || {}, { '90001234': 'acc-plat' });
    document.querySelector('.tab[data-page="livecharts"]').click();
    for (var k = 0; k < 120 && !(P._s() && P._s().live && LC.state().fresh && P._panes()[0] && P._panes()[0].bars && P._panes()[0].bars.length); k++) await W(250);
    await W(1500);
    var win = document.getElementById('stpr-win'), $ = function (s) { return document.querySelector(s); };
    var root = function () { return document.getElementById('dcx-root'); };
    // 28 Dec 2026, Nestor of an empty panel: "any idea why the chat isnt loading?" - it gave up after 6 seconds, for good, and said nothing
    var raw = function () { return window.__stPlatChat.raw(); }, nt = function () { var n = raw() && raw().querySelector('.pl-chnote'); return n ? n.getAttribute('data-k') + '|' + n.textContent : ''; };
    for (k = 0; k < 60 && !/^lost/.test(nt()); k++) await W(250);
    check('the channel list does not arrive: the panel says so instead of staying empty', /^lost\|The chat hasn’t loaded yet\./.test(nt()), nt()); var nb = raw().querySelector('.pl-chnote').getBoundingClientRect(), rbx = raw().getBoundingClientRect(); check('...inside the panel', !rbx.width || (nb.left >= rbx.left && nb.right <= rbx.right + 1), [nb.left, nb.right, rbx.left, rbx.right]);
    chDown = false;
    for (k = 0; k < 60 && !(window.__stSessChat.state().shown && root() && raw().contains(root())); k++) await W(250);
    check('...and once the connection is back it loads by itself, the words gone', window.__stSessChat.state().shown && raw().contains(root()) && nt() === '', [window.__stSessChat.state(), nt()]);
    var slot0 = window.__stPlatChat.slot; window.__stPlatChat.slot = function () { return null; }; window.__stSessChat.sync();
    check('the chat open in the Community tab: said here', /^comm\|The chat is open in the Community tab/.test(nt()), nt());
    window.__stPlatChat.slot = slot0; window.__stSessChat.sync(); await W(1500); window.__stSessChat.sync();
    check('...and back when it is left', window.__stSessChat.state().shown && raw().contains(root()) && nt() === '', [window.__stSessChat.state(), nt()]);

    if (!phoneNow) {
      var rb = function (k) { return $('.plat-rail [data-plr="' + k + '"]'); }, col = function () { return $('.plat-right').getBoundingClientRect(); };
      var shown = function (s) { var e = $(s); return !!e && getComputedStyle(e).display !== 'none' && e.getBoundingClientRect().height > 50; };
      var fills = function (s) { var r = $(s).getBoundingClientRect(), c = col(); return Math.abs(r.top - c.top) < 2 && Math.abs(r.bottom - c.bottom) < 2 && Math.abs(r.left - c.left) < 2 && Math.abs(r.right - c.right) < 2; };
      var only = function (s) { return ['.pl-wl', '.pl-tmc', '.pl-ch', '.pl-td', '.pl-ot'].filter(function (x) { return shown('.plat-right > ' + x); }).join(',') === s; };
      var order = Array.prototype.filter.call(document.querySelectorAll('.plat-rail [data-plr]'), function (b) { return !b.hidden && b.getAttribute('data-plr') !== 'hk'; })   // the hawk's button is the admin's alone (this test signs in as the admin, so it may show)
        .map(function (b) { return b.getAttribute('data-plr'); }).join(',');
      check('the rail: Watchlist, Trade Manager, Chat, Today, Object tree, News, in that order', order === 'wl,tm,ch,td,ot,nw' && rb('ch').title === 'Chat' && rb('nw').title === 'News' && rb('ot').title === 'Object tree', [order, rb('ot') && rb('ot').title]);
      var tbn = document.getElementById('stpr-treebtn');
      check('the Object tree has left the left toolbar', !tbn || !tbn.getClientRects().length, tbn && tbn.parentNode && tbn.parentNode.className);
      check('it starts on the Trade Manager, alone in the whole column', rb('tm').classList.contains('on') && only('.pl-tmc') && fills('.plat-right > .pl-tmc'),
        [order, Array.prototype.map.call(document.querySelectorAll('.plat-rail .on'), function (b) { return b.getAttribute('data-plr'); })]);
      var cw0 = $('#stpr-cw').getBoundingClientRect().width;
      // the Watchlist: the list, and the chart's symbol under it
      rb('wl').click(); await W(500);
      check('the Watchlist: its own panel, the whole column; the Trade Manager goes', rb('wl').classList.contains('on') && !rb('tm').classList.contains('on') && only('.pl-wl') && fills('.plat-right > .pl-wl'));
      var hs = Array.prototype.map.call(document.querySelectorAll('.pl-wlh span'), function (x) { return x.textContent; }).join('|');
      check('...its columns Symbol / Last / Chg / Chg%, a + and a menu above them', hs === 'Symbol|Last|Chg|Chg%' && !!$('.pl-wl [data-plwladd]') && !!$('.pl-wl [data-plwlmenu]') && $('.pl-wl [data-plwladd]').title === 'Add a symbol', hs);
      for (k = 0; k < 40 && !/\d\.\d{5}/.test((($('.pl-wlr.on') || {}).textContent || '') + (($('.pl-wld .pl-wdp') || {}).textContent || '')); k++) await W(300);
      var r0 = $('.pl-wlr.on'), cells = r0 ? Array.prototype.map.call(r0.children, function (x) { return x.textContent; }) : [];
      check('...the chart\'s symbol lit, with its price, change and change %', r0 && /EURUSD/.test(cells[0]) && /^\d\.\d{5}$/.test(cells[1]) && /^[+−]\d\.\d{5}$/.test(cells[2]) && /^[+−]\d+\.\d{2}%$/.test(cells[3]), cells);
      var wd = $('.pl-wld'), wdt = wd ? wd.textContent : '', wdr = wd && wd.getBoundingClientRect(), wbr = $('.pl-wlb').getBoundingClientRect();
      check('the details under the list: name, description, kind, the account', wd && wdr.top >= wbr.bottom - 1 && /EURUSD/.test(($('.pl-wdh b') || {}).textContent || '') && /Euro \/ U\.S\. Dollar/.test(wdt) && /Forex/.test(wdt) && /FTMO 70K|MT5/.test(($('.pl-wdx') || {}).textContent || ''), wdt.slice(0, 160));
      var big = $('.pl-wdp b'), fs = big ? parseFloat(getComputedStyle(big).fontSize) : 0;
      check('...the last price big, its change and change % beside it', big && /^\d\.\d{5}$/.test(big.textContent) && fs >= 24 && $('.pl-wdp').querySelectorAll('span').length === 2, [big && big.textContent, fs]);
      check('...market open (prices moving on a weekday)', /Market open/.test(wdt) && $('.pl-wdm').classList.contains('on'), ($('.pl-wdm') || {}).textContent);
      var qb = $('.pl-wdq .s b'), qa = $('.pl-wdq .b b');
      check('...bid and ask', qb && qa && +qa.textContent > +qb.textContent, [qb && qb.textContent, qa && qa.textContent]);
      var mk = $('.pl-wdbar i'), lh = Array.prototype.map.call(document.querySelectorAll('.pl-wdlh span'), function (x) { return +x.textContent; });
      check('...the day\'s range, low to high, the price marked on it', mk && lh.length === 2 && lh[1] > lh[0] && +big.textContent >= lh[0] - 0.0002 && +big.textContent <= lh[1] + 0.0002 && /Day.s range/.test(wdt), [lh, big && big.textContent, mk && mk.style.left]);
      $('.pl-wl [data-plwladd]').click(); await W(300);
      var mn = document.getElementById('stpr-menu'), wi = document.getElementById('stpr-wlin');
      check('its + opens the list\'s editor with the add box ready', mn.classList.contains('show') && wi && !wi.hidden && document.activeElement === document.getElementById('stpr-wlq'), [mn.classList.contains('show'), wi && wi.hidden]);
      document.querySelector('.plat-foot').click(); await W(200);
      check('...a click elsewhere closes it', !mn.classList.contains('show'));
      var hw = $('.plat-right > .pl-swd'), hwr = hw.getBoundingClientRect(), wx = hwr.left + 3, wy = hwr.top + hwr.height / 2, ww0 = col().width;
      hw.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, clientX: wx, clientY: wy, pointerId: 1 })); document.dispatchEvent(new PointerEvent('pointermove', { bubbles: true, clientX: wx - 60, clientY: wy, pointerId: 1 })); document.dispatchEvent(new PointerEvent('pointerup', { bubbles: true, clientX: wx - 60, clientY: wy, pointerId: 1 })); await W(400);
      var ww1 = col().width, sv0 = {}; try { sv0 = JSON.parse(localStorage.getItem('st_plat') || '{}'); } catch (e) {}
      check('the Watchlist widens by its left edge too: its own width, kept', ww1 > ww0 + 50 && Math.abs((+(sv0.rwp || {}).wl || 0) - ww1) < 6, [ww0, ww1, sv0.rwp]);
      // Chat
      rb('ch').click(); await W(400);
      for (k = 0; k < 40 && !(root() && root().classList.contains('dcx-plat')); k++) await W(250);
      var cw1 = $('#stpr-cw').getBoundingClientRect(), c1 = col();
      check('Chat: its own panel, the whole column, at its own width (each panel its own, 6 Nov 2026)', rb('ch').classList.contains('on') && !rb('wl').classList.contains('on') && only('.pl-ch') && fills('.plat-right > .pl-ch') && c1.width >= 329 && Math.abs(c1.width - ww1) > 3 && c1.left >= cw1.right - 1, [c1.width, ww1, only('.pl-ch')]);
      var side = $('.plat-right > .pl-ch');
      check('the Community chat itself is in it (one chat, moved in), with its members', !!root() && side.contains(root()) && root().classList.contains('dcx-embed') && root().classList.contains('dcx-plat') && !!document.getElementById('dcx-mtoggle'), [!!root(), root() && root().className]);
      var hid = function (id) { var e = document.getElementById(id); return !e || getComputedStyle(e).display === 'none'; };
      check('...#session-chat only: no channel list, no burger; its DMs button there (2 Dec 2026)', hid('dcx-burger') && !hid('dcx-dm-btn') && (!$('#dcx-root .dcx-side') || getComputedStyle($('#dcx-root .dcx-side')).display === 'none'), [hid('dcx-burger'), hid('dcx-dm-btn')]);
      var tabp = ($('.tab[data-page="community"] svg path') || {}).getAttribute, cpath = tabp ? $('.tab[data-page="community"] svg path').getAttribute('d') : '';
      var csv = $('.plat-rail [data-plr="ch"] svg');   // the rail has its own solid set since 6 Nov 2026 (to sit with the hawk's head), the Community tab keeps its line bubble
      check('the Chat icon is the rail\'s solid speech bubble', !!cpath && !!csv && csv.getAttribute('fill') === 'currentColor' && !csv.getAttribute('stroke') && /^M21\.3 11\.4/.test((csv.querySelector('path') || { getAttribute: function () { return ''; } }).getAttribute('d')), [cpath, csv && csv.outerHTML.slice(0, 120)]);
      var rr = root() ? root().getBoundingClientRect() : null, slr = side.getBoundingClientRect();
      check('...filling the panel to its foot', rr && rr.height > 400 && Math.abs(rr.bottom - slr.bottom) < 3 && Math.abs(rr.top - slr.top) < 3, rr && [rr.top, rr.bottom, slr.top, slr.bottom]);
      var comp = $('#dcx-root .dcx-composer'), cq = comp && comp.getBoundingClientRect();
      check('...its message box at the bottom, inside the column', cq && cq.width > 200 && cq.bottom <= slr.bottom + 1 && cq.left >= slr.left - 1 && cq.right <= slr.right + 1, cq && [cq.left, cq.right, cq.bottom]);
      check('the channel it opens on: #session-chat', /session-chat/i.test(($('#dcx-ch-title') || {}).textContent || '') || (window.STCommunity.curSlug && window.STCommunity.curSlug() === 'session-chat'), [($('#dcx-ch-title') || {}).textContent, window.STCommunity.curSlug && window.STCommunity.curSlug()]);
      var msgs = $('#dcx-root .dcx-msgs'), atEnd = function () { return msgs && msgs.scrollHeight > msgs.clientHeight + 50 && msgs.scrollTop + msgs.clientHeight >= msgs.scrollHeight - 6; };
      for (k = 0; k < 15 && !atEnd(); k++) await W(200);
      check('...opened at the latest message', atEnd(), msgs && [msgs.scrollTop, msgs.clientHeight, msgs.scrollHeight]);
      check('dark: the platform\'s blue-black, not black', /19, 23, 34/.test(getComputedStyle($('#dcx-root .dcx-main')).backgroundColor) && /30, 34, 45/.test(getComputedStyle(comp).backgroundColor), [getComputedStyle($('#dcx-root .dcx-main')).backgroundColor, getComputedStyle(comp).backgroundColor]);
      // its width, by its left edge, kept for this device
      var drag = function (dx) { var hd = $('.plat-right > .pl-swd'), hr = hd.getBoundingClientRect(), x0 = hr.left + 3, y0 = hr.top + hr.height / 2;
        hd.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, clientX: x0, clientY: y0, pointerId: 1 }));
        document.dispatchEvent(new PointerEvent('pointermove', { bubbles: true, clientX: x0 + dx, clientY: y0, pointerId: 1 }));
        document.dispatchEvent(new PointerEvent('pointerup', { bubbles: true, clientX: x0 + dx, clientY: y0, pointerId: 1 })); };
      var sw0 = col().width; drag(-100); await W(500);
      var sw1 = col().width, saved = {}; try { saved = JSON.parse(localStorage.getItem('st_plat') || '{}'); } catch (e) {}
      check('dragging its left edge widens it (kept on this device)', sw1 > sw0 + 80 && Math.abs((+(saved.rwp || {}).ch || 0) - sw1) < 6 && saved.pn === 'ch', [sw0, sw1, saved.rwp, saved.pn]);
      drag(400); await W(500);
      var sw2 = col().width, snd = document.getElementById('dcx-send'), sdr2 = snd && snd.getBoundingClientRect(), cq3 = comp.getBoundingClientRect(), pr = side.getBoundingClientRect();
      check('it never squashes: no narrower than 330 px, Send whole inside the box, the box inside the panel', sw2 >= 329 && sw2 < 340 && sdr2 && sdr2.width >= 30 && sdr2.right <= cq3.right - 2 && cq3.right <= pr.right + 1 && msgs.scrollWidth <= msgs.clientWidth + 1,
        [sw2, sdr2 && [sdr2.left, sdr2.right, sdr2.width], cq3.right, pr.right, msgs.scrollWidth, msgs.clientWidth]);
      drag(-50); await W(400); var chw = col().width;
      msgs.scrollTop = 0;   // left reading old messages
      // No Today on the rail since 28 Nov 2026 (the admin's layout since 6 Nov, everyone's on his "allow all users to see new menu changes"):
      // its session, news and plan are in Check my bias, its risk budget in the Trade Manager under the ticket
      check('no Today button on the rail', !(rb('td') && rb('td').offsetParent), rb('td') && rb('td').getBoundingClientRect());
      var stP = P._plat().st, pn0 = stP.pn; stP.pn = 'td'; try { P._hawkOn(); } catch (e) {} await W(300);
      check('...a Today left open before: the Trade Manager opens instead', only('.pl-tmc') && P._plat().st.pn === 'td', [P._plat().st.pn, !!$('.plat-right .pl-tm')]);
      // this account has no daily stop or drawdown set (no budget to show): a stand-in budget, to see where it goes
      var LB = window.__stLiveBox, bh0 = LB.budgetHtml, bArg = 'none'; LB.budgetHtml = function (o) { bArg = o; return '<div class="slx-rb n1"><span>Daily stop</span> <b>£250 left</b></div>'; };
      for (var tb9 = 0; tb9 < 50 && !$('.plat-right .pl-tmrb'); tb9++) await W(100);
      var tmrb = $('.plat-right .pl-tmrb');
      check('the Trade Manager has the risk budget (Today had it), without a second trades meter', !!tmrb && /Risk budget/.test(tmrb.textContent) && /£250 left/.test(tmrb.textContent) && bArg && bArg.noTrades === true, [tmrb && tmrb.textContent.slice(0, 160), JSON.stringify(bArg)]);
      LB.budgetHtml = bh0;
      // no hawk (gone 28 Nov 2026) - and nothing marked hidden on the rail shows (a button's own display beat 'hidden': the hawk's showed to everyone from 6 Nov)
      var hidShown = Array.prototype.filter.call(document.querySelectorAll('.plat-rail [hidden]'), function (x) { return getComputedStyle(x).display !== 'none'; });
      check('no hawk on the rail, and nothing marked hidden there shows', !window.__stHawk && !rb('hk') && !hidShown.length && !document.querySelector('.plat-rail .pl-hki'), [!!window.__stHawk, !!rb('hk'), hidShown.map(function (x) { return x.outerHTML.slice(0, 60); })]);
      // closed: a new message counts on its icon
      var nm = { id: 'tst-' + Date.now(), channel_id: 'ch-chat', sender_id: TROY, sender_name: 'Troy', body: 'hi', created_at: new Date().toISOString() };
      DB.channel_messages.unshift(nm); subs.forEach(function (x) { if (x.table === 'channel_messages' && x.ev === 'INSERT' && (!x.filter || x.filter === 'channel_id=eq.ch-chat')) { try { x.cb({ new: nm }); } catch (e) {} } });
      for (k = 0; k < 15 && !($('.plat-rail .pl-rbch .pl-rbn') && !$('.plat-rail .pl-rbch .pl-rbn').hidden); k++) await W(200);
      var bd = $('.plat-rail .pl-rbch .pl-rbn');
      check('a new message while Chat is not open shows on its icon', bd && !bd.hidden && bd.textContent === '1', bd && [bd.hidden, bd.textContent]);
      // the Object tree: the drawings on this symbol
      var DW = P._dr(), B = P._panes()[0].bars, px = B[B.length - 1].close;
      DW.list = [{ type: 'hline', price: +(px + 0.0010).toFixed(5) }, { type: 'rect', a: { t: B[B.length - 20].time, price: px + 0.0005 }, b: { t: B[B.length - 10].time, price: px - 0.0005 } }, { type: 'trend', a: { t: B[B.length - 30].time, price: px }, b: { t: B[B.length - 5].time, price: px + 0.0008 } }];
      DW.sel = null; P._render(); await W(100);
      rb('ot').click(); await W(500);
      var otr = document.querySelectorAll('.plat-right .pl-otb .stpr-otr'), otn = Array.prototype.map.call(otr, function (r) { return (r.querySelector('.stpr-otn span') || {}).textContent; });
      check('the Object tree: its own panel, every drawing on the symbol, newest first', only('.pl-ot') && fills('.plat-right > .pl-ot') && otr.length === 3 && otn[2] === 'Horizontal line' && /EUR/.test($('.plat-right .pl-ots').textContent), [otn, $('.plat-right .pl-ots').textContent]);
      otr[2].querySelector('[data-othide]').click(); await W(300);
      check('...its eye hides that drawing, the row dimmed', DW.list[0].hidden === true && document.querySelectorAll('.plat-right .pl-otb .stpr-otr')[2].classList.contains('off'));
      document.querySelectorAll('.plat-right .pl-otb .stpr-otr')[2].querySelector('[data-othide]').click(); await W(200);
      document.querySelectorAll('.plat-right .pl-otb .stpr-otr')[1].querySelector('[data-otsel]').click(); await W(300);
      check('...a row selects its drawing, lit in the list', DW.sel === 1 && document.querySelectorAll('.plat-right .pl-otb .stpr-otr')[1].classList.contains('on'));
      // the open icon closes the column: the chart takes the room
      rb('ot').click(); await W(600);
      var cw2 = $('#stpr-cw').getBoundingClientRect().width; saved = {}; try { saved = JSON.parse(localStorage.getItem('st_plat') || '{}'); } catch (e) {}
      check('the open panel\'s icon closes the column; the chart takes the room', win.classList.contains('pl-nor') && !$('.plat-rail .pl-rb.on') && getComputedStyle($('.plat-right')).display === 'none' && cw2 > cw0 + 250 && saved.pn === '', [cw0, cw2, saved.pn]);
      rb('ch').click(); await W(900);
      check('...opening Chat clears its count', bd.hidden);
      for (k = 0; k < 15 && !atEnd(); k++) await W(200);
      check('...and it opens at the latest message again', atEnd(), [msgs.scrollTop, msgs.clientHeight, msgs.scrollHeight]);
      DW.list = []; DW.sel = null; P._render();
      // Community: the chat goes home, and comes back
      document.querySelector('.tab[data-page="community"]').click(); await W(2200);
      var pc = document.getElementById('page-community');
      check('opening Community takes the chat back there', root() && pc.contains(root()) && !root().classList.contains('dcx-plat') && !root().classList.contains('dcx-embed'), root() && root().parentNode && root().parentNode.id);
      document.querySelector('.tab[data-page="livecharts"]').click(); await W(2600);
      check('...and Charts has it again, the panel that was open', root() && $('.plat-right > .pl-ch').contains(root()) && root().classList.contains('dcx-plat') && rb('ch').classList.contains('on'), root() && root().className);
      // the light theme: the panel follows it
      $('.plat-top [data-pltheme]').click(); await W(900);
      var bgc = getComputedStyle(root()).backgroundColor, inp = document.getElementById('dcx-input'), ic = inp && getComputedStyle(inp).color;
      check('the light theme: the chat goes light with the platform', /255, 255, 255/.test(bgc) && ic && /19, 23, 34/.test(ic), [bgc, ic]);
      var acts = $('#dcx-root .dcx-actions'), comp2 = $('#dcx-root .dcx-composer');
      check('...its hover toolbar light too', acts && /255, 255, 255/.test(getComputedStyle(acts).backgroundColor) && /240, 243, 250/.test(getComputedStyle(comp2).backgroundColor), acts && [getComputedStyle(acts).backgroundColor, getComputedStyle(comp2).backgroundColor]);
      // for the screenshots: drawings back on the chart
      DW.list = [{ type: 'hline', price: +(px + 0.0010).toFixed(5) }, { type: 'rect', a: { t: B[B.length - 20].time, price: px + 0.0005 }, b: { t: B[B.length - 10].time, price: px - 0.0005 } }, { type: 'trend', a: { t: B[B.length - 30].time, price: px }, b: { t: B[B.length - 5].time, price: px + 0.0008 } }];
      P._render();
      window.__pcShot = 'light';
    } else {
      var chb = $('.ph-icons .ph-chb'); if (chb) { var phb0 = $('.ph-bar'), cr0 = chb.getBoundingClientRect(), br0 = phb0.getBoundingClientRect(); if (cr0.right > br0.right) phb0.scrollLeft += cr0.right - br0.right + 40; await W(300); }   // the toolbar swiped to it (29 Oct 2026)
      check('a phone: Chat in the bottom toolbar, on screen (swiped to on a narrow one)', !!chb && chb.getBoundingClientRect().width > 20 && chb.getBoundingClientRect().right <= innerWidth, chb && [Math.round(chb.getBoundingClientRect().right), Array.prototype.map.call(document.querySelectorAll('.ph-bar > *, .ph-icons > *'), function (x) { var r = x.getBoundingClientRect(); return (x.className || x.id || x.tagName).toString().slice(0, 14) + ':' + Math.round(r.left) + '-' + Math.round(r.right); }), getComputedStyle(document.querySelector('.ph-bar')).paddingLeft]);
      // the exit tile never over the chart's name and O H L C, on its side too (28 Oct 2026), chat closed or open
      var clearOf = function () { var ex = $('.ph-exit'), er = ex && ex.offsetParent ? ex.getBoundingClientRect() : null; if (!er) return true;
        return ['.pl-nm', '.stpr-ohlc'].every(function (sl) { var e = $('#stpr-win ' + sl), q = e && e.getBoundingClientRect(); return !q || !q.width || q.right <= er.left || q.left >= er.right || q.bottom <= er.top || q.top >= er.bottom; }); };
      check('the exit tile clear of the chart\'s name and O H L C', clearOf(), [$('#stpr-win .pl-nm') && Math.round($('#stpr-win .pl-nm').getBoundingClientRect().left)]);
      chb.click(); await W(400);
      await W(400); check('...and with the chat open', clearOf());
      for (k = 0; k < 40 && !(root() && root().classList.contains('dcx-plat')); k++) await W(250);
      await W(700);
      var sh = $('.ph-chs'), shr = sh && sh.getBoundingClientRect(), land = innerWidth > innerHeight, wr2 = win.getBoundingClientRect();
      // Nestor, 28 Oct 2026: "it should only take half of the screen not most of it"; on its side "just take part of the right side of the screen"
      if (!land) check('...tapping it slides the chat up over the lower half, the chart above it', win.classList.contains('ph-chaton') && shr && Math.abs(shr.top - (wr2.top + wr2.height / 2)) <= 4 && Math.abs(shr.bottom - wr2.bottom) <= 1 && root() && sh.contains(root()), shr && [Math.round(shr.top), Math.round(shr.bottom), Math.round(wr2.height)]);
      else check('...on its side: a panel at the right (320-420 px, about 40%), full height, the chart on the left', win.classList.contains('ph-chaton') && shr && Math.abs(shr.right - wr2.right) <= 1 && shr.width >= 319 && shr.width <= 421 && shr.width <= wr2.width * 0.46 && Math.abs(shr.top - wr2.top) <= 1 && Math.abs(shr.bottom - wr2.bottom) <= 1 && root() && sh.contains(root()), shr && [Math.round(shr.left), Math.round(shr.width), Math.round(shr.top), Math.round(shr.bottom)]);
      if (land) { await W(400); var pe = P._panes()[0] && P._panes()[0].el.getBoundingClientRect();
        check('...the chart beside it, its price scale in view (not under the panel)', pe && pe.right <= shr.left + 1 && pe.width > 300, pe && [Math.round(pe.right), Math.round(shr.left)]); }
      var hd = $('.ph-chh'), hr = hd && hd.getBoundingClientRect(), ex = $('.ph-exit'), er = ex && ex.offsetParent ? ex.getBoundingClientRect() : null;
      check('...nothing over its header (the exit tile clear of it)', hr && (!er || er.right <= hr.left || er.left >= hr.right || er.bottom <= hr.top || er.top >= hr.bottom), [hr && [Math.round(hr.left), Math.round(hr.top)], er && [Math.round(er.left), Math.round(er.top), Math.round(er.right), Math.round(er.bottom)]]);
      var cp2 = $('#dcx-root .dcx-composer'), cq2 = cp2 && cp2.getBoundingClientRect();
      check('...the message box on screen at its foot', cq2 && cq2.bottom <= innerHeight && cq2.bottom >= shr.bottom - 80 && cq2.width > 260, cq2 && [cq2.bottom, cq2.width]);
      var ms = sh.querySelector('.dcx-msgs');
      check('...at the newest message', ms && (ms.scrollHeight <= ms.clientHeight + 2 || ms.scrollTop + ms.clientHeight >= ms.scrollHeight - 4), ms && [ms.scrollTop, ms.clientHeight, ms.scrollHeight]);
      var ta = cp2 && cp2.querySelector('textarea, input, [contenteditable="true"]');
      if (ta && !land) {
        ta.focus(); await W(500); var tr2 = sh.getBoundingClientRect();
        check('...typing: the sheet goes taller (room above the keyboard)', win.classList.contains('ph-chkb') && tr2.top < wr2.top + wr2.height * 0.15, [win.className.indexOf('ph-chkb') >= 0, Math.round(tr2.top)]);
        ta.blur(); await W(500); var tr3 = sh.getBoundingClientRect();
        check('...and back to half when the box is left', !win.classList.contains('ph-chkb') && Math.abs(tr3.top - (wr2.top + wr2.height / 2)) <= 4, Math.round(tr3.top));
      }
      // the computer's side panels as sheets too (29 Oct 2026), placed as the chat is: over the lower half with the toolbar under it; on its side a panel at the right
      $('[data-phchatx]').click(); await W(400);
      $('.ph-icons [data-phpn="wl"]').click(); await W(600);
      var pq2 = $('.ph-pnl').getBoundingClientRect(), bt2 = $('.ph-bar').getBoundingClientRect().top;
      if (!land) check('the Watchlist button: its panel over the lower half, the toolbar left under it', win.classList.contains('ph-pnon') && pq2.top >= wr2.top + wr2.height * 0.35 && Math.abs(pq2.bottom - bt2) <= 1 && pq2.width >= innerWidth - 1, [Math.round(pq2.top), Math.round(pq2.bottom), Math.round(bt2)]);
      else { await W(300); var pe2 = P._panes()[0] && P._panes()[0].el.getBoundingClientRect();
        check('the Watchlist button: on its side a panel at the right (320-420 px), down to the toolbar, the chart beside it', win.classList.contains('ph-pnon') && Math.abs(pq2.right - wr2.right) <= 1 && pq2.width >= 319 && pq2.width <= 421 && Math.abs(pq2.top - wr2.top) <= 1 && Math.abs(pq2.bottom - bt2) <= 1 && pe2 && pe2.right <= pq2.left + 1,
          [Math.round(pq2.left), Math.round(pq2.width), Math.round(pq2.top), Math.round(pq2.bottom), Math.round(bt2), pe2 && Math.round(pe2.right)]); }
      $('[data-phpnx]').click(); await W(400);
      chb.click(); await W(1500);
      window.__pcShot = 'phone';
    }
    check('no script errors', !errs.length, errs.slice(0, 4));
  } catch (e) { results.push({ name: 'the test ran', ok: false, got: String(e && e.stack || e) }); }
  return JSON.stringify(results);
})()
