// The bell's server half (22 Dec 2026): _shared/nudges.ts keep(), keptRef() and sendPush(), run here with a stand-in database.
// Run: python tests/browser_test.py tests/bell_server_e2e.js
(async function () {
  var out = [], ok = function (name, cond, got) { out.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); };
  try {
    var s = (await (await fetch('supabase/functions/_shared/nudges.ts')).text()).replace(/\r\n/g, '\n');
    s = s.slice(s.indexOf('type Kept ='), s.indexOf('async function pushOut('));
    s = s.replace(/^type Kept.*$/m, '').replace(/export /g, '').replace(': { kind?: string; ref?: Any } | null = {}', ' = {}').replace(': (x: Item) => boolean', '').replace(/: (Any|string|Kept\[\]|Item\[\])(?=[,)\s])/g, '');
    var kept = [], pushed = [], want = true, boom = false;
    var admin = { rpc: function (n, a) { return Promise.resolve({ data: want }); }, from: function (t) {
      var q = { select: function () { return q; }, eq: function () { return q; }, in: function () { return Promise.resolve({ data: [{ ticket: 700100200, symbol: 'EURUSD' }] }); }, insert: function (r) { if (boom) throw new Error('down'); kept = kept.concat(r); return Promise.resolve({}); } }; return q; } };
    var m = new Function('DRY', 'pushOut', s + '; return { keep: keep, keptRef: keptRef, keepItems: keepItems, sendPush: sendPush };')(false, function () { pushed.push([].slice.call(arguments, 1)); return Promise.resolve('sent'); });
    var R = function (r, k) { return JSON.stringify(m.keptRef(r, k)); };
    ok('a trade key gives its ticket', R('tr_tp', 'tr_tp:700100200') === '{"rule":"tr_tp","ticket":"700100200"}' && /"ticket":"5555"/.test(R('dd_left', 'dd_left:P5555')) && /"ticket":"777123"/.test(R('tr_part', 'tr_part:777123:99')), R('tr_tp', 'tr_tp:700100200'));
    ok("a copied trade's is the ticket, not the login", /"ticket":"888999"/.test(R('tr_copy', 'tr_copy:1520001234:888999')), R('tr_copy', 'tr_copy:1520001234:888999'));
    ok('news and EA settings have none', R('news_soon', 'news_soon:E1790000000000') === '{"rule":"news_soon"}' && R('ea_risk', 'ea_risk:123456') === '{"rule":"ea_risk"}');
    await m.keepItems(admin, 'u1', 'trade', 'Trade', [{ rule: 'tr_tp', key: 'tr_tp:700100200', text: 'Target hit' }, { rule: 'news_hold', key: 'news_hold:123456', text: 'Be flat' }, { rule: 'test', key: 'test:1', text: 'x' }], function (x) { return x.rule === 'tr_tp'; });
    ok('a batch: one row each with its symbol, the one seen in the app already read, a test left out', kept.length === 2 && kept[0].ref.sym === 'EURUSD' && !!kept[0].read_at && kept[0].kind === 'trade' && kept[1].kind === 'news' && kept[1].read_at === null, kept);
    kept = []; var r = await m.sendPush(admin, 'u1', 'nudge', 'Price alert', 'EUR/USD crossed', 'st-alert-1', './', '', { kind: 'alert', ref: { sym: 'EURUSD' } });
    ok('a price alert: pushed and kept as an alert', r === 'sent' && kept.length === 1 && kept[0].kind === 'alert' && kept[0].ref.sym === 'EURUSD' && pushed[0][5] === './', [r, kept, pushed]);
    kept = []; await m.sendPush(admin, 'u1', 'cloud', 'T', 'B', 'tag'); ok('cloud and weekly are kept with no extra words from the caller', kept.length === 1 && kept[0].kind === 'cloud', kept);
    kept = []; await m.sendPush(admin, 'u1', 'trade', 'T', 'B', 'tag', './', '', null); ok('a batch already kept is not kept twice', kept.length === 0);
    want = false; await m.sendPush(admin, 'u1', 'nudge', 'T', 'B', 'tag'); ok('a type switched off is not kept', kept.length === 0); want = true;
    boom = true; r = await m.sendPush(admin, 'u1', 'cloud', 'T', 'B', 'tag'); ok('the table down: the push still goes', r === 'sent');
  } catch (e) { ok('test ran', false, String(e && e.stack || e)); }
  return out;
})()
