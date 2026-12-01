(async function () {
  // Ask line win-rate seeds (1 Dec 2026: "44% over your last 10 is a coin flip" - "i would say that is excellent"):
  // a win rate is read with R per trade; 44% with positive R is praised, never called a coin flip.
  // Run: python tests/browser_test.py tests/winrate_lines_e2e.js
  var out = [], ok = function (n, c, g) { out.push({ name: n, ok: !!c, got: g === undefined ? null : g }); };
  try {
    var h = await (await fetch(location.pathname.replace(/[^/]*$/, '') + 'app.html', { cache: 'no-store' })).text();
    var pool = function (name) { var i = h.indexOf('const ' + name + ' = ['), j = h.indexOf('[', i), d = 0; for (var k = j; k < h.length; k++) { if (h[k] === '[') d++; else if (h[k] === ']') { d--; if (!d) return (0, eval)(h.slice(j, k + 1)); } } };
    var wr = function (P, s) { return P.map(function (f) { try { return f(s); } catch (e) { return null; } }).filter(Boolean).filter(function (x) { return /win rate|aciertos/.test(x); }); };
    ['PERFORMANCE_QUESTIONS', 'PERFORMANCE_QUESTIONS_ES'].forEach(function (nm) {
      var P = pool(nm);
      ok(nm + ' loads', Array.isArray(P) && P.length > 20, P && P.length);
      var a = wr(P, { recent10WR: 44, recent10Decided: 9, avgRLast10: 0.62 });
      ok(nm + ': 44% with +0.62R is praised', a.length === 1 && /\+0\.62R/.test(a[0]) && !/coin|moneda/.test(a.join()), a);
      var b = wr(P, { recent10WR: 50, recent10Decided: 10, avgRLast10: -0.2 });
      ok(nm + ': 50% with -0.20R asks about the winners, no coin flip', b.length === 1 && /-0\.20R/.test(b[0]) && !/coin|moneda/.test(b.join()), b);
      var c = wr(P, { recent10WR: 25, recent10Decided: 8, avgRLast10: 0.4 });
      ok(nm + ': 25% with positive R is not called low', c.length === 1 && /\+0\.40R/.test(c[0]), c);
      var d = wr(P, { recent10WR: 20, recent10Decided: 8, avgRLast10: -0.5 });
      ok(nm + ': 20% with negative R still warns', d.length === 2, d);
    });
  } catch (e) { ok('ran without an error', false, String(e && e.stack || e)); }
  return out;
})()
