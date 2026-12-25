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
    // the recordings: every one is there (unless named in gone), and plays in no time. robot = what the browser's own voice was asked to say
    var said = [], robot = [], gone = null, asks = [], RF = window.fetch, RA = window.Audio; window.fetch = function (u, o) { var m = String(u && u.url || u).match(/squawk(?:-voice)?\/((?:en|es)\/\w+\.mp3)$/); if (!m) return RF.apply(this, arguments); asks.push(String(u)); return Promise.resolve(gone && gone(m[1]) ? { ok: false } : { ok: true, blob: async function () { var b = new Blob([m[1]]); b.f = m[1]; return b; } }); };
    var MADE = {}, RC = URL.createObjectURL; URL.createObjectURL = function (b) { var u = RC.call(URL, b); if (b && b.f) MADE[u] = b.f; return u; };
    window.Audio = function () { var a = this; a.pause = function () {}; a.play = function () { var u = a.src; return new Promise(function (go) { setTimeout(function () { var f = MADE[u], Q = window.__stSquawk, s = Q.spoken.filter(function (x) { return Q.words.file(x, f.slice(0, 2) === 'es') === f; }).pop(); said.push((s ? Q.aloud(s) : 'short ' + f) + '|' + (f.slice(0, 2) === 'es' ? 'es-ES' : 'en-GB')); go(); if (a.onended) a.onended(); }, 5); }); }; };
    try { Object.defineProperty(window, 'speechSynthesis', { configurable: true, value: { getVoices: function () { return []; }, speak: function (u) { robot.push(u.text); }, cancel: function () {}, resume: function () {} } }); window.SpeechSynthesisUtterance = function (t) { this.text = t; }; } catch (e) {}
    localStorage.removeItem('st_squawk_voice'); localStorage.removeItem('st_squawk_said');
    window.currentUser = null; Q.tick(); await W(100); ok('signed out: no bar', bar.hidden);
    var now = Date.now(), iso = function (ms) { return new Date(ms).toISOString(); }, db = [
      { id: 2, src: 'Federal Reserve', url: 'https://www.federalreserve.gov/x', at: iso(now - 50 * 60000), created_at: iso(now - 49 * 60000), hot: false, en: 'Fed releases <b>minutes</b> of the October meeting', es: 'La Fed publica las actas de octubre' },
      { id: 1, src: 'ECB', url: 'javascript:alert(1)', at: iso(now - 3 * 3600000), created_at: iso(now - 3 * 3600000), hot: false, en: 'ECB keeps its rates unchanged', es: 'El BCE mantiene los tipos' }];
    var real = window.__stSB.from.bind(window.__stSB);
    data.settings.squawkIntro = 1;   // the introduction has its own checks at the end
    window.__stSB.from = function (t) { if (t !== 'squawk_lines') return real(t); var min = 0, q = { select: function () { return q; }, order: function () { return q; }, limit: function () { return q; }, gt: function (c, v) { min = v; return q; }, then: function (a, b) { return Promise.resolve({ data: db.filter(function (x) { return x.id > min; }), error: null }).then(a, b); } }; return q; };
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
    ok('signed in: the bar shows, 30px, right under the ticker', !bar.hidden && Math.round(r.height) === 30 && (tk.hidden || Math.abs(r.top - tk.getBoundingClientRect().bottom) <= 1), [bar.hidden, r.height, r.top, tk.getBoundingClientRect().bottom]);
    ok('...edge to edge, and the page is not wider for it', Math.abs(r.width - document.documentElement.clientWidth) <= 1 && document.documentElement.scrollWidth <= innerWidth + 1, [r.width, document.documentElement.scrollWidth]);
    ok('only what is new is on it, its marks shown as text', txt() === 'Fed <b>leaves</b> rates unchanged' && !$('sq-line').querySelector('b'), txt());
    ok('red', getComputedStyle(bar).backgroundColor === 'rgb(185, 28, 28)', getComputedStyle(bar).backgroundColor);
    var tr = document.querySelector('.sq-track'), x0 = tr.getBoundingClientRect(), an = tr.getAnimations()[0], a0 = an.currentTime; await W(1000); var x1 = tr.getBoundingClientRect(), v = (x0.left - x1.left) / ((an.currentTime - a0) / 1000);
    ok('it moves left like the ticker, and fills the line to the end', v > 25 && v < 65 && x1.width - parseFloat(tr.style.getPropertyValue('--sq-w')) >= $('sq-line').clientWidth - 1, [v, x0.left - x1.left, x1.width, $('sq-line').clientWidth]);
    var it = document.querySelectorAll('.sq-i'), bar1 = getComputedStyle(it[0], '::after');
    ok('each is a link to the page it came from, in a new tab', it[0].tagName === 'A' && it[0].href === 'https://www.federalreserve.gov/z' && it[0].target === '_blank' && /noopener/.test(it[0].rel) && /Open the source: Federal Reserve/.test(it[0].title), it[0].outerHTML);
    ok('a thin bar between two, as on the ticker', bar1.width === '1px' && parseFloat(bar1.height) > 18 && it.length > 1, [bar1.width, bar1.height, it.length]);
    ok('the repeats are out of the keyboard and screen readers', it[0].getAttribute('aria-hidden') === null && it[1].getAttribute('tabindex') === '-1');
    ok('the speaker is off to begin with, and nothing was read out', !Q.voice() && said.length === 0, said);
    $('sq-more').click(); await W(100);
    var rows = Array.from(document.querySelectorAll('#sq-list .sq-row')), lr = $('sq-list').getBoundingClientRect();
    ok('pressed: the last 24 hours, newest first, headlines and figures', !$('sq-list').hidden && rows.length === 4 && /leaves/.test(rows[0].textContent) && /Fed releases/.test(rows[1].textContent) && /UK GDP m\/m 0\.1% \(forecast 0\.2%\)/.test(rows[2].textContent) && /ECB keeps/.test(rows[3].textContent), rows.map(function (x) { return x.textContent; }));
    ok('a headline opens its source in a new tab; a bad address is no link', rows[0].tagName === 'A' && rows[0].target === '_blank' && /noopener/.test(rows[0].rel) && !/javascript/i.test(rows[3].href));
    ok('the list fits the screen and nothing covers it', lr.left >= 0 && lr.right <= innerWidth && (function () { var e = document.elementFromPoint(lr.left + 60, lr.top + 25); return !!(e && e.closest('#sq-list')); })(), [lr.left, lr.right, innerWidth]);
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); ok('Escape closes it', $('sq-list').hidden);
    $('sq-voice').click(); await W(50); ok('the speaker: on, and it says so', Q.voice() && /Squawk on/.test(said[0]) && $('sq-voice').getAttribute('aria-pressed') === 'true', said);
    // a new headline
    said.length = 0; db.unshift({ id: 6, src: 'White House', url: 'https://www.whitehouse.gov/x', at: iso(Date.now()), created_at: iso(Date.now()), hot: true, en: 'White House sets 25% tariff on steel imports', es: 'La Casa Blanca fija un arancel del 25% al acero' });
    await Q.pull(); for (i = 0; i < 20 && !said.length; i++) await W(100); ok('a new headline: first on the line, read out once', /^White House sets 25% tariff.*leaves/.test(txt()) && said.length === 1 && /25% tariff on steel imports/.test(said[0]) && /en-GB/.test(said[0]), [txt(), said.slice()]);
    await Q.pull(); Q.tick(); await W(100); ok('...never twice', said.length === 1, said);
    db.unshift({ id: 7, src: 'ECB', url: 'https://www.ecb.europa.eu/x', at: iso(Date.now() - 5 * 3600000), created_at: iso(Date.now()), hot: false, en: 'An older speech', es: 'Un discurso anterior' });
    await Q.pull(); await W(50); ok('one that is hours old is listed, not on the line, not read out', said.length === 1 && !/older/.test(txt()) && Q.lines().some(function (l) { return l.x === 'An older speech'; }), said);
    // the calendar
    said.length = 0; data._calendarCache.events.push(cpi, soon); Q.tick(); for (i = 0; i < 30 && !said.length; i++) await W(100);
    ok('red news five minutes away: first on the line, and read out with its forecast', /Now: US CPI y\/y \(forecast 2\.9%, previous 3\.0%\).*Coming up: US ISM Manufacturing PMI \(forecast 48\.9, previous -0\.3\)/.test(txt()) && said.some(function (s) { return /ISM Manufacturing PMI in five minutes\. Forecast 48\.9, previous minus 0\.3\./.test(s); }), [txt(), said.slice()]);
    said.length = 0; cpi.actual = '3.1%'; Q.tick(); for (i = 0; i < 20 && !said.length; i++) await W(100);
    ok('the figure arrives: read out with forecast and previous', said.length === 1 && /U\.S\. CPI year on year: 3\.1%\. Forecast 2\.9%, previous 3\.0%\./.test(said[0]), said.slice());
    ok('...and in the list', Q.lines().some(function (l) { return l.x === 'US CPI y/y 3.1% (forecast 2.9%, previous 3.0%)'; }), Q.lines().map(function (l) { return l.x; }));
    await W(1000); Q.tick(); await W(200); var ci = Array.from(document.querySelectorAll('.sq-i')).filter(function (x) { return /US CPI/.test(x.textContent); })[0], rs = data.settings.calendarFilters.dateRange; data.settings.calendarFilters.dateRange = 'today'; renderCalendarFromCache();
    var pin = data._calendarCache; Object.defineProperty(data, '_calendarCache', { configurable: true, enumerable: true, get: function () { return pin; }, set: function () {} });   // opening the calendar loads today's real one
    if (ci) ci.click(); var tl = []; for (i = 0; i < 22; i++) { await W(250); tl.push(document.querySelectorAll('.econ-event').length + (document.querySelector('.econ-event.expanded') ? 'x' : '')); } var er = document.querySelector('.econ-event.expanded'), eb = er && er.getBoundingClientRect();
    ok('a figure opens its own row in the calendar, on screen', !!ci && !!er && /CPI/.test(er.textContent) && !document.getElementById('econ-calendar').classList.contains('econ-collapsed') && eb.top > 0 && eb.bottom < innerHeight, [tl.join(' '), !!ci, er && er.textContent, eb && [eb.top, innerHeight], Array.from(document.querySelectorAll('.econ-event')).map(function (x) { return x.textContent.replace(/\s+/g, ' '); })]); data.settings.calendarFilters.dateRange = rs; window.scrollTo(0, 0); Object.defineProperty(data, '_calendarCache', { configurable: true, enumerable: true, writable: true, value: pin });
    var f0 = getCalendarFilters().countries.slice(); data.settings.calendarFilters.countries = ['EUR']; ok("only the countries picked in the calendar", !Q.lines().some(function (l) { return /CPI/.test(l.x); })); data.settings.calendarFilters.countries = f0;
    ok('units are said as words', Q.aloud('US Non-Farm 195K, -1.2B q/q') === 'U.S. Non-Farm 195 thousand, minus 1.2 billion quarter on quarter', Q.aloud('US Non-Farm 195K, -1.2B q/q'));
    window.__lang = 'es'; Q.tick(); await W(400); ok('Spanish', /A continuación: /.test(txt()) && /La Casa Blanca fija/.test(txt()), txt()); window.__lang = 'en';
    // pinned and hidden
    var st = function () { return parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--sticky-top')); }, s1 = st();
    document.body.style.setProperty('overflow', 'visible', 'important'); document.documentElement.style.setProperty('overflow-y', 'auto', 'important'); window.scrollTo(0, 600); await W(300); ok('pinned with the ticker while the page scrolls', bar.getBoundingClientRect().top >= -1 && bar.getBoundingClientRect().top < 60, [bar.getBoundingClientRect().top, tk.getBoundingClientRect().top, tk.className, getComputedStyle(bar).position, bar.className, getComputedStyle(bar).top, data.settings.tickerSticky, bar.parentElement.tagName, getComputedStyle(bar.parentElement).overflow]); window.scrollTo(0, 0); await W(200);
    await W(1000); $('sq-more').click(); await W(50); document.querySelector('[data-sq-hide]').click(); await W(100);
    ok('Hide this bar: gone, remembered, and the tabs move up', bar.hidden && data.settings.squawkOn === false && Math.round(s1 - st()) === 30, [bar.hidden, s1, st()]);
    said.length = 0; db.unshift({ id: 8, src: 'ECB', url: 'https://www.ecb.europa.eu/y', at: iso(Date.now()), created_at: iso(Date.now()), hot: false, en: 'Hidden', es: 'Oculto' }); await Q.pull(); Q.tick(); ok('...and silent', said.length === 0, said);
    $('ticker-logo').click(); $('ticker-open').click(); await W(150); var sw = $('sq-onoff'), sv = $('sq-vonoff'); ok('the voice has its switch there too', sv.checked === true); ok('the switch in the ticker settings is off', !!sw && !sw.checked); sw.checked = true; sw.onchange(); await W(150);
    ok('...switched on: back', !bar.hidden && data.settings.squawkOn === true); $('ticker-settings-bg').classList.remove('show');
    await W(1000); data._calendarCache.events = []; Q.tick(); await W(300); var n0 = 0, what = [], mo = new MutationObserver(function (m) { n0 += m.length; m.forEach(function (x) { what.push(x.type + ' ' + (x.target.id || x.target.className || x.target.nodeName) + ' ' + (x.attributeName || '')); }); }); mo.observe(bar, { childList: true, subtree: true, attributes: true, characterData: true }); await W(4000); mo.disconnect(); ok('idle, it repaints nothing', n0 <= 6, what);
    // half an hour on
    var RD = Date.now; Date.now = function () { return RD() + 31 * 60000; }; Q.tick(); await W(200); ok('no more news: the bar goes away', bar.hidden && Math.round(s1 - st()) === 30, [bar.hidden, txt()]); Date.now = RD;
    // told at once by the server
    said.length = 0; fresh(20, 'ECB cuts rates by 25 basis points'); Q.hear(); for (i = 0; i < 25 && !said.length; i++) await W(100);
    ok('the server says there is news: read, shown and spoken within a second or two', /ECB cuts rates/.test(txt()) && /ECB cuts/.test(said[0] || ''), [txt(), said.slice()]);
    // the example, from the Ticker settings, with nothing else on and the voice off
    db = []; Q.setVoice(false); said.length = 0; Date.now = function () { return RD() + 40 * 60000; }; Q.tick(); await W(1200); Q.tick(); await W(100); ok('nothing on again', bar.hidden, txt());
    $('ticker-open').click(); await W(200); $('sq-demo').click(); await W(300);
    ok('Play: the settings close, the line shows made-up news marked EXAMPLE, and the voice says it is one', !bar.hidden && !$('sq-ex').hidden && $('sq-ex').textContent === 'EXAMPLE' && /Coming up: US CPI/.test(txt()) && /This is an example/.test(said[0] || '') && !$('ticker-settings-bg').classList.contains('show'), [bar.hidden, txt(), said.slice()]);
    await W(11200); ok('...then the figure', /US CPI y\/y 3\.2%/.test(txt()) && said.length === 2, [txt(), said.slice()]);
    await W(25500); ok('...a headline, and it is gone; the voice is still off', bar.hidden && said.length === 3 && !Q.voice() && $('sq-ex').hidden, [bar.hidden, said.slice()]); Date.now = RD;
    // George and Alex (25 Dec 2026): one recording per sentence, made on the server
    ok('all of it in the recorded voice so far, none in the browser\'s', robot.length === 0 && said.length > 0, robot);
    var W2 = Q.words, id = function (x) { return x; }, ev = { cur: 'USD', title: 'CPI y/y', fc: '2.9%', pv: '3.0%', act: '3.2%' }, ev2 = { cur: 'CAD', title: 'GDP m/m', fc: '0.1%', pv: '0.2%', act: '' };
    ok('the same news in any order asks for the same recording', W2.soon([ev, ev2], false, id) === W2.soon([ev2, ev], false, id) && /^Canada GDP m\/m and US CPI y\/y in five minutes\.$/.test(W2.soon([ev, ev2], false, id)), W2.soon([ev, ev2], false, id));
    ok('a speech is speaking, not "out"', W2.out([{ cur: 'GBP', title: 'BOE Gov Bailey Speaks' }], false, id) === 'BOE Gov Bailey is speaking now.' && W2.out([ev], false, id) === 'US CPI y/y is out now.');
    var fx = ['Squawk on', 'This is an example. U.S. CPI in five minutes. Forecast 2.9%, previous 3.0%.'], real = await Promise.all(fx.map(function (s) { return RF('sounds/squawk/' + W2.file(s, false)); }).concat([RF('sounds/squawk/' + W2.file('Voz activada', true))]));
    ok('what never changes ships with the app: the switch and the example', real.every(function (r) { return r.ok; }), real.map(function (r) { return r.status; }));
    said.length = 0; robot.length = 0; var full = W2.file('US CPI y/y: 3.2%.', false); Q.say('a', 'US CPI y/y: 3.2%.'); await W(300); ok('nothing is said with the voice off', said.length === 0);
    Q.setVoice(true); await W(300); ok('switched on: it says so, in the new voice, from the app itself', /^Squawk on/.test(said[0]) && asks.some(function (u) { return /^sounds\/squawk\//.test(u); }), said.slice()); said.length = 0;
    var n0 = 0; gone = function (f) { return f === full && ++n0 < 3; }; Q.say('b', 'US CPI y/y: 3.2%.'); await W(2600); ok('not recorded yet: it asks again, and plays it when it is there', said.length === 1 && robot.length === 0 && n0 === 3, [said.slice(), robot.slice(), n0]);
    said.length = 0; Date.now = RD; var shift = 0; Date.now = function () { return RD() + shift; }; gone = function (f) { return f !== W2.file('US CPI y/y: 3.3%.', false); }; Q.say('c', 'US CPI y/y: 3.3%. Forecast 9%.', 'US CPI y/y: 3.3%.'); await W(100); shift = 13000; await W(1200); ok('still not after a while: the short sentence', said.length === 1 && robot.length === 0, [said.slice(), robot.slice()]);
    said.length = 0; gone = function () { return true; }; Q.say('d', 'US CPI y/y: 3.4%.'); await W(100); shift = 27000; await W(1200); ok('no recording at all: the browser\'s voice, so that the figure is not missed', said.length === 0 && robot.length === 1, [said.slice(), robot.slice()]);
    gone = null; Q.setVoice(false); Date.now = RD; said.length = 3;
    // found without being told (25 Dec 2026): the line introduces itself once; its options are in Settings > Session
    delete data.settings.squawkIntro; await W(1000); Date.now = function () { return RD() + 80 * 60000; }; Q.tick(); $('onboarding-modal-bg').classList.add('show'); Q.intro(); await W(100); ok('no introduction over the welcome window', bar.hidden); document.querySelectorAll('.modal-bg.show').forEach(function (m) { m.classList.remove('show'); }); Q.intro(); await W(200);
    ok('the first time, the line introduces itself, marked NEW, and says nothing aloud', !bar.hidden && $('sq-ex').textContent === 'NEW' && /move across here/.test(txt()) && said.length === 3 && !said[0], [bar.hidden, $('sq-ex').textContent, txt(), Array.from(document.querySelectorAll('.modal-bg.show, .stc-gate.open')).map(function (x) { return x.id || x.className; }), document.visibilityState, data.settings.squawkIntro, !!window.currentUser]);
    document.querySelector('.sq-i').click(); await W(300); ok('...pressed: the example plays, and it never introduces itself again', $('sq-ex').textContent === 'EXAMPLE' && data.settings.squawkIntro === 1 && /Coming up/.test(txt()), txt());
    $('sq-more').click(); await W(50); document.querySelector('[data-sq-set]').click(); await W(1500); var sq = $('set-squawk').getBoundingClientRect();
    ok('Settings in its list opens Settings on the squawk, showing how things are', $('settings-modal-bg').classList.contains('show') && sq.height > 0 && sq.top > 0 && sq.bottom < innerHeight && $('set-sq-on').checked && !$('set-sq-voice').checked, [sq.top, sq.bottom, innerHeight]);
    $('set-sq-voice').click(); ok('...and its switches work', Q.voice()); $('set-sq-voice').click(); $('set-sq-on').click(); await W(50); ok('...both of them', data.settings.squawkOn === false && !Q.voice()); $('set-sq-on').click(); Date.now = RD;
    data._calendarCache = keep;
  } catch (e) { out.push({ name: 'ran to the end', ok: false, got: String(e && e.stack || e) }); }
  return out;
})()
