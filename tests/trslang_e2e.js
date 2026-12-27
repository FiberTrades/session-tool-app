// Community translator: English chat made plain before it goes to Spanish, the app's own names kept.
//   python tests/browser_test.py tests/trslang_e2e.js
// Headless Edge, throwaway profile, signed out. Checks what is SENT to the free translator (no network needed).
// Nestor, 15 Oct 2026: "it needs to know english slang also when it translates to spanish sometimes its not correct" -
// "I got my edge adjuster telling me to stop moving my SL to BE" came back "Recibí que mi ajustador de bordes...".
(async function () {
  var results = [];
  function check(name, cond, got) { results.push({ name: name, ok: !!cond, got: got === undefined ? null : got }); }
  try {
    var P = window.__stTrPrep;
    check('the translator exposes its preparation step', typeof P === 'function');
    var a = P('I got my edge adjuster telling me to stop moving my SL to BE', 'es');
    check('"got my X telling me" becomes "my X is telling me"; the Edge Adjuster keeps the app\'s Spanish name; SL and BE untouched',
      /^my ZXQ\d+QXZ is telling me to stop moving my ZXQ\d+QXZ to ZXQ\d+QXZ$/.test(a.out) && a.back === 'my Ajustador de Ventaja is telling me to stop moving my SL to BE', a);
    var cases = [
      ['i would be +31R better of right now', 'I would be +31R better off right now'],
      ['that means that im alright at getting the right direction, but the trades dont have enough room to breath before they run', "that means that I'm alright at getting the right direction, but the trades don't have enough room to breathe before they run"],
      ['did u sell', 'did you sell'],
      ['wont do this right now', "won't do this right now"],
      ['i said ill pay half for extra bits', "I said I'll pay half for extra bits"],
      ['right i said id pay half', "right I said I'd pay half"],
      ['looks like u got some vids ready for the academy too ?', 'looks like you got some videos ready for the academy too ?'],
      ['whats your edge adjuster saying?', "what's your Ajustador de Ventaja saying?"],
      ['im going to rinse this', "I'm going to use this a lot"],
      ['no point in saving pennys when your losing big R', 'no point in saving pennies when your losing a lot of R'],
      ['it looks like i would have BE anyways', 'it looks like I would have closed at BE anyway'],
      ['i think u better stop moving be to in profit lol', 'I think you better stop moving the BE into the profit jaja'],
      ['nah', 'no'], ['yea i did think how u manage to fit all that in already lol', 'yes I did think how you manage to fit all that in already jaja'],
      ['I got in earlier on the buy but i got taken out and then it went up', 'I got in earlier on the buy but me saltó el stop and then it went up'],
      ['ffs', 'madre mía'], ['mate', 'tío'], ['learnt my lesson from yesterday', 'learned my lesson from yesterday']
    ];
    var bad = cases.filter(function (c) { return P(c[0], 'es').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'es').back, want: c[1] }; });
    check('real chat from today reads as plain English before it is translated (' + cases.length + ' lines)', bad.length === 0, bad);
    // ordinary English is left alone: real words that only LOOK like shorthand
    var keep = ['I will be ill tomorrow', 'well, we were there', 'the id of the trade', 'its own level', 'hell no', 'a shell company', 'we went in'];
    var changed = keep.filter(function (k) { return P(k, 'es').back !== k.replace(/\bi\b/g, 'I'); });
    check('ordinary words are left alone (ill, well, were, id, its, hell, shell)', changed.length === 0, changed.map(function (k) { return [k, P(k, 'es').back]; }));
    // going the other way: Spanish into English is not rewritten, and the app's Spanish names come back as its English ones
    var b = P('mi Ajustador de Ventaja dice que deje de mover el SL a BE', 'en');
    check('Spanish into English: the app\'s Spanish name becomes its English one, nothing else rewritten', b.back === 'mi Edge Adjuster dice que deje de mover el SL a BE' || b.back === 'mi Trading Edge Adjuster dice que deje de mover el SL a BE', b);
    check('Spanish into English: chat rewriting does not run ("u", "im" are left)', P('u im', 'en').back === 'u im', P('u im', 'en').back);
    check('the Series of 10 and Session Bias keep their app names', P('my Series of 10 and session bias', 'es').back === 'my Serie de 10 and Sesgo de Sesión', P('my Series of 10 and session bias', 'es').back);
    // Spanish chat into English (Nestor, 15 Oct 2026: "make the spanish to english understand slang too")
    var esCases = [
      ['xq no entraste?', 'por qué no entraste?'],
      ['toy en verde hoy', 'estoy en ganancias hoy'],
      ['tb pillé el movimiento de londres', 'también atrapé el movimiento de londres'],
      ['gracias x todo', 'gracias por todo'],
      ['q tal tío, como va la sesión?', "how's it going mate, como va la sesión?"],
      ['me saltó el stop por 2 pips, q rabia', 'I got stopped out por 2 pips, so annoying'],
      ['el mercado está lateral, paso', 'el mercado está en rango, paso'],
      ['palmé 1R pero bien', 'perdí 1R pero bien'],
      ['nse si entrar pa la sesión de NY', 'no sé si entrar para la sesión de NY'],
      ['mi Serie de 10 va bien jajaja', 'mi Series of 10 va bien haha']
    ];
    var esBad = esCases.filter(function (c) { return P(c[0], 'en').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'en').back, want: c[1] }; });
    check('Spanish chat reads as plain Spanish before it goes into English (' + esCases.length + ' lines)', esBad.length === 0, esBad);
    var enKeep = ['my nose is blocked', 'that toy is cheap', 'pasta for dinner', 'I will pa the bill'];
    var enChanged = enKeep.filter(function (k) { return P(k, 'en').back !== k; });
    check('English is never "made plain Spanish" (nose, toy, pasta stay)', enChanged.length === 0, enChanged.map(function (k) { return [k, P(k, 'en').back]; }));
    // weekly check-up, 15 Oct 2026: this week's Community chat
    var wk = [
      ['but probs wouldnt have caught on the wick', "but probably wouldn't have caught on the wick"],
      ['i thought u were long for the sesh', 'I thought you were in a long position for the session'],
      ['yeah gold was pants', 'yes gold was terrible'],
      ['sitting on hands for 30 mins', 'waiting without trading for 30 minutes'],
      ["can't be asked at the moment to change platforms", "I don't want at the moment to change platforms"],
      ['I thought about the sell bang on 8am', 'I thought about the sell exactly at 8am'],
      ['as i wanna focus on EU', 'as I want to focus on EURUSD'],
      ['when u put that on a position on TV', 'when you put that on a position on TradingView'],
      ['i dont move my be into profit', "I don't move my BE into the profit"],
      ['u in anything', 'are you in any trade'],
      ['just sold high of the range after taking a high of it', 'just sold high of the range after taking out a previous high'],
      ['bankl hols, price does an initial move then dies', 'bank holidays, price does an initial move then dies'],
      ['i defiantly will', 'I definitely will'], ['yep ik this is different', 'yes I know this is different'], ['tmrw im not sure', "tomorrow I'm not sure"],
      ['i went short and i got smoked', 'me puse en corto and me reventaron'],
      ['was tempted to sell at open', 'was tempted to sell en la apertura'],
      ['but taken the high, also the high of NY', 'but taken out the previous high, also el máximo de NY'],
      ['i knew they were going to close the gap', 'I knew they were going to cerrar el gap']
    ];
    var wkBad = wk.filter(function (c) { return P(c[0], 'es').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'es').back, want: c[1] }; });
    check('this week\'s chat: shorthand made plain, positions, the open, the gap (' + wk.length + ' lines)', wkBad.length === 0, wkBad);
    var wkKeep = ['I was short of time', 'it was a long day', 'take the high road', 'the shop is open', 'I bought pants', 'she was ill', 'we are long term holders'];
    var wkChanged = wkKeep.filter(function (k) { return P(k, 'es').back !== k; });
    check('ordinary English is left alone (short of time, long day, high road, open shop, pants)', wkChanged.length === 0, wkChanged.map(function (k) { return [k, P(k, 'es').back]; }));
    // 15 Dec 2026: Aurora's "Me toco" (price hit her level) came back "I touch myself"
    var toco = [['Me toco', 'I got hit'], ['me tocó!', 'I got hit!'], ['Me tocó en BE', 'I got stopped out at BE'], ['Toco mi SL', 'it hit my SL'], ['tocó mi entrada', 'it hit my entry'],
      ['casi me toca', 'it almost hit me'], ['aunque me toco la direccion era correcta', 'aunque I got hit la direccion era correcta'], ['me tocó y luego se fue a mi TP', 'I got hit y luego se fue a mi TP'],
      ['me tocó esperar toda la sesión', 'me tocó esperar toda la sesión'], ['me tocó la lotería', 'me tocó la lotería'], ['hoy me toca operar', 'hoy me toca operar']];
    var tocoBad = toco.filter(function (c) { return P(c[0], 'en').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'en').back, want: c[1] }; });
    check('"me tocó" is price hitting my level, but "me tocó esperar" / "la lotería" / "me toca operar" are left alone', tocoBad.length === 0, tocoBad);
    check('Spanish "en be" is break-even', P('en be', 'en').back === 'en BE', P('en be', 'en').back);
    // weekly check-up, 6 Dec 2026: "have u gone long" came back "¿Has ido mucho?", "get short" "ser breves", "2 pips" "2 pepitas"
    var dec = [
      ['ohhh thought u went long ?', 'ohhh I thought you entered a long position ?'],
      ['have u gone long then', 'have you entered a long position then'],
      ['im looking to get long now', "I'm looking to enter a long position now"],
      ['we should just get short', 'we should just enter a short position'],
      ['u still in', 'you still in the trade'],
      ['Did you go for anything?', 'Did you take any trade?'],
      ['jking your smashing it nest', "just kidding, you're doing it really well Nest"],
      ['must have been a 2 pip stop', 'must have been a 2 pip stop loss'],
      ['i just got wicked out', 'me saltó el stop con una mecha'], ['I got smoked out', 'me reventaron'],
      ['yeah the weekly looks savage', 'yes the weekly chart looks savage'],
      ['me trying to be clever and short the HTF move', 'me trying to be clever and sell the HTF move'],
      ['when no bull intent shown', 'when no bullish intent shown'], ['but hey ho', 'but oh well'], ['loool imagine', 'jaja imagine'],
      ["your be taking over", "you'll be taking over"], ['oh maybe if it was 2 pip sl', 'oh maybe if it was 2 pip SL']
    ];
    var decBad = dec.filter(function (c) { return P(c[0], 'es').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'es').back, want: c[1] }; });
    check('6 Dec chat: going long/short, still in, smashing it, Nest, pip stop, the weekly, short the move (' + dec.length + ' lines)', decBad.length === 0, decBad);
    var decKeep = ['the days get long in summer', 'we fell short this time', 'I want to go long distances', 'move your be up', 'your going rate', 'a short story', 'the weekly meeting is at 10', 'I bought a nest box'];
    var decChanged = decKeep.filter(function (k) { return P(k, 'es').back !== k; });
    check('ordinary English is left alone (days get long, fell short, go long distances, your going rate, nest box)', decChanged.length === 0, decChanged.map(function (k) { return [k, P(k, 'es').back]; }));
    // weekly check-up 14 Dec 2026
    var d14 = [['it will take aisa high', 'it will take out el máximo de Asia'], ['took the london low', 'took out el mínimo de london'], ['price action before lnd was unreal', 'price action before London was incredible'],
      ['the swing low from 27 march 25 and the 1 april 25', 'the swing low from 27 march 2025 and the 1 april 2025'], ['as long as i can move to be', 'as long as I can move the SL to BE'], ['i moved it to be now', 'I moved it to BE now'],
      ['morning , why u long for the session', 'buenos días , why are you in a long position for the session'], ['Morning Troysie', 'buenos días Troysie'], ['thank fuck i moved it', 'thank goodness I moved it'],
      ["they've done us dirty", "they've played dirty with us"], ['im off Troysie', "I'm leaving now, Troysie"], ['was a beaut set up', 'was a beautiful setup'], ['its always the way', 'siempre pasa lo mismo'],
      ['this rate ill be looking for a buy', 'at this rate I\'ll be looking for a buy'], ['bang in 50%', 'exactly at 50%'], ['how come you sold it', 'why is it that you sold it'], ['this is a lucky dip', 'esto es una lotería'], ['Morning guys', 'buenos días a todos'],
      ['nest do u want that', 'Nest do you want that'], ['here we go', 'allá vamos']];
    var d14Bad = d14.filter(function (c) { return P(c[0], 'es').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'es').back, want: c[1]}; });
    check('14 Dec chat: Asia high, dates, move to be, why u long, Morning + name, done us dirty, set up (' + d14.length + ' lines)', d14Bad.length === 0, d14Bad);
    var k14 = ['we moved to be closer to work', 'I move to be free', 'the morning session was good', 'Morning Session', "I'm off Monday", "I'm off today", 'I set up the chart', 'that set up the move', 'nest boxes are on the wall', 'the cat will take the high road', 'on 5 may 20 pips is enough', 'sell in may 25 times'];
    var k14Bad = k14.filter(function (k) { return P(k, 'es').back !== k; });
    check('ordinary English is left alone (moved to be closer, morning session, off Monday, set up the chart, nest boxes)', k14Bad.length === 0, k14Bad.map(function (k) { return [k, P(k, 'es').back]; }));
    // weekly check-up 19 Dec 2026
    var d19 = [['naaaah stop looking at the 1m for guidance', 'no, stop looking at the 1m for guidance'], ['yea defo hes a funny guy', 'yes definitely hes a funny guy'],
      ['talk later about that bec cba to type', "hablamos luego about that because I don't want to type"], ['idc about the payout', "I don't care about the payout"],
      ['looking forward getting your mate in here', 'looking forward getting your friend in here'], ['as soon as i entered i got a nudge', 'as soon as I entered I got a notice'],
      ['u gone for anything', 'have you taken any trade'], ['keep an eye on this low!!', 'keep an eye on this minimum!!'], ['7:29 was your stop', '7:29 was your stop loss'],
      ['stop us doing silly things and fomoing', 'stop us doing silly things and entering trades out of FOMO'], ['i hope your app rinses u', 'I hope your app destroys you'], ['it rinsed me', 'it destroyed me'],
      ['so is that a one off', 'so is that a one-time thing'], ['be great for us', 'it would be great for us'], ['right ill see u later', "OK, I'll see you later"],
      ['nice nest probs another tp', 'well done, Nest, probably another TP'], ["also the 26th march '25 was just below", 'also the 26th march 2025 was just below'],
      ['HTF 50% CONTINUATION BABYYY', 'HTF 50% CONTINUATION vamos'], ['booosh!! like a new man', 'toma!! like a new man']];
    var d19Bad = d19.filter(function (c) { return P(c[0], 'es').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'es').back, want: c[1] }; });
    check('19 Dec chat: nah stop, defo, bec, cba, idc, your mate, a nudge, this low, your stop, one off (' + d19.length + ' lines)', d19Bad.length === 0, d19Bad);
    var k19 = ['no stopping him now', 'I have never seen it this low', 'how did it get this high?', 'we had a baby', 'a one-off payment', 'your stop loss is fine', 'the bus stop is on your right', 'rinse the cup', 'nice nest box', 'we should be great for that'];
    var k19Bad = k19.filter(function (k) { return P(k, 'es').back !== k; });
    check('ordinary English is left alone (this low as "so low", a baby, one-off payment, on your right, nest box)', k19Bad.length === 0, k19Bad.map(function (k) { return [k, P(k, 'es').back]; }));
    var q19 = [['que buena', 'nice one'], ['que buena Nestor', 'nice one Nestor'], ['biennnnn', 'nice'], ['que buena idea', 'que buena idea'], ['muy bien', 'muy bien']];
    var q19Bad = q19.filter(function (c) { return P(c[0], 'en').back !== c[1]; }).map(function (c) { return [c[0], P(c[0], 'en').back]; });
    check('"que buena" alone or before a name is "nice one"; "que buena idea" is left to the translator', q19Bad.length === 0, q19Bad);
    // weekly check-up 26 Dec 2026
    var d26 = [['PDH taken and tanking', 'PDH taken and dropping hard'], ['rejected after taking high', 'rejected after taking out the previous high'],
      ['i knew it was cooked as soon as we started', 'I knew it was ruined as soon as we started'], ['this session is cooked lol', 'this session is ruined jaja'],
      ['so not holding my breath', 'so not getting my hopes up'], ['chances are still goes up but price should melt', 'most likely still goes up but price should drop hard'],
      ['if this range doesnt stop price from melting', "if this range doesn't stop price from dropping hard"], ['class that as be', 'count that as BE'],
      ['could have sold there i guess', 'I could have sold there I guess'], ['run aisa high in discount location', 'take out el máximo de Asia in discount location'],
      ['surely Asia high will be taken!', 'surely el máximo de Asia will be taken!'], ["Don't shit the bed", "Don't mess it up"], ['they gonna put me through it today', 'they going to make me suffer today'],
      ['your saved for abit', "you're saved for a bit"], ['Id be shock if i dont TP', "I'd be shock if I don't reach TP"], ['Please help me TP!!', 'Please help me reach TP!!'],
      ['more likely take your stop after the high', 'more likely take your stop loss after the high'], ['but will my stop be taken first?', 'but will my stop loss be taken first?'],
      ['but your be so dont matter now', "but you're at BE so don't matter now"], ['yea nice thought u be in that', 'yes, nice, I thought you would be in that'],
      ['yep nice thinking the same', 'yes, nice, I was thinking the same'], ['so annoying i almost got in that move', 'so annoying, I almost got in that move'], ['so we could range', 'so, we could go sideways'],
      ['i got BEd again', 'I closed at BE again']];
    var d26Bad = d26.filter(function (c) { return P(c[0], 'es').back !== c[1]; }).map(function (c) { return { in: c[0], got: P(c[0], 'es').back, want: c[1] }; });
    check('26 Dec chat: taking high, tanking, cooked, melt, run Asia high, as be, your stop be, shit the bed (' + d26.length + ' lines)', d26Bad.length === 0, d26Bad);
    var k26 = ['I am going to bed', 'the bed is made', 'it was cooked in oil', 'she cooked for us', 'the ice will melt', 'the chances are high', 'the chances are still good', 'he is taking high doses',
      'the London high street', 'we have a wide range', 'the price range is small', 'move your BE to the low', 'I could have it', 'that is a nice thought', 'we thought they were in', 'the fish tank is big'];
    var k26Bad = k26.filter(function (k) { return P(k, 'es').back !== k; });
    check('ordinary English is left alone (going to bed, cooked in oil, ice melts, chances are high, high street, price range)', k26Bad.length === 0, k26Bad.map(function (k) { return [k, P(k, 'es').back]; }));
    check('"toma ya" alone is "boom"; "toma ya el dinero" is left to the translator', P('toma ya', 'en').back === 'boom' && P('toma ya!', 'en').back === 'boom!' && P('toma ya el dinero', 'en').back === 'toma ya el dinero', [P('toma ya', 'en').back, P('toma ya el dinero', 'en').back]);
    var pp = P('2 pips before NFP', 'es');
    check('pips and NFP are kept as typed (not "pepitas", "PFN")', /^2 ZXQ\d+QXZ before ZXQ\d+QXZ$/.test(pp.out), pp.out);
    // whole path with a stand-in translator that hands back what it was sent (and adds a full stop, as Google does)
    var realFetch = window.fetch;
    window.fetch = function (url) {
      var q = decodeURIComponent((String(url).match(/[?&]q=([^&]*)/) || [])[1] || '');
      return Promise.resolve({ ok: true, json: function () { return Promise.resolve([q + '.']); } });
    };
    var t1 = await window.stTranslateText('i think u better stop moving be to in profit lol', 'auto', 'es');
    check('a chat word at the end ("lol") is put back as "jaja" AFTER the sentence, not inside it, and no stray full stop', t1 === 'I think you better stop moving the BE into the profit jaja', t1);
    var t2 = await window.stTranslateText('ffs', 'auto', 'es'), t3 = await window.stTranslateText('no too much for now lol', 'auto', 'es');
    check('"ffs" alone becomes "madre mía" without asking the translator; "...lol" keeps its sentence', t2 === 'madre mía' && t3 === 'no too much for now jaja', [t2, t3]);
    var t4 = await window.stTranslateText('Done.', 'auto', 'es');
    check('a sentence that had its own full stop keeps it', t4 === 'Done..' || t4 === 'Done.', t4);
    var t5 = await window.stTranslateText('toy en verde hoy jajaja', 'auto', 'en'), t6 = await window.stTranslateText('joder, otra vez BE', 'auto', 'en');
    check('Spanish into English: "jajaja" at the end is "haha" after the sentence; "joder," opening it is "damn,"', t5 === 'estoy en ganancias hoy haha' && t6 === 'damn, otra vez BE.', [t5, t6]);
    var w1 = await window.stTranslateText('Morning ☕', 'auto', 'es'), w2 = await window.stTranslateText('sweet', 'auto', 'es'), w3 = await window.stTranslateText('speak tomorrow', 'auto', 'es');
    var w4 = await window.stTranslateText('a sweet trade', 'auto', 'es');
    check('one-word replies are answered without the translator ("Morning" is not "Mañana"); inside a sentence the word is left to it',
      w1 === 'buenos días ☕' && w2 === 'genial' && w3 === 'hablamos mañana' && w4 === 'a sweet trade.', [w1, w2, w3, w4]);
    var d1 = [];
    for (var di = 0, dw = ['nice', 'nice one', 'cool', 'Tricky', 'jokes', 'straight tp', 'smashing it']; di < dw.length; di++) d1.push(await window.stTranslateText(dw[di], 'auto', 'es'));
    check('6 Dec one-word replies: nice, nice one, cool, Tricky, jokes, straight tp, smashing it (not "lindo", "Frío", "Engaños")',
      d1.join('|') === 'qué bien|bien hecho|genial|complicado|es broma|directo a TP|lo estás haciendo genial', d1);
    var d2 = [];
    for (var dj = 0, dv = ['nice !', 'nice yep', 'waiting', 'possibly', 'incase', 'how come??', 'wof', 'speak tomorrow x']; dj < dv.length; dj++) d2.push(await window.stTranslateText(dv[dj], 'auto', 'es'));
    check('14 Dec short replies: nice !, waiting, possibly, incase, how come??, wof, speak tomorrow x',
      d2.join('|') === 'qué bien !|sí, qué bien|esperando|posiblemente|por si acaso|¿por qué?|uf|hablamos mañana x', d2);
    var d3 = [];
    for (var dk = 0, du = ['ik', 'I know', 'defo', 'fuck me', 'stop', 'fair play', 'oh well', 'yep true', 'yea your right', 'moring', 'looking good', 'sounds like a plan', 'oooh nice', 'WELL WELL WELL', 'Yooo', 'haha']; dk < du.length; dk++) d3.push(await window.stTranslateText(du[dk], 'auto', 'es'));
    check('19 Dec short replies: ik, defo, fuck me, stop, fair play, oh well, yea your right, moring, looking good, haha',
      d3.join('|') === 'lo sé|lo sé|seguro|joder|para|bien hecho|bueno, en fin|sí, cierto|sí, tienes razón|buenos días|tiene buena pinta|me parece bien|oh, qué bien|vaya, vaya, vaya|ey|jaja', d3);
    var d4 = [];
    for (var dm = 0, dt = ['true', 'wow', 'knew it', 'whooopsies', 'yeah nice', 'u should have', '50% continue']; dm < dt.length; dm++) d4.push(await window.stTranslateText(dt[dm], 'auto', 'es'));
    check('26 Dec short replies: true, wow, knew it, whooopsies, yeah nice, u should have, 50% continue',
      d4.join('|') === 'cierto|vaya|lo sabía|ups|sí, qué bien|deberías haberlo hecho|continuación del 50%', d4);
    var p26 = await window.stTranslateText('gap abierta; el próximo día de negociación; he aceptado operaciones; he aceptado el plan', 'en', 'es');
    check('26 Dec repairs: gap abierto, día de trading, he hecho operaciones; "he aceptado el plan" stays', p26 === 'gap abierto; el próximo día de trading; he hecho operaciones; he aceptado el plan.', p26);
    var m26 = await window.stTranslateText('el máximo de Asia será tomada; la entrada fue tomada', 'en', 'es');
    check('a high is "tomado", an entry stays "tomada"', m26 === 'el máximo de Asia será tomado; la entrada fue tomada.', m26);
    var n1 = await window.stTranslateText('cuando hago negocios; hacer negocios', 'en', 'es');
    check('"when I trade" is "cuando opero", not "hago negocios"', n1 === 'cuando opero; operar.', n1);
    var g1 = await window.stTranslateText('el 50% de una gama 15m y veo los oficios; la gama', 'en', 'es');
    check('a range is "rango", not "gama"; "the trades" not "los oficios"', g1 === 'el 50% de un rango 15m y veo las operaciones; el rango.', g1);
    var o1 = await window.stTranslateText('solo 8 intercambios, un intercambio increíble y los intercambios; estás intercambiando puntos', 'en', 'es');
    var o2 = await window.stTranslateText('van tras la brecha 1D', 'en', 'es');
    check('a trade comes back "operación" with its article, a gap "gap"', o1 === 'solo 8 operaciones, una operación increíble y las operaciones; estás operando puntos.' && o2 === 'van tras el gap 1D.', [o1, o2]);
    var al = await window.stTranslateText('llega a el máximo, sería el mejor día el lunes', 'en', 'es');
    check('"a el" joins into "al"; "sería el" and "día el" are left alone', al === 'llega al máximo, sería el mejor día el lunes.', al);
    var el = await window.stTranslateText('eliminará a el máximo de Asia', 'en', 'es');
    check('taking out a high has no "a" ("eliminará el máximo")', el === 'eliminará el máximo de Asia.', el);
    window.fetch = realFetch;
  } catch (err) {
    check('the test ran to the end', false, (err && err.message) + ' @ ' + String((err && err.stack) || '').split('\n')[1]);
  }
  return JSON.stringify(results);
})()
