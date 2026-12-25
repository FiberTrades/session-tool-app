#!/usr/bin/env python3
"""Session Terminal squawk voice (25 Dec 2026). Records the squawk's sentences with Kokoro (free, Apache 2.0): George in English, Alex in Spanish.

Asks the edge function squawk-voice what there is to say, records it, sends the MP3 back; every app then plays that one file. Runs at the lowest
priority on two threads: the members' MT5s on this server always come first. It touches nothing of theirs and trades nothing.

  st_voice.py                 the service (st-voice.service)
  st_voice.py say en "text"   writes say.mp3, to try a sentence
"""
import json, os, re, sys, threading, time, urllib.error, urllib.request
import numpy as np, onnxruntime as ort, espeakng_loader, lameenc
from phonemizer.backend.espeak.wrapper import EspeakWrapper
EspeakWrapper.set_library(espeakng_loader.get_library_path()); EspeakWrapper.set_data_path(espeakng_loader.get_data_path())
from phonemizer.backend import EspeakBackend

M = os.environ.get("ST_VOICE_MODEL", "/opt/st/voice/model")
VOICE = {"en": ("bm_george", "en-gb"), "es": ("em_alex", "es")}
THREADS = int(os.environ.get("ST_VOICE_THREADS", "2"))
RATE = 24000
WORDS = {"JOLTS": "Jolts", "OPEC": "Opec", "OPEP": "Opep", "NATO": "Nato", "OTAN": "Otan", "COVID": "Covid"}   # capitals said as a word

voc = json.load(open(os.path.join(M, "tokenizer.json"), encoding="utf-8"))["model"]["vocab"]
_so = ort.SessionOptions(); _so.intra_op_num_threads = THREADS; _so.inter_op_num_threads = 1
_so.add_session_config_entry("session.intra_op.allow_spinning", "0")     # an idle thread sleeps: no processor used while waiting
sess = ort.InferenceSession(os.path.join(M, "model.onnx"), _so, providers=["CPUExecutionProvider"])
NAMES = [i.name for i in sess.get_inputs()]
back = {l: EspeakBackend(l, preserve_punctuation=True, with_stress=True, language_switch="remove-flags") for l in ("en-gb", "es")}
style = {v: np.fromfile(os.path.join(M, v + ".bin"), dtype=np.float32).reshape(-1, 1, 256) for v, _ in VOICE.values()}


def spell(text, lang):
    """How it is said, where that is not how it is written."""
    t = text.replace("’", "'").replace("U.S.", "US").replace("<", " ").replace("|", ", ")
    t = re.sub(r"\bGov\b", "Governor", t); t = re.sub(r"\bSec\b", "Secretary", t)
    t = re.sub(r"%?\s*[-–]\s*(?=\d[\d.]*%)", " a " if lang == "es" else " to ", t)     # a range: 4.25%-4.50%
    t = re.sub(r"(\d)\.00(?!\d)", r"\1", t); t = re.sub(r"(\d\.\d)0(?!\d)", r"\1", t)
    # the point itself is said: espeak would take it for the end of a sentence
    if lang == "es":
        t = re.sub(r"(\d)\.(\d+)", lambda m: m[1] + " coma " + (" ".join(m[2]) if m[2][0] == "0" or len(m[2]) > 2 else m[2]), t)
        t = t.replace("%", " por ciento")
    else:
        t = re.sub(r"(\d)\.(\d+)", lambda m: m[1] + " point " + " ".join(m[2]), t)
    t = re.sub(r"\b[A-Z]{2,6}\b", lambda m: WORDS.get(m[0]) or (" ".join(m[0])), t)
    return re.sub(r"\s+", " ", t).strip()


def phones(text, lang):
    p = back[lang].phonemize([text], strip=True)[0]
    if lang == "es":
        p = p.replace("tʃ", "ʧ").replace("dʒ", "ʤ")
    else:
        for a, b in (("ʲ", "j"), ("r", "ɹ"), ("x", "k"), ("ɬ", "l"), ("ɐ", "ə"), ("dʒ", "ʤ"), ("tʃ", "ʧ"), ("eɪ", "A"), ("aɪ", "I"), ("ɔɪ", "Y"), ("aʊ", "W"), ("əʊ", "Q")):
            p = p.replace(a, b)
    return "".join(c for c in p if c in voc)


def record(text, es):
    v, lang = VOICE["es" if es else "en"]
    parts = []
    for s in re.split(r"(?<=[.!?])\s+(?=[A-ZÁÉÍÓÚÑ])", spell(text, "es" if es else "en")):
        ids = [voc[c] for c in phones(s, lang)][:500]
        if not ids:
            continue
        a = sess.run(None, {NAMES[0]: np.array([[0, *ids, 0]], dtype=np.int64), NAMES[1]: style[v][len(ids)], NAMES[2]: np.array([1.0], dtype=np.float32)})[0].reshape(-1)
        k = np.where(np.abs(a) > 0.01)[0]
        if len(k):
            parts += [a[max(0, k[0] - 1200):k[-1] + 2400], np.zeros(int(RATE * .32), np.float32)]
    if not parts:
        return None, 0
    a = np.concatenate(parts[:-1]); a = a * (0.89 / max(np.abs(a).max(), 1e-6))
    e = lameenc.Encoder(); e.set_bit_rate(64); e.set_in_sample_rate(RATE); e.set_channels(1); e.set_quality(2); e.silence()
    return bytes(e.encode((a * 32767).astype("<i2").tobytes()) + e.flush()), int(len(a) / RATE * 1000)


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def main():
    cfg = json.load(open("/etc/st-agent/config.json"))
    url, key = cfg["url"].rsplit("/", 1)[0] + "/squawk-voice", cfg["key"]
    ring = threading.Event()

    def api(method, q="", body=None, ms=0):
        h = {"x-agent-key": key, "x-ms": str(ms), "Content-Type": "audio/mpeg" if body else "application/json"}
        with urllib.request.urlopen(urllib.request.Request(url + q, method=method, data=body, headers=h), timeout=20) as r:
            return json.loads(r.read().decode())

    def listen():
        """The channel the apps listen to as well: news the second there is some. Without it, the next look (20 s) finds it."""
        import websocket
        while True:
            try:
                base, anon = cfg["url"].split("/functions/")[0].replace("https://", "wss://"), open("/opt/st/voice/public.key").read().strip()
                ws = websocket.create_connection(base + "/realtime/v1/websocket?apikey=" + anon + "&vsn=1.0.0", timeout=25)
                ws.send(json.dumps({"topic": "realtime:squawk", "event": "phx_join", "payload": {"config": {"broadcast": {"self": False}}}, "ref": "1"}))
                beat = time.time()
                while True:
                    try:
                        m = json.loads(ws.recv() or "{}")
                        if m.get("event") == "broadcast":
                            ring.set()
                    except websocket.WebSocketTimeoutException:
                        pass
                    if time.time() - beat > 20:
                        beat = time.time(); ws.send(json.dumps({"topic": "phoenix", "event": "heartbeat", "payload": {}, "ref": "h"}))
            except Exception as e:
                log("channel:", str(e)[:100]); time.sleep(15)

    threading.Thread(target=listen, daemon=True).start()
    log("ready,", THREADS, "threads"); bad = {}
    while True:
        wait = 20
        try:
            r = api("GET"); todo = [s for s in r["say"] if bad.get(s["file"], 0) < 3]
            if todo:
                s = todo[0]; t = time.time()
                try:
                    mp3, ms = record(s["text"], s["es"]); made = time.time() - t
                    if not mp3:
                        raise ValueError("nothing to say")
                    api("POST", "?file=" + s["file"], mp3, ms); log("%.1fs+%.1fs" % (made, time.time() - t - made), s["text"][:110])
                except urllib.error.HTTPError as e:
                    bad[s["file"]] = bad.get(s["file"], 0) + 1; log("refused", e.code, s["text"][:80])
                except Exception as e:
                    bad[s["file"]] = bad.get(s["file"], 0) + 1; log("failed", str(e)[:100], s["text"][:80])
                if len(bad) > 500:
                    bad.clear()
                continue
            if r.get("next") is not None and r["next"] <= 5:
                wait = 2                                              # a release is out and its figure is due any second
        except Exception as e:
            log("asking:", str(e)[:100])
        ring.wait(wait); ring.clear()


if __name__ == "__main__":
    if len(sys.argv) > 3 and sys.argv[1] == "say":
        t = time.time(); mp3, ms = record(sys.argv[3], sys.argv[2] == "es"); open("say.mp3", "wb").write(mp3); print(ms, "ms of speech in %.1fs" % (time.time() - t))
    else:
        main()
