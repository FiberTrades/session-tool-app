// End-to-end test (Nestor, 25 Dec 2026: "cant you build the economic squawk and the headlines? we can have it with sound and also by displaying a bar like
// the ticker perhaps below the ticker"; then "on a line like the ticker going and moving across the app ... red ... hide after no more news"). Headlines and the speech engine are stand-ins; nothing is read from or written to the server.
// Run: python tests/browser_test.py tests/squawk_e2e.js   (E2E_MOBILE=375x812, E2E_SIZE=1500x940)
(async function () {
  var W = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); }, $ = function (id) { return document.getElementById(id); };
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    for (var i = 0; i < 200 && !(window.__stSquawk && window.__stSB && $('squawk-bar') && typeof saveData === 'function'); i++) await W(100);
    await W(1200); document.querySelectorAll('.stc-gate').forEach(function (g) { g.classList.remove('open'); });
    var Q = window.__stSquawk, bar = $('squawk-bar'), txt = function () { return $('sq-line').getAttribute('aria-label') || ''; };
    window.currentUser = null; Q.tick(); await W(100); ok('signed out: no bar', bar.hidden);
    var now = Date.now(), iso = function (ms) { return new Date(ms).toISOString(); }, db = [
      { id: 2, src: 'Federal Reserve', url: 'https://www.federalreserve.gov/x', at: iso(now - 50 * 60000), created_at: iso(now - 49 * 60000), hot: false, en: 'Fed releases <b>minutes</b> of the October meeting', es: 'La Fed publica las actas de octubre' },
      { id: 1, src: 'ECB', url: 'javascript:alert(1)', at: iso(now - 3 * 3600000), created_at: iso(now - 3 * 3600000), hot: false, en: 'ECB keeps its rates unchanged', es: 'El BCE mantiene los tipos' }];
    var real = window.__stSB.from.bind(window.__stSB);
    try { localStorage.removeItem('st_sq_gone'); } catch (e) {}
    data.settings.squawkIntro = 1;   // the introduction has its own checks at the end
    window.__stSB.from = function (t) { if (t !== 'squawk_lines') return real(t); var min = 0, q = { select: function () { return q; }, order: function () { return q; }, limit: function () { return q; }, neq: function () { return q; }, gt: function (c, v) { min = v; return q; }, then: function (a, b) { return Promise.resolve({ data: db.filter(function (x) { return x.id > min; }), error: null }).then(a, b); } }; return q; };
    window.currentUser = { id: '00000000-0000-0000-0000-0000000000a7', email: 'member@example.com' };
    var keep = data._calendarCache, base = Math.ceil(now / 60000) * 60000;
    var ev = function (o) { return Object.assign({ country: 'USD', impact: 'High', isTimed: true, timeStr: '1:30pm', forecast: '', previous: '', actual: '' }, o, { when: iso(o.when) }); };
    var cpi = ev({ title: 'CPI y/y', when: base - 4 * 60000, forecast: '2.9%', previous: '3.0%' }), soon = ev({ title: 'ISM Manufacturing PMI', when: now + 4.6 * 60000, forecast: '48.9', previous: '-0.3' });
    data._calendarCache = { events: [ev({ title: 'GDP m/m', country: 'GBP', impact: 'Medium', when: base - 2 * 3600000, forecast: '0.2%', actual: '0.1%' })], fetchedAt: now };
    Q.tick(); await Q.pull(); await W(200);
    ok('nothing new: no bar', bar.hidden && Q.lines().length === 3, [bar.hidden, Q.lines().length]);
    var add = db.pop.bind(db), fresh = function (id, en, o) { db.unshift(Object.assign({ id: id, src: 'Federal Reserve', url: 'https://www.federalreserve.gov/z', at: iso(Date.now()), created_at: iso(Date.now()), hot: false, en: en, es: 'ES ' + en }, o || {})); };
    document.dispatchEvent(new PointerEvent('pointermove', { bubbles: true })); fresh(3, 'Fed <b>leaves</b> rates unchanged'); await Q.pull(); await W(50);
    ok('news while the mouse is moving: the page does not jump under it yet', bar.hidden);
    await W(1000); Q.tick(); await W(100);
    var tk = $('ticker-bar'), r = bar.getBoundingClientRect();
    ok('signed in: the bar shows, looking as tall as the ticker, right under it', !bar.hidden && !tk.hidden && Math.abs(tk.getBoundingClientRect().height - 4 - r.height) < 0.5 && (tk.hidden || Math.abs(r.top - tk.getBoundingClientRect().bottom) <= 1), [bar.hidden, r.height, r.top, tk.getBoundingClientRect().bottom]);
    ok('...edge to edge, and the page is not wider for it', Math.abs(r.width - document.documentElement.clientWidth) <= 1 && document.documentElement.scrollWidth <= innerWidth + 1, [r.width, document.documentElement.scrollWidth]);
    ok('only what is new is on it, its marks shown as text', txt() === 'Fed <b>leaves</b> rates unchanged' && !$('sq-line').querySelector('b'), txt());
    ok('red', getComputedStyle(bar).backgroundColor === 'rgb(185, 28, 28)', getComputedStyle(bar).backgroundColor);
    // a news channel's banner (30 Dec 2026: "when only 1 news in squawk why is it displayed multiple times?")
    ok('what has just landed is announced across the whole bar first', bar.querySelector('.sq-sting') && bar.querySelector('.sq-sting').textContent === 'Breaking news', bar.innerHTML.slice(0, 200));
    await W(2100); ok('...then: a white tag, the headline once, its source and time', !bar.querySelector('.sq-sting') && document.querySelectorAll('.sq-i').length === 1 && $('sq-ex').textContent === 'Breaking' && getComputedStyle($('sq-ex')).backgroundColor === 'rgb(255, 255, 255)' && /^Federal Reserve · \d\d:\d\d$/.test($('sq-meta').textContent), [document.querySelectorAll('.sq-i').length, $('sq-ex').textContent, $('sq-meta').textContent]);
    var it = document.querySelectorAll('.sq-i');
    ok('each is a link to the page it came from, in a new tab', it[0].tagName === 'A' && it[0].href === 'https://www.federalreserve.gov/z' && it[0].target === '_blank' && /noopener/.test(it[0].rel) && /Open the source: Federal Reserve/.test(it[0].title), it[0].outerHTML);
    ok('only the line, its X and the logo: no arrow, no list', !$('sq-more') && !$('sq-list') && bar.querySelectorAll('button').length === 2 && Math.round($('sq-ex').getBoundingClientRect().left) === 0);
    ok('a bad address is never a link', !/javascript:/i.test(bar.innerHTML));
    // a new headline
    db.unshift({ id: 6, src: 'White House', url: 'https://www.whitehouse.gov/x', at: iso(Date.now()), created_at: iso(Date.now()), hot: true, en: 'White House sets 25% tariff on steel imports', es: 'La Casa Blanca fija un arancel del 25% al acero' });
    await Q.pull(); await W(100); ok('a new headline: first on the line', /^White House sets 25% tariff.*leaves/.test(txt()), txt());
    var on1 = function () { var e = document.querySelector('.sq-i:not(.bye)'); return e ? e.textContent : ''; }; ok('...it cuts in at once, announced', /^White House/.test(on1()) && !!bar.querySelector('.sq-sting'), on1());
    await W(600); ok('...one at a time', document.querySelectorAll('.sq-i').length === 1);
    for (i = 0; i < 90 && !/leaves/.test(on1()); i++) await W(200); ok('the two take turns', /leaves/.test(on1()), on1());
    db.unshift({ id: 7, src: 'ECB', url: 'https://www.ecb.europa.eu/x', at: iso(Date.now() - 5 * 3600000), created_at: iso(Date.now()), hot: false, en: 'An older speech', es: 'Un discurso anterior' });
    await Q.pull(); await W(50); ok('one that is hours old is listed, not on the line', !/older/.test(txt()) && Q.lines().some(function (l) { return l.x === 'An older speech'; }), txt());
    // the calendar
    data._calendarCache.events.push(cpi, soon); Q.tick(); await W(100);
    ok('red news five minutes away: first on the line, with its forecast', /Now: US CPI y\/y \(forecast 2\.9%, previous 3\.0%\).*Coming up: US ISM Manufacturing PMI \(forecast 48\.9, previous -0\.3\)/.test(txt()), txt());
    for (i = 0; i < 130 && !/ISM/.test(on1()); i++) await W(200); ok('...in minutes and seconds, tagged Coming up', $('sq-ex').textContent === 'Coming up' && /^in \d:\d\d/.test($('sq-meta').textContent), [$('sq-ex').textContent, $('sq-meta').textContent]);
    cpi.actual = '3.1%'; Q.tick(); await W(100); ok('the figure cuts in: Just in, the number in bold', /US CPI y\/y 3\.1%/.test(on1()) && document.querySelector('.sq-i:not(.bye) b').textContent === '3.1%' && $('sq-ex').textContent === 'Just in', [on1(), $('sq-ex').textContent]); ok('the figure arrives: on the line with forecast and previous', /US CPI y\/y 3\.1% \(forecast 2\.9%, previous 3\.0%\)/.test(txt()), txt());
    ok('...and in the list', Q.lines().some(function (l) { return l.x === 'US CPI y/y 3.1% (forecast 2.9%, previous 3.0%)'; }), Q.lines().map(function (l) { return l.x; }));
    await W(1000); Q.tick(); await W(200); var ci = Array.from(document.querySelectorAll('.sq-i')).filter(function (x) { return /US CPI/.test(x.textContent); })[0], rs = data.settings.calendarFilters.dateRange; data.settings.calendarFilters.dateRange = 'today'; renderCalendarFromCache();
    var pin = data._calendarCache; Object.defineProperty(data, '_calendarCache', { configurable: true, enumerable: true, get: function () { return pin; }, set: function () {} });   // opening the calendar loads today's real one
    if (ci) ci.click(); var tl = []; for (i = 0; i < 22; i++) { await W(250); tl.push(document.querySelectorAll('.econ-event').length + (document.querySelector('.econ-event.expanded') ? 'x' : '')); } var er = document.querySelector('.econ-event.expanded'), eb = er && er.getBoundingClientRect();
    ok('a figure opens its own row in the calendar, on screen', !!ci && !!er && /CPI/.test(er.textContent) && !document.getElementById('econ-calendar').classList.contains('econ-collapsed') && eb.top > 0 && eb.bottom < innerHeight, [tl.join(' '), !!ci, er && er.textContent, eb && [eb.top, innerHeight], Array.from(document.querySelectorAll('.econ-event')).map(function (x) { return x.textContent.replace(/\s+/g, ' '); })]); data.settings.calendarFilters.dateRange = rs; window.scrollTo(0, 0); Object.defineProperty(data, '_calendarCache', { configurable: true, enumerable: true, writable: true, value: pin });
    var f0 = getCalendarFilters().countries.slice(); data.settings.calendarFilters.countries = ['EUR']; ok("only the countries picked in the calendar", !Q.lines().some(function (l) { return /CPI/.test(l.x); })); data.settings.calendarFilters.countries = f0;
    // FinancialJuice's wire (30 Dec 2026)
    fresh(40, 'US ISM Services PMI Actual 52.4 (Forecast 51.8, Previous 50.7)', { src: 'FinancialJuice', url: 'https://www.financialjuice.com/News/1/x.aspx' }); await Q.pull(); await W(100);
    ok('everyday news never takes the red banner from big news', !bar.classList.contains('sq-dk') && !/ISM Serv/.test(on1()) && /ISM Services/.test(txt()), [bar.className, on1()]);
    // three minutes on: the big ones have had their red time, all of it moves along on the dark line
    var RD0 = Date.now, ce0 = data._calendarCache.events; data._calendarCache.events = ce0.filter(function (e) { return e !== soon; }); Date.now = function () { return RD0() + 4 * 60000; }; Q.tick(); await W(300);
    var ms = function () { return Array.from(document.querySelectorAll('.sq-set:not(.bye) .sq-m')); }, pg = function () { return +($('sq-meta').textContent.split('/')[1] || 1); };
    var mv = function (t) { for (var n = 0, x; n < pg() + 1; n++) { x = ms().filter(function (y) { return y.textContent.indexOf(t) !== -1; })[0]; if (x) return x; Q.next(); } };
    ok('the dark line: black, a red tag, the big ones on it too', bar.classList.contains('sq-dk') && getComputedStyle(bar).backgroundColor === 'rgb(17, 17, 17)' && getComputedStyle($('sq-ex')).backgroundColor === 'rgb(185, 28, 28)' && $('sq-ex').textContent === 'News' && !!mv('White House sets') && !!mv('US CPI y/y 3.1%'), [bar.className, $('sq-ex').textContent, $('sq-meta').textContent, txt()]);
    var seenT = [], fits = true, lb = $('sq-line').getBoundingClientRect(); for (i = 0; i < pg(); i++) { ms().forEach(function (x) { seenT.push(x.textContent); }); if (ms().length > 1) fits = fits && ms()[ms().length - 1].offsetLeft + ms()[ms().length - 1].offsetWidth <= lb.width + 1; Q.next(); }
    ok('side by side, whole, each once, and all of them get their turn', fits && seenT.length === new Set(seenT).size && Q.lines().filter(function (l) { return l.fresh; }).length <= seenT.length && seenT.length >= 3 && (innerWidth < 600 || seenT.length > pg()), [fits, pg(), innerWidth, seenT, Q.lines().filter(function (l) { return l.fresh; }).map(function (l) { return l.x; })]);
    ok('it stands still', ms().length < 2 || !document.querySelector('.sq-set:not(.bye)').getAnimations().some(function (a) { return a.effect.getTiming().iterations === Infinity; }));
    if (pg() > 1) { var p0 = $('sq-meta').textContent; for (i = 0; i < 150 && $('sq-meta').textContent === p0; i++) await W(200); ok('...and the next ones take their turn by themselves', $('sq-meta').textContent !== p0, p0);
      bar.dispatchEvent(new PointerEvent('pointerenter', { pointerType: 'mouse' })); p0 = $('sq-meta').textContent; await W(10500); ok('the mouse over it holds them', $('sq-meta').textContent === p0, [p0, $('sq-meta').textContent]); bar.dispatchEvent(new PointerEvent('pointerleave', { pointerType: 'mouse' })); }
    ok('a figure from FinancialJuice reads like the calendar\'s, linked, its name off the bar', !!mv('ISM Serv') && /^\d\d:\d\dUS ISM Services PMI 52\.4forecast 51\.8, previous 50\.7$/.test(mv('ISM Serv').textContent) && !/FinancialJuice/.test(bar.textContent) && mv('ISM Serv').title === 'Open the source' && mv('ISM Serv').href.indexOf('https://www.financialjuice.com/News/1/') === 0, mv('ISM Serv') && mv('ISM Serv').outerHTML);
    data._calendarCache.events.push(ev({ title: 'ISM Services PMI', when: Date.now() - 60000, forecast: '51.8', actual: '52.4' })); Q.tick(); await W(100); ok('...once, when the calendar has the same number', (txt().match(/52\.4/g) || []).length === 1, txt()); data._calendarCache.events.pop();
    var tr0 = window.stTranslateText; window.stTranslateText = function (t) { return Promise.resolve('Traducido: ' + t); };
    db = db.filter(function (x) { return x.id !== 40; }); fresh(40.3, 'Fed cuts rates by 25bps', { src: 'FinancialJuice', url: 'https://www.financialjuice.com/News/3/x.aspx', es: '', hot: true }); await Q.pull(); await W(150); ok('a big one cuts in at once, on red, announced', !bar.classList.contains('sq-dk') && getComputedStyle(bar).backgroundColor === 'rgb(185, 28, 28)' && /^Fed cuts/.test(on1()) && !!bar.querySelector('.sq-sting'), [bar.className, on1()]); ok('...its own words', /^Fed cuts/.test(on1()) && !!bar.querySelector('.sq-sting'), on1());
    fresh(40.6, 'Alchera secures contract', { src: 'FinancialJuice', url: 'https://www.financialjuice.com/News/2/x.aspx', es: '' }); await Q.pull(); await W(150); ok('an everyday one waits for the red to end', !/^Alchera/.test(on1()), on1()); Date.now = function () { return RD0() + 7.5 * 60000; }; Q.tick(); await W(300);
    ok('an ordinary FinancialJuice headline: tagged News, no announcement across the bar', !!mv('Alchera') && $('sq-ex').textContent === 'News' && !bar.querySelector('.sq-sting'), [bar.className, $('sq-ex').textContent]);
    Q.next(); fresh(40.8, 'Another one lands', { src: 'FinancialJuice', url: 'https://www.financialjuice.com/News/5/x.aspx', es: '' }); await Q.pull(); await W(100); ok('a new one is shown at once, first on the line', ms()[0].textContent.indexOf('Another one lands') === 5, ms().map(function (x) { return x.textContent; }));
    window.__lang = 'es'; Q.tick(); await W(300); Q.tick(); await W(100); ok('...in Spanish through the free translator', /Traducido: Alchera secures contract/.test(txt()) && /Traducido: US ISM Services PMI 52\.4/.test(txt()), txt()); window.__lang = 'en'; window.stTranslateText = tr0; Date.now = RD0; data._calendarCache.events = ce0; Q.tick();
    window.__lang = 'es'; Q.tick(); await W(400); ok('Spanish', /A continuación: /.test(txt()) && /La Casa Blanca fija/.test(txt()), txt()); window.__lang = 'en';
    // pinned and hidden
    var st = function () { return parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--sticky-top')); }, s1 = st();
    document.body.style.setProperty('overflow', 'visible', 'important'); document.documentElement.style.setProperty('overflow-y', 'auto', 'important'); window.scrollTo(0, 600); await W(300); ok('pinned with the ticker while the page scrolls', bar.getBoundingClientRect().top >= -1 && bar.getBoundingClientRect().top < 60, [bar.getBoundingClientRect().top, tk.getBoundingClientRect().top, tk.className, getComputedStyle(bar).position, bar.className, getComputedStyle(bar).top, data.settings.tickerSticky, bar.parentElement.tagName, getComputedStyle(bar.parentElement).overflow]); window.scrollTo(0, 0); await W(200);
    await W(1000); Q.show(false); await W(100);
    ok('Switched off: gone, remembered, and the tabs move up', bar.hidden && data.settings.squawkOn === false && Math.round(s1 - st()) === Math.round(r.height), [bar.hidden, s1, st()]);
    db.unshift({ id: 41, src: 'ECB', url: 'https://www.ecb.europa.eu/y', at: iso(Date.now()), created_at: iso(Date.now()), hot: false, en: 'Hidden', es: 'Oculto' }); await Q.pull(); Q.tick(); ok('...and stays hidden', bar.hidden);
    $('ticker-open').click(); await W(150); ok('TradingView\'s logo opens the ticker page', $('tk-cats').offsetHeight > 0 && !$('sq-onoff').closest('.tk-card').offsetHeight); $('tk-tab-s').click(); ok('...and Squawk its own', !$('tk-cats').offsetHeight && $('sq-onoff').closest('.tk-card').offsetHeight > 0); var sw = $('sq-onoff'); ok('the switch in the ticker settings is off', !!sw && !sw.checked); sw.checked = true; sw.onchange(); await W(150);
    ok('...switched on: back', !bar.hidden && data.settings.squawkOn === true); $('ticker-settings-bg').classList.remove('show'); $('tk-tab-t').click(); $('sq-fj').click(); await W(100); var fj = $('sq-fj').getBoundingClientRect(), be = bar.getBoundingClientRect(); ok('FinancialJuice\'s logo at the right end opens the squawk page', $('ticker-settings-bg').classList.contains('show') && $('sq-onoff').closest('.tk-card').offsetHeight > 0 && !$('tk-cats').offsetHeight && Math.abs(fj.right - be.right) <= 1 && fj.width > 28 && fj.left >= $('sq-no').getBoundingClientRect().right - 1, [fj.left, fj.right, be.right]); $('ticker-settings-bg').classList.remove('show'); ok('no TradingView logo beside the news when the ticker is off', !$('ticker-logo').offsetWidth);
    await W(1000); data._calendarCache.events = []; Q.tick(); await W(300); var n0 = 0, what = [], mo = new MutationObserver(function (m) { n0 += m.length; m.forEach(function (x) { what.push(x.type + ' ' + (x.target.id || x.target.className || x.target.nodeName) + ' ' + (x.attributeName || '')); }); }); mo.observe(bar, { childList: true, subtree: true, attributes: true, characterData: true }); await W(4000); mo.disconnect(); ok('idle, it repaints nothing', n0 <= 12, what);
    // half an hour on
    var RD = Date.now; Date.now = function () { return RD() + 39 * 60000; }; Q.tick(); await W(200); ok('no more news: the bar goes away', bar.hidden && Math.round(s1 - st()) === Math.round(r.height), [bar.hidden, txt()]); Date.now = RD;
    // told at once by the server
    fresh(42, 'ECB cuts rates by 25 basis points'); Q.hear(); for (i = 0; i < 25 && !/ECB cuts/.test(txt()); i++) await W(100);
    ok('the server says there is news: read and shown within a second or two', /ECB cuts rates/.test(txt()), txt());
    // the X (30 Dec 2026)
    var no = $('sq-no'), nb = no.getBoundingClientRect(), bb = bar.getBoundingClientRect(), mb = $('sq-meta').getBoundingClientRect(); s1 = st();
    ok('the X: at the end of the banner, on screen, clear of the time, easy to press', nb.width >= 40 && nb.height >= 32 && nb.right <= bb.right + .5 && mb.right <= nb.left + .5 && /Dismiss/.test(no.title), [nb, mb]);
    document.dispatchEvent(new PointerEvent('pointermove', { bubbles: true })); no.click(); await W(50); ok('...pressed: gone at once, and the page moves up', bar.hidden && Math.round(s1 - st()) === Math.round(bb.height), [bar.hidden, s1, st()]);
    await W(1000); Q.tick(); await W(100); ok('...and stays gone, still switched on', bar.hidden && data.settings.squawkOn !== false && JSON.parse(localStorage.getItem('st_sq_gone')).indexOf('n42') !== -1, txt());
    fresh(43.5, 'Brand new headline', { id: 44, src: 'FinancialJuice', url: 'https://www.financialjuice.com/News/4/x.aspx' }); await Q.pull(); await W(1000); Q.tick(); await W(100);
    ok('...back with the next headline, that one only', !bar.hidden && txt() === 'Brand new headline', txt());
    // nothing on
    db = []; Date.now = function () { return RD() + 40 * 60000; }; Q.tick(); await W(1200); Q.tick(); await W(100); ok('nothing on again', bar.hidden, txt()); Date.now = RD;
    // found without being told (25 Dec 2026): the line introduces itself once; its options are in Settings > Session
    delete data.settings.squawkIntro; await W(1000); Date.now = function () { return RD() + 80 * 60000; }; Q.tick(); $('onboarding-modal-bg').classList.add('show'); Q.intro(); await W(100); ok('no introduction over the welcome window', bar.hidden); document.querySelectorAll('.modal-bg.show').forEach(function (m) { m.classList.remove('show'); }); Q.intro(); await W(200);
    ok('the first time, the line introduces itself, marked NEW', !bar.hidden && $('sq-ex').textContent === 'New' && /appear here/.test(txt()), [bar.hidden, $('sq-ex').textContent, txt(), Array.from(document.querySelectorAll('.modal-bg.show, .stc-gate.open')).map(function (x) { return x.id || x.className; }), document.visibilityState, data.settings.squawkIntro, !!window.currentUser]);
    document.querySelector('.sq-i').click(); await W(300); await W(1500); ok('...pressed: its settings open, and it never introduces itself again', $('settings-modal-bg').classList.contains('show') && data.settings.squawkIntro === 1 && $('sq-ex').hidden, txt()); $('settings-modal-bg').classList.remove('show'); fresh(43, 'Fed speaks'); await Q.pull(); await W(1200); Q.tick(); await W(100);
    Q.settings(); await W(1500); var sq = $('set-squawk').getBoundingClientRect();
    ok('Settings opens on the squawk, showing how things are', $('settings-modal-bg').classList.contains('show') && sq.height > 0 && sq.top > 0 && sq.bottom < innerHeight && $('set-sq-on').checked, [sq.top, sq.bottom, innerHeight]);
    $('set-sq-on').click(); await W(50); ok('...and its switch works', data.settings.squawkOn === false && bar.hidden); $('set-sq-on').click(); Date.now = RD;
    ok('no voice and no example anywhere', !$('sq-voice') && !$('sq-vonoff') && !$('set-sq-voice') && !$('sq-demo') && !$('set-sq-demo') && !Q.setVoice);
    data._calendarCache = keep;
  } catch (e) { out.push({ name: 'ran to the end', ok: false, got: String(e && e.stack || e) }); }
  return out;
})()
