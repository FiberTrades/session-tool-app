// End-to-end test (Nestor, 22 Dec 2026: "some kind of notifications bell icon on the main app screen to keep visible any notification").
// Run: python tests/browser_test.py tests/bell_e2e.js
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 200 && !(window.__stBell && window.__stSB && window.__stLC); i++) await W(100);
    await W(1200); try { STCloud.getData()._tourDoneV1 = true; } catch (e) {}
    document.querySelectorAll('[class^="st-tour"]').forEach(function (e) { e.remove(); });
    var $ = function (s) { return document.querySelector(s); }, btn = $('#nb-btn');
    ok('signed out: no bell', getComputedStyle(btn).display === 'none');
    // a stand-in table, filtered as the app asks
    var DB = [], updates = [], realFrom = window.__stSB.from.bind(window.__stSB);
    var ago = function (h) { return new Date(Date.now() - h * 3600000).toISOString(); };
    var add = function (h, kind, body, ref, title, read) { DB.push({ id: DB.length + 1, at: ago(h), kind: kind, title: title || '', body: body, ref: ref || {}, read_at: read ? ago(h) : null }); };
    var table = function () {
      var f = [], lim = 1e9, head = false, up = null, o = {};
      var run = function () { var r = DB.filter(function (x) { return f.every(function (g) { return g(x); }); }).sort(function (a, b) { return a.at < b.at ? 1 : -1; });
        if (up) { updates.push(r.length); r.forEach(function (x) { Object.assign(x, up); }); return { error: null }; }
        return head ? { count: r.length, data: null, error: null } : { data: r.slice(0, lim).map(function (x) { return Object.assign({}, x); }), error: null }; };
      o.select = function (c, p) { head = !!(p && p.head); return o; }; o.update = function (p) { up = p; return o; }; o.order = function () { return o; }; o.eq = function (k, v) { if (k === 'kind') f.push(function (x) { return x.kind === v; }); return o; };
      o.is = function (k) { f.push(function (x) { return x[k] == null; }); return o; }; o.lt = function (k, v) { f.push(function (x) { return x[k] < v; }); return o; };
      o.limit = function (n) { lim = n; return o; }; o.then = function (a, b) { return Promise.resolve(run()).then(a, b); }; return o; };
    var weekAsk = [];
    window.__stSB.from = function (t) { if (t === 'member_notifications') return table(); if (t === 'weekly_summaries') { var c = { select: function () { return c; }, is: function (k) { weekAsk.push(k); return c; }, order: function () { return c; }, limit: function () { return Promise.resolve({ data: [] }); } }; weekAsk.push('ask'); return c; } return realFrom(t); };
    STCloud.getData().settings.newsSeen = '9999-01-01'; window.__stWhatsNew.paint();   // no update waiting: it opens on Notifications (whatsnew_e2e has the other way)
    var D = STCloud.getData(); D.currentSeries.push({ id: 'bt1', accountId: (D.accounts[0] || {}).id, symbol: 'EUR/USD', type: 'Buy', result: 'Win', r: 2, pips: 20, mt5Ticket: 700100200, date: new Date().toISOString() });
    add(0.01, 'trade', 'Target hit on your EURUSD long: +£500.00 · +2.0R', { rule: 'tr_tp', ticket: '700100200', sym: 'EURUSD' });
    add(0.02, 'alert', 'EUR/USD crossed 1.08500 <b>x</b>', { sym: 'EURUSD' }, 'Price alert');
    add(0.03, 'nudge', 'That trade is outside your session.', { rule: 'outside', ticket: '999888777', sym: 'XAUUSD' });
    add(26, 'cloud', 'Signed in again.', {}, 'Cloud MT5 123 is running again', true);
    add(50, 'weekly', 'Best trade on Tuesday.', {}, 'Your week', true);
    add(51, 'news', 'USD red news in 15 minutes.', { rule: 'news_soon' }, '', true);
    for (i = 0; i < 45; i++) add(80 + i, 'trade', 'Older ' + i, { rule: 'tr_be' }, '', true);
    window.currentUser = { id: '00000000-0000-0000-0000-000000000009', email: 'someone@example.com' };
    window.__stBell.tick(); await W(500);
    var tv = $('#econ-bloomberg-btn'); tv.hidden = false; await W(200);
    var n = btn.querySelector('.nb-n'), g = tv.getBoundingClientRect(), b = btn.getBoundingClientRect();
    ok('signed in: the bell shows 3 new', !btn.hidden && n.textContent === '3' && !n.hidden, n.textContent);
    ok('it sits just before Bloomberg TV, on its line, at the right', g.left >= b.right - 1 && g.left - b.right < 24 && Math.abs(g.right - $('.brand-row').getBoundingClientRect().right) < 1.5 && Math.abs((b.top + b.height / 2) - (g.top + g.height / 2)) < 2, [b.right, g.left, g.top, b.top]);
    var ink = [].map.call(btn.querySelectorAll('svg path'), function (p) { return p.getBoundingClientRect(); }), bb = btn.getBoundingClientRect(), my = (Math.min(ink[0].top, ink[1].top) + Math.max(ink[0].bottom, ink[1].bottom)) / 2, mx = (ink[0].left + ink[0].right) / 2;
    ok('the bell is drawn in the middle of its box', Math.abs(my - bb.top - bb.height / 2) < 0.3 && Math.abs(mx - bb.left - bb.width / 2) < 0.3, [mx - bb.left, my - bb.top]);
    var c1 = getComputedStyle(btn), c2 = getComputedStyle(tv), c3 = getComputedStyle($('.scope-picker-btn'));
    ok('in a box like the ones beside it: same height, line and corners', [c2, c3].every(function (c) { return c.height === c1.height && c.borderTopColor === c1.borderTopColor && c.borderTopWidth === c1.borderTopWidth && c.borderTopLeftRadius === c1.borderTopLeftRadius; }), [c1.height, c2.height, c3.height, c1.borderTopLeftRadius, c3.borderTopLeftRadius]);
    tv.hidden = true; await W(200); ok('the TV open (its button gone): the bell takes the right end', Math.abs(btn.getBoundingClientRect().right - $('.brand-row').getBoundingClientRect().right) < 1.5, btn.getBoundingClientRect().right); tv.hidden = false;
    btn.click(); await W(300);
    var pop = $('#nb-pop'), rs = function () { return [].slice.call(pop.querySelectorAll('.nb-row')); };
    if (innerWidth > 560) {
      var mid = function () { var p = pop.getBoundingClientRect(); return Math.abs((p.left + p.right) / 2 - document.documentElement.clientWidth / 2) < 9 && Math.abs((p.top + p.bottom) / 2 - innerHeight / 2) < 1.5 && p.width === 520; };
      var h0 = pop.offsetHeight; ok('it opens in the middle of the app, 520 wide', mid(), pop.getBoundingClientRect().toJSON());
      pop.querySelector('[data-nbv="w"]').click(); await W(300); ok("What's new: same place, same size", mid() && pop.offsetHeight === h0, pop.offsetHeight); pop.querySelector('[data-nbv="n"]').click(); await W(200);
    } else {
      var gap = function () { return pop.getBoundingClientRect().top - btn.getBoundingClientRect().bottom; };
      ok('phone: under the bell, the width of the screen', Math.abs(gap() - 8) < 1.5 && Math.abs(pop.getBoundingClientRect().left - 12) < 1 && Math.abs(pop.offsetWidth - innerWidth + 24) < 1, [gap(), pop.offsetWidth]);
    }
    var bg = $('#nb-bg'), bs = getComputedStyle(bg), ms = getComputedStyle($('#settings-modal-bg')), br = bg.getBoundingClientRect();
    ok('the app behind dims and blurs as behind Settings', !bg.hidden && bs.backgroundColor === ms.backgroundColor && bs.backdropFilter === ms.backdropFilter && br.width >= document.documentElement.clientWidth && document.elementFromPoint(5, innerHeight - 5) === bg, [bs.backgroundColor, bs.backdropFilter]);
    var wh = function (el) { var e = new WheelEvent('wheel', { deltaY: 100, bubbles: true, cancelable: true }); el.dispatchEvent(e); return e.defaultPrevented; };
    ok('the page holds still, the list still scrolls', wh(bg) && wh(pop.querySelector('.nb-head')) && !wh(pop.querySelector('.nb-row')));
    ok('the list: newest first, 40 of them, days as headings', rs().length === 40 && /Target hit/.test(rs()[0].textContent) && pop.querySelector('.nb-day').textContent.length > 3 && pop.querySelectorAll('.nb-day').length >= 3, [rs().length, pop.querySelectorAll('.nb-day').length]);
    ok('opening it reads them: the count goes, the 3 new keep a dot', n.hidden && updates[0] === 3 && pop.querySelectorAll('.nb-row.new').length === 3, [updates, pop.querySelectorAll('.nb-row.new').length]);
    ok('words from outside stay words (no HTML)', !pop.querySelector('.nb-t b b') && /<b>x<\/b>/.test(rs()[1].textContent), rs()[1].innerHTML.slice(-200));
    var pr = pop.getBoundingClientRect(); ok('the list is all on screen', pr.left >= 0 && pr.right <= innerWidth && pr.bottom <= innerHeight && pr.height > 200, [pr.left, pr.right, pr.bottom, innerWidth, innerHeight]);
    pop.querySelector('.nb-more').click(); await W(300);
    ok('Show older brings the rest, then goes', rs().length === 51 && !pop.querySelector('.nb-more'), rs().length);
    // what each opens
    var charts = [], realOpen = window.__stLC.open, realAll = window.__stLcAllowed; window.__stLC.open = function (o) { charts.push(o.sym); }; window.__stLcAllowed = function () { return true; };
    rs()[0].click(); await W(400);
    ok('a trade alert opens that trade', pop.hidden && $('#edit-trade-modal-bg').classList.contains('show'), $('#edit-trade-modal-bg').className);
    $('#edit-trade-modal-bg').classList.remove('show');
    var tapRow = async function (k) { btn.click(); await W(200); rs()[k].click(); await W(500); };
    await tapRow(1); ok('a price alert opens that chart', charts.join() === 'EURUSD', charts);
    await tapRow(2); ok('a trade not in the journal yet opens its chart', charts.join() === 'EURUSD,XAUUSD', charts);
    await tapRow(3); await W(400); ok('cloud MT5 opens Settings, Accounts', !!$('.settings-nav-item[data-section="accounts"].active') && !!$('#settings-modal-bg.show'), $('#settings-modal-bg').className);
    $('#settings-modal-close').click(); await W(300);
    window.__stJournalPulled = true; await W(1600); weekAsk.length = 0;   // the app's own first look has gone by
    await tapRow(4); ok('the weekly summary opens its card again, read or not', $('.tab.active').dataset.page === 'bias' && weekAsk.join() === 'ask', weekAsk);
    await tapRow(5); ok('news opens the calendar', $('.tab.active').dataset.page === 'bias' && !$('#econ-calendar').classList.contains('econ-collapsed'));
    var F = function (k) { return pop.querySelector('[data-nbf="' + k + '"]'); };
    btn.click(); await W(200); F('nudge').click(); await W(300);
    ok('the Nudges button: only nudges, its button lit', rs().length === 1 && /outside your session/.test(rs()[0].textContent) && F('nudge').getAttribute('aria-pressed') === 'true' && F('').getAttribute('aria-pressed') === 'false', rs().length);
    F('trade').click(); await W(300); pop.querySelector('.nb-more').click(); await W(300);
    ok('Trades, then Show older: all 46, trades only', rs().length === 46 && !/red news/.test(pop.textContent), rs().length);
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); await W(300); btn.click(); await W(200);
    ok('opened again it starts at All', F('').getAttribute('aria-pressed') === 'true' && rs().length === 40, rs().length);
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); await W(100);
    btn.click(); await W(200); ok('opened again: nothing marked new', !pop.querySelector('.nb-row.new'));
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); ok('Esc closes it', pop.hidden);
    btn.click(); await W(100); bg.click(); ok('a press on the dimmed app closes both', pop.hidden && bg.hidden);
    btn.click(); await W(100); document.body.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); ok('a press outside closes it', pop.hidden);
    add(0, 'trade', 'New one', {}); await window.__stBell.load(); ok('one more arrives: 1', n.textContent === '1' && !n.hidden, n.textContent);
    document.body.classList.add('mentor-viewing'); ok("a mentor's view has no bell", getComputedStyle(btn).display === 'none'); document.body.classList.remove('mentor-viewing');
    document.documentElement.lang = 'es'; DB.length = 0; await window.__stBell.load(); btn.click(); await W(200);
    ok('empty, in Spanish', /Aún no hay nada/.test(pop.textContent) && /NotificacionesTodo|Notificaciones.*Todo.*Operaciones.*Avisos.*Alertas.*Noticias/.test(pop.textContent) && n.hidden, pop.textContent);
    var nn = pop.querySelector('.nb-none').getBoundingClientRect(), nl = pop.querySelector('.nb-list').getBoundingClientRect(); ok('PC: the empty message sits in the middle of the list', innerWidth <= 560 || (Math.abs((nn.left + nn.right) / 2 - (nl.left + nl.right) / 2) < 2 && Math.abs((nn.top + nn.bottom) / 2 - (nl.top + nl.bottom) / 2) < 45), [nn.top, nn.bottom, nl.top, nl.bottom]);
    ok('the cloud messages have Spanish too', /no pudo iniciar sesión \(cuenta no válida\)/.test(window.__stCloudMsg('MT5 could not sign in (Invalid account): check the login, password and server, then remove and add the account again.')) && /dejó de responder/.test(window.__stCloudMsg('The EA stopped answering; MT5 is being started again.')) && /servidor X-Y\. Comprueba/.test(window.__stCloudMsg('MT5 has not reached the server X-Y yet. Check it is written exactly as your broker shows it (in MT5: File > Login to Trade Account), then remove the account and add it again.'))); document.documentElement.lang = 'en';
    window.currentUser = null; window.__stBell.tick(); ok('signed out again: the bell and its list go', btn.hidden && pop.hidden);
    window.__stSB.from = realFrom; window.__stLC.open = realOpen; window.__stLcAllowed = realAll;
  } catch (e) { ok('test ran', false, String(e && e.stack || e)); }
  return out;
})()
