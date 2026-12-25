"""The squawk's wording and Spanish event titles live in app.html; this copies them to the server's side (supabase/functions/_shared/squawk_words.js).
Run after changing either, then deploy squawk-voice. --check only says whether they match."""
import os, re, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
d = open(os.path.join(R, 'app.html'), encoding='utf-8').read()
def cut(a, b): i = d.index(a); return d[i:d.index(b, i) + len(b)]
words = d[d.index('/*SQW*/var W = ') + 15:d.index(';/*SQW-END*/')]
titles = '\n'.join([cut('  const EVENT_TITLES_ES = {', '\n  };'), cut('  const EVENT_TITLE_FUZZY_ES = [', '\n  ];'), cut('  const NATIONALITY_TO_COUNTRY_ES = {', '\n  };'),
                    cut('  function getEventTitle(title) {', '\n  }\n').replace("if ((window.__lang) !== 'es') return title;", '')])
out = '// Written by tools/squawk_words.py from app.html. Do not edit here.\n' + titles + '\nexport const title = getEventTitle;\nexport const words = ' + words + ';\n'
p = os.path.join(R, 'supabase', 'functions', '_shared', 'squawk_words.js')
if '--check' in sys.argv:
    ok = os.path.exists(p) and open(p, encoding='utf-8').read() == out; print('PASS' if ok else 'FAIL', 'the server words are the app words'); sys.exit(0 if ok else 1)
open(p, 'w', encoding='utf-8', newline='\n').write(out); print('written', len(out))
