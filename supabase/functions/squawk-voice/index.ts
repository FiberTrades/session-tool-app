// ============================================================
//  Session Terminal : squawk-voice  (Supabase Edge Function)
//
//  Between the squawk and the recorder on our server (cloud/voice/st_voice.py). The recorder asks "what is there to say?" and gets the
//  sentences that have no recording yet; it sends each one back as an MP3, which is stored under the name the apps look for
//  (_shared/squawk_words.js, the app's own wording). It can only fill in sentences this function itself worked out.
//
//    GET                      -> { say: [{ file, text, es }], next: seconds to the next release (or null) }
//    POST ?file=en/<name>.mp3 -> body: the MP3
//
//  Same secret as cloud-agent (x-agent-key). Deploy with "Verify JWT" OFF.
// ============================================================
import { createClient } from "jsr:@supabase/supabase-js@2";
import { title, words as W } from "../_shared/squawk_words.js";

// deno-lint-ignore no-explicit-any
type Any = any;
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const KEY = Deno.env.get("CLOUD_AGENT_KEY") || "";
const MIN = 60_000, BUCKET = "squawk-voice", KEEP = 3 * 24 * 60 * MIN;
const json = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
function same(a: string, b: string): boolean { if (!a || !b || a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; }

type Ev = { at: number; cur: string; title: string; red: boolean; fc: string; pv: string; act: string };
type Say = { file: string; text: string; es: boolean };

// Every sentence an app could want now, most urgent first.
function wanted(evs: Ev[], heads: Any[], now: number): Say[] {
  const out: Say[] = [], late: Say[] = [];
  const add = (l: Say[], f: (es: boolean) => string) => { for (const es of [false, true]) { const s = f(es); if (s) l.push({ file: W.file(s, es), text: W.aloud(s, es), es }); } };
  for (const e of evs) if (e.act && now - e.at < 60 * MIN && e.at <= now) { add(out, (es) => W.fig(e, es, title, false)); }
  for (const h of heads) add(out, (es) => (es ? h.es || h.en : h.en) + ".");
  const at = new Map<number, Ev[]>();
  for (const e of evs) if (e.red && e.at > now - MIN) at.set(e.at, (at.get(e.at) || []).concat([e]));
  for (const l of at.values()) {
    // an app only names the countries its member follows: one sentence per possible set of them
    const curs = [...new Set(l.map((e) => e.cur))].sort().slice(0, 4);
    for (let m = (1 << curs.length) - 1; m > 0; m--) {
      const some = l.filter((e) => { const i = curs.indexOf(e.cur); return i >= 0 && !!(m & (1 << i)); });
      add(out, (es) => W.soon(some, es, title, false)); add(out, (es) => W.out(some, es, title));
      add(late, (es) => W.soon(some, es, title, true));
    }
  }
  for (const e of evs) if (e.act && now - e.at < 60 * MIN && e.at <= now) add(late, (es) => W.fig(e, es, title, true));
  const seen = new Set<string>();
  return out.concat(late).filter((s) => s.text.length <= 420 && !seen.has(s.file) && !!seen.add(s.file));
}

async function plan(now: number): Promise<{ all: Say[]; next: number | null }> {
  const [c, h] = await Promise.all([
    admin.from("calendar_events").select("at,currency,title,impact,forecast,previous,actual").eq("timed", true).gte("at", new Date(now - 60 * MIN).toISOString()).lte("at", new Date(now + 40 * MIN).toISOString()).limit(200),
    admin.from("squawk_lines").select("en,es,at,created_at").eq("keep", true).gte("created_at", new Date(now - 15 * MIN).toISOString()).order("id", { ascending: false }).limit(12),
  ]);
  if (c.error) throw new Error(c.error.message);
  const evs: Ev[] = (c.data || []).filter((e: Any) => /^(high|medium)$/i.test(e.impact || "")).map((e: Any) => ({ at: Date.parse(e.at), cur: String(e.currency || "").toUpperCase(), title: e.title, red: /high/i.test(e.impact), fc: e.forecast || "", pv: e.previous || "", act: e.actual || "" }));
  const heads = (h.data || []).filter((x: Any) => x.en && now - Date.parse(x.at) < 60 * MIN);
  const soon = evs.filter((e) => e.at > now - 3 * MIN && !e.act).map((e) => e.at).sort((a, b) => a - b)[0];
  return { all: wanted(evs, heads, now), next: soon === undefined ? null : Math.max(0, Math.round((soon - now) / 1000)) };
}

Deno.serve(async (req) => {
  if (!KEY || !same(req.headers.get("x-agent-key") || "", KEY)) return json({ error: "forbidden" }, 403);
  const now = Date.now();
  try {
    if (req.method === "GET") {
      const { all, next } = await plan(now);
      let have = new Set<string>();
      if (all.length) { const { data, error } = await admin.from("squawk_voice").select("file").in("file", all.map((s) => s.file)); if (error) throw new Error(error.message); have = new Set((data || []).map((r: Any) => r.file)); }
      if (new Date(now).getUTCMinutes() === 7 && Math.random() < 0.2) await tidy(now);
      return json({ say: all.filter((s) => !have.has(s.file)).slice(0, 12), next });
    }
    if (req.method !== "POST") return json({ error: "method" }, 405);
    const file = new URL(req.url).searchParams.get("file") || "";
    if (!/^(en|es)\/[0-9a-f]{16}\.mp3$/.test(file)) return json({ error: "bad file" }, 400);
    const s = (await plan(now)).all.find((x) => x.file === file);
    if (!s) return json({ error: "not asked for" }, 409);
    const mp3 = new Uint8Array(await req.arrayBuffer());
    if (mp3.length < 500 || mp3.length > 1_000_000 || !(mp3[0] === 0xff || (mp3[0] === 0x49 && mp3[1] === 0x44))) return json({ error: "not an mp3" }, 400);
    const up = await admin.storage.from(BUCKET).upload(file, mp3, { contentType: "audio/mpeg", cacheControl: "3600", upsert: true });
    if (up.error) throw new Error(up.error.message);
    const { error } = await admin.from("squawk_voice").upsert({ file, said: s.text, ms: Number(req.headers.get("x-ms")) || null }, { onConflict: "file" });
    if (error) throw new Error(error.message);
    return json({ ok: true });
  } catch (e) { console.error("squawk-voice", String((e as Error)?.stack || e)); return json({ error: "failed" }, 500); }
});

async function tidy(now: number) {
  const { data } = await admin.from("squawk_voice").select("file").lt("created_at", new Date(now - KEEP).toISOString()).limit(200);
  const old = (data || []).map((r: Any) => r.file); if (!old.length) return;
  const { error } = await admin.storage.from(BUCKET).remove(old); if (!error) await admin.from("squawk_voice").delete().in("file", old);
}
