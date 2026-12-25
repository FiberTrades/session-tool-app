// ============================================================
//  Session Terminal : figures-now  (Supabase Edge Function)
//
//  The figure of a release seconds after it is out (25 Dec 2026, Nestor: "can i have the news break after a few seconds and not minutes").
//  actuals-quick asks an AI to find a figure on the web, which only works once somebody has written about it (8 to 18 minutes, measured in
//  December). This one reads the publisher's own data service from the second of the release, every few seconds, and works the figure out as the
//  publisher does. Checked against the figures of September to December 2026 before it went in.
//    US: BLS (CPI, PPI, jobs, unemployment, earnings, JOLTS), Census (retail sales, durable goods), BEA (GDP, core PCE), the Fed's statement
//    UK: ONS (CPI, GDP, unemployment, retail sales)   Canada: Statistics Canada (CPI, jobs, GDP), Bank of Canada   Eurozone: ECB
//  Everything else (PMIs, sentiment, Australia, Japan ...) stays with actuals-quick, and so does anything a source here is late with.
//
//  st_minute_tick posts here at the minute of a release and again two and four minutes later while a figure is missing, and
//  { mode:"warm" } ten minutes before a US release: the BLS data carries no release date, so its latest month is noted down first and
//  only a LATER month counts as the new figure. The others carry their own release date, which must be today's.
//  A figure is written with actual_src 'official'; the table's trigger lets nothing change it afterwards. Then every open app is told
//  through the realtime channel "squawk" and nudge-cron sends its result nudge.
//
//  Guarded by the x-cron-key header (NUDGE_CRON_KEY). Deploy with "Verify JWT" OFF.
//  { mode:"dry" } returns what every source says now, writing nothing.
// ============================================================

import { createClient } from "jsr:@supabase/supabase-js@2";

// deno-lint-ignore no-explicit-any
type Any = any;
declare const EdgeRuntime: { waitUntil(p: Promise<unknown>): void };
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(SUPABASE_URL, SERVICE);
const wait = (ms: number) => new Promise((r) => setTimeout(r, ms));

type Ev = { event_date: string; at: string; currency: string; title: string; impact: string };
type Got = Record<string, string>;                      // "USD|CPI m/m" -> "0.3%"
type Src = { name: string; keys: string[]; read: (day: Date, base: Any, dry: boolean) => Promise<Got> };

// ---- numbers, as the publishers round them ----
const round = (v: number, d: number) => { const f = 10 ** d, r = Math.sign(v) * Math.round(Math.abs(v) * f + 1e-6) / f; return (Object.is(r, -0) ? 0 : r).toFixed(d); };
const pct = (a: number, b: number) => Number.isFinite(a) && Number.isFinite(b) && b !== 0 ? round((a / b - 1) * 100, 1) + "%" : "";
async function get(url: string, init: RequestInit = {}): Promise<string> {
  const ctl = new AbortController(), timer = setTimeout(() => ctl.abort(), 7000);
  try {
    const r = await fetch(url, { ...init, signal: ctl.signal, headers: { "user-agent": "Mozilla/5.0 (compatible; data reader)", accept: "*/*", ...(init.headers || {}) } });
    if (!r.ok) { await r.body?.cancel(); throw new Error("HTTP " + r.status); }
    return await r.text();
  } finally { clearTimeout(timer); }
}
const dayIn = (d: Date, tz: string) => new Intl.DateTimeFormat("en-CA", { timeZone: tz, year: "numeric", month: "2-digit", day: "2-digit" }).format(d);
const plain = (s: string) => s.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1").replace(/<(script|style)[\s\S]*?<\/\1>/gi, " ").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/<[^>]+>/g, " ")
  .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n)).replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/[‑–−]/g, "-").replace(/\s+/g, " ").trim();
function rss(xml: string) {
  return [...xml.matchAll(/<item[\s>][\s\S]*?<\/item>/gi)].slice(0, 40).map((m) => {
    const tag = (n: string) => plain((m[0].match(new RegExp("<" + n + "(?:\\s[^>]*)?>([\\s\\S]*?)</" + n + ">", "i")) || [])[1] || "");
    return { title: tag("title"), link: tag("link"), text: tag("description"), at: Date.parse(tag("pubDate")) };
  });
}

// ---- United States: BLS ----
const B = { cpi: "CUSR0000SA0", cpiY: "CUUR0000SA0", core: "CUSR0000SA0L1E", coreY: "CUUR0000SA0L1E", ppi: "WPSFD4", ppiC: "WPSFD49104", nfp: "CES0000000001", un: "LNS14000000", ahe: "CES0500000003", jolts: "JTS000000000000000JOL" };
async function blsRaw(): Promise<Record<string, Record<string, number>>> {
  const y = new Date().getUTCFullYear();
  const j = JSON.parse(await get("https://api.bls.gov/publicAPI/v2/timeseries/data/", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ seriesid: Object.values(B), startyear: String(y - 1), endyear: String(y) }) }));
  if (j.status !== "REQUEST_SUCCEEDED") throw new Error(String(j.message || j.status).slice(0, 120));
  const out: Record<string, Record<string, number>> = {};
  for (const s of j.Results.series) { const m: Record<string, number> = {}; for (const p of s.data) if (/^M(0\d|1[0-2])$/.test(p.period) && Number.isFinite(Number(p.value))) m[p.year + p.period.slice(1)] = Number(p.value); out[s.seriesID] = m; }
  return out;
}
const last = (m: Record<string, number>) => Object.keys(m || {}).sort().pop() || "";
const back = (k: string, n: number) => { const i = Number(k.slice(0, 4)) * 12 + Number(k.slice(4)) - 1 - n; return String(Math.floor(i / 12)) + String(i % 12 + 1).padStart(2, "0"); };
const bls: Src = {
  name: "BLS",
  keys: ["CPI m/m", "CPI y/y", "Core CPI m/m", "Core CPI y/y", "PPI m/m", "Core PPI m/m", "Non-Farm Employment Change", "Unemployment Rate", "Average Hourly Earnings m/m", "JOLTS Job Openings"].map((k) => "USD|" + k),
  read: async (_day, base, dry) => {
    const d = await blsRaw(), out: Got = {};
    const put = (title: string, id: string, f: (m: Record<string, number>, k: string) => string) => {
      const m = d[id], k = last(m); if (!k || (!dry && !(base && base[id] && k > base[id]))) return;   // the month after the one noted before the release
      const v = f(m, k); if (v) out["USD|" + title] = v;
    };
    const mm = (m: Record<string, number>, k: string) => pct(m[k], m[back(k, 1)]), yy = (m: Record<string, number>, k: string) => pct(m[k], m[back(k, 12)]);
    put("CPI m/m", B.cpi, mm); put("CPI y/y", B.cpiY, yy); put("Core CPI m/m", B.core, mm); put("Core CPI y/y", B.coreY, yy); put("PPI m/m", B.ppi, mm); put("Core PPI m/m", B.ppiC, mm);
    put("Non-Farm Employment Change", B.nfp, (m, k) => { const v = m[k] - m[back(k, 1)]; return Number.isFinite(v) ? Math.round(v) + "K" : ""; });
    put("Unemployment Rate", B.un, (m, k) => round(m[k], 1) + "%"); put("Average Hourly Earnings m/m", B.ahe, mm); put("JOLTS Job Openings", B.jolts, (m, k) => round(m[k] / 1000, 2) + "M");
    return out;
  },
};

// ---- United States: Census, BEA, the Fed ----
const today = (at: number, day: Date) => Number.isFinite(at) && at <= day.getTime() + 600_000 && dayIn(new Date(at), "America/New_York") === dayIn(day, "America/New_York");
const census: Src = {
  name: "Census", keys: ["USD|Retail Sales m/m", "USD|Durable Goods Orders m/m"],
  read: async (day, _b, dry) => {
    const out: Got = {};
    for (const i of rss(await get("https://www.census.gov/economic-indicators/indicator.xml?x=" + Date.now()))) {
      if (!dry && !today(i.at, day)) continue;
      const m = i.text.match(/\b[A-Z][a-z]+ 20\d\d(?: \([a-z]\))?: ([+-]?\d+(?:\.\d+)?)\*?\s*[^\w\s]? ?% Change/); if (!m) continue;
      const v = round(Number(m[1]), 1) + "%";
      if (/^Advance Monthly Sales for Retail/i.test(i.title)) out["USD|Retail Sales m/m"] ??= v;
      if (/^Advance Monthly Manufacturers/i.test(i.title)) out["USD|Durable Goods Orders m/m"] ??= v;
    }
    return out;
  },
};
const signed = (verb: string, n: string) => (/decreas|declin|fell/i.test(verb) ? "-" : "") + round(Number(n), 1) + "%";
const bea: Src = {
  name: "BEA", keys: ["Advance GDP q/q", "Prelim GDP q/q", "Final GDP q/q", "Core PCE Price Index m/m"].map((k) => "USD|" + k),
  read: async (day, _b, dry) => {
    const out: Got = {};
    for (const i of rss(await get("https://apps.bea.gov/rss/rss.xml?x=" + Date.now()))) {
      if (!dry && !today(i.at, day)) continue;
      if (/^GDP\W/.test(i.title) && /quarter/i.test(i.title) && !/county|metro|by state/i.test(i.title)) {
        const m = i.text.match(/Real gross domestic product \(GDP\) (increased|decreased) at an annual rate of (\d+(?:\.\d+)?) percent/i);
        if (m) for (const k of ["Advance", "Prelim", "Final"]) out["USD|" + k + " GDP q/q"] ??= signed(m[1], m[2]);
      }
      if (/Personal Income and Outlays/i.test(i.title)) {
        if (!/^https:\/\/(www\.)?bea\.gov\//.test(i.link)) continue;
        const t = plain(await get(i.link));   // the feed's summary stops before the price index
        const m = t.match(/Excluding food and energy, the PCE price index (increased|decreased) (\d+(?:\.\d+)?) percent/i) || (/Excluding food and energy, the PCE price index (?:was unchanged|did not change)/i.test(t) ? ["", "", "0"] : null);
        if (m) out["USD|Core PCE Price Index m/m"] ??= signed(m[1], m[2]);
        break;
      }
    }
    return out;
  },
};
// "4 to 4-1/4 percent"
const frac = (s: string) => { const m = s.trim().match(/^(\d+)(?:-(\d)\/(\d))?$/); return m ? Number(m[1]) + (m[2] ? Number(m[2]) / Number(m[3]) : 0) : s.trim().match(/^\d\/\d$/) ? Number(s.trim()[0]) / Number(s.trim()[2]) : Number(s); };
const fed: Src = {
  name: "Fed", keys: ["USD|Federal Funds Rate"],
  read: async (day, _b, dry): Promise<Got> => {
    const ymd = dayIn(day, "America/New_York").replaceAll("-", "");
    const i = rss(await get("https://www.federalreserve.gov/feeds/press_monetary.xml?x=" + Date.now())).find((x) => /FOMC statement/i.test(x.title) && (dry || x.link.includes("monetary" + ymd)));
    if (!i || !/^https:\/\/www\.federalreserve\.gov\//.test(i.link)) return {};
    const t = plain(await get(i.link)), m = t.match(/target range for the federal funds rate (?:by [\d\/\- ]+ percentage points? )?(?:to|at) (\d[\d\/.-]*) to (\d[\d\/.-]*) percent/i); if (!m) return {};
    const a = frac(m[1]), b = frac(m[2]); return a >= 0 && b > a && b - a <= 0.5 ? { "USD|Federal Funds Rate": a.toFixed(2) + "%-" + b.toFixed(2) + "%" } : {};
  },
};

// ---- Eurozone, Canada ----
const ecb: Src = {
  name: "ECB", keys: ["EUR|Main Refinancing Rate"],
  read: async (day, _b, dry): Promise<Got> => {
    const ymd = dayIn(day, "Europe/Berlin").replaceAll("-", "").slice(2);
    const i = rss(await get("https://www.ecb.europa.eu/rss/press.html?x=" + Date.now())).find((x) => /^Monetary policy decisions/i.test(x.title) && (dry || x.link.includes("mp" + ymd)));
    if (!i || !/^https:\/\/www\.ecb\.europa\.eu\//.test(i.link)) return {};
    const m = plain(await get(i.link)).match(/interest rates on the deposit facility, the main refinancing operations and the marginal lending facility will [a-z ]{4,40} (\d+(?:\.\d+)?) ?%, (\d+(?:\.\d+)?) ?% and (\d+(?:\.\d+)?) ?%/i);
    return m ? { "EUR|Main Refinancing Rate": Number(m[2]).toFixed(2) + "%" } : {};
  },
};
const boc: Src = {
  name: "Bank of Canada", keys: ["CAD|Overnight Rate"],
  read: async (day, _b, dry): Promise<Got> => {
    const i = rss(await get("https://www.bankofcanada.ca/content_type/press-releases/feed/?x=" + Date.now())).find((x) => /fad-press-release-\d{4}-\d\d-\d\d/.test(x.link) && (dry || x.link.includes(dayIn(day, "America/Toronto"))));
    const m = i && i.text.match(/target for the overnight rate (?:by \d+ basis points )?(?:to|at) (\d+(?:\.\d+)?) ?%/i);
    return m ? { "CAD|Overnight Rate": Number(m[1]).toFixed(2) + "%" } : {};
  },
};
const V: Record<string, [number, (a: number[]) => string]> = {
  "CAD|CPI m/m": [41690973, (a) => pct(a[0], a[1])], "CAD|Median CPI y/y": [108785714, (a) => round(a[0], 1) + "%"], "CAD|Trimmed CPI y/y": [108785715, (a) => round(a[0], 1) + "%"],
  "CAD|Employment Change": [2062811, (a) => round(a[0] - a[1], 1) + "K"], "CAD|Unemployment Rate": [2062815, (a) => round(a[0], 1) + "%"], "CAD|GDP m/m": [65201210, (a) => pct(a[0], a[1])],
};
const statcan: Src = {
  name: "Statistics Canada", keys: Object.keys(V),
  read: async (day, _b, dry) => {
    const j = JSON.parse(await get("https://www150.statcan.gc.ca/t1/wds/rest/getDataFromVectorsAndLatestNPeriods", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(Object.values(V).map((v) => ({ vectorId: v[0], latestN: 2 }))) }));
    const out: Got = {}, d0 = dayIn(day, "America/Toronto");
    for (const o of j) {
      const k = Object.keys(V).find((x) => V[x][0] === o?.object?.vectorId), p = (o?.object?.vectorDataPoint || []).slice().sort((a: Any, b: Any) => a.refPer < b.refPer ? 1 : -1);
      if (!k || p.length < 2 || p[0].value == null || p[1].value == null || (!dry && String(p[0].releaseTime || "").slice(0, 10) !== d0)) continue;
      out[k] = V[k][1](p.map((x: Any) => Number(x.value)));
    }
    return out;
  },
};

// ---- United Kingdom ----
const ons = (title: string, path: string, q = false): Src => ({
  name: "ONS " + title, keys: ["GBP|" + title],
  read: async (day, _b, dry): Promise<Got> => {
    const j = JSON.parse(await get("https://www.ons.gov.uk/" + path + "/data?x=" + Date.now()));
    if (!dry && String(j?.description?.releaseDate || "").slice(0, 10) !== dayIn(day, "Europe/London")) return {};
    const p = (q ? j.quarters : j.months || []).slice(-1)[0]; return p && Number.isFinite(Number(p.value)) && p.value !== "" ? { ["GBP|" + title]: round(Number(p.value), 1) + "%" } : {};
  },
});
const SRC: Src[] = [bls, census, bea, fed, ecb, boc, statcan,
  ons("CPI y/y", "economy/inflationandpriceindices/timeseries/d7g7/mm23"), ons("Core CPI y/y", "economy/inflationandpriceindices/timeseries/dko8/mm23"),
  ons("Unemployment Rate", "employmentandlabourmarket/peoplenotinwork/unemployment/timeseries/mgsx/lms"), ons("GDP m/m", "economy/grossdomesticproductgdp/timeseries/ecyx/mgdp"),
  ons("Prelim GDP q/q", "economy/grossdomesticproductgdp/timeseries/ihyq/pn2", true), ons("Retail Sales m/m", "businessindustryandtrade/retailindustry/timeseries/j5ec/drsi")];

// ---- the run ----
Deno.serve(async (req) => {
  const key = Deno.env.get("NUDGE_CRON_KEY");
  if (!key || req.headers.get("x-cron-key") !== key) return json({ error: "forbidden" }, 403);
  let body: Any = {};
  try { body = await req.json(); } catch (_) { body = {}; }
  try {
    if (body?.mode === "dry") {
      const o: Any = {}; await Promise.all(SRC.map(async (s) => { const t = Date.now(); try { o[s.name] = { ...(await s.read(new Date(), null, true)), ms: Date.now() - t }; } catch (e) { o[s.name] = String((e as Error)?.message || e).slice(0, 140); } })); return json(o, 200);
    }
    if (body?.mode === "ping") { await tell(); return json({ ok: true }, 200); }
    if (body?.mode === "warm") {
      const d = await blsRaw(), base: Any = {}; for (const k in d) base[k] = last(d[k]);
      await cache("figures:bls", { at: Date.now(), base }); return json({ base }, 200);
    }
    const work = run(key); try { EdgeRuntime.waitUntil(work); } catch (_) { /* */ }
    return json(await work, 200);
  } catch (e) { console.error("figures-now", String((e as Error)?.stack || e)); return json({ error: "failed" }, 500); }
});

const cache = (key: string, value: Any) => admin.from("worker_cache").upsert({ key, value, updated_at: new Date().toISOString() }, { onConflict: "key" });
async function run(cronKey: string) {
  const t0 = Date.now();
  const { data, error } = await admin.from("calendar_events").select("event_date,at,currency,title,impact,timed").is("actual", null)
    .gt("at", new Date(t0 - 6 * 60_000).toISOString()).lte("at", new Date(t0 + 5000).toISOString());
  if (error) return { error: error.message };
  const evs: Ev[] = (data || []).filter((e: Any) => e.timed !== false && /^(high|medium)$/i.test(e.impact || "")), k = (e: Ev) => e.currency + "|" + e.title;
  const srcs = SRC.filter((s) => evs.some((e) => s.keys.includes(k(e)))); if (!srcs.length) return { due: evs.length, covered: 0 };
  const at = Math.max(...evs.map((e) => Date.parse(e.at))), first = t0 - at < 60_000, end = t0 + (first ? 105_000 : 40_000);
  let base: Any = null;
  if (srcs.includes(bls)) { const { data: c } = await admin.from("worker_cache").select("value").eq("key", "figures:bls").maybeSingle(); if (c?.value?.at > t0 - 45 * 60_000) base = c!.value.base; }
  const wrote: string[] = [], errs: Record<string, string> = {}, tries: Record<string, number> = {}; let red = false;
  await Promise.all(srcs.map(async (s) => {
    const left = () => evs.filter((e) => s.keys.includes(k(e)) && !wrote.some((w) => w.startsWith(k(e) + "=")));
    // BLS answers 25 questions a day without a key: closer together at first, then further apart
    const gaps = s === bls ? (first ? [3000, 3000, 4000, 4000, 5000, 6000, 7000, 8000, 10000, 13000, 15000, 20000] : [30_000]) : null;
    for (let n = 0; left().length && Date.now() < end; n++) {
      tries[s.name] = n + 1;
      try {
        const got = await s.read(new Date(at), base, false);
        const rows = left().filter((e) => got[k(e)]);
        if (rows.length) {
          await Promise.all(rows.map(async (e) => {
            const { data: up } = await admin.from("calendar_events").update({ actual: got[k(e)], actual_src: "official" }).eq("event_date", e.event_date).eq("currency", e.currency).eq("title", e.title).is("actual", null).select("title");
            wrote.push(`${k(e)}=${got[k(e)]} +${Math.round((Date.now() - Date.parse(e.at)) / 1000)}s`); if (up?.length && /high/i.test(e.impact)) red = true;
          }));
          await tell();
        }
      } catch (e) { errs[s.name] = String((e as Error)?.message || e).slice(0, 120); }
      if (gaps && n >= gaps.length) break;
      await wait(gaps ? gaps[n] : Date.now() - t0 < 45_000 ? 2500 : 5000);
    }
  }));
  const line = { at: new Date(at).toISOString(), from: Math.round((t0 - at) / 1000), wrote, missing: evs.filter((e) => srcs.some((s) => s.keys.includes(k(e))) && !wrote.some((w) => w.startsWith(k(e) + "="))).map(k), tries, errs };
  console.log("[figures]", JSON.stringify(line));
  try { const { data: c } = await admin.from("worker_cache").select("value").eq("key", "figures:log").maybeSingle(); await cache("figures:log", { runs: (c?.value?.runs || []).concat([line]).slice(-60) }); } catch (_) { /* */ }
  if (red) { try { await fetch(`${SUPABASE_URL}/functions/v1/nudge-cron`, { method: "POST", headers: { "content-type": "application/json", "x-cron-key": cronKey }, body: JSON.stringify({ mode: "results" }) }).then((x) => x.text()); } catch (_) { /* */ } }
  return line;
}
// every open app reads the table at once; the message itself carries nothing
async function tell() {
  try { const r = await fetch(`${SUPABASE_URL}/realtime/v1/api/broadcast`, { method: "POST", headers: { "content-type": "application/json", apikey: SERVICE, authorization: "Bearer " + SERVICE }, body: JSON.stringify({ messages: [{ topic: "squawk", event: "new", payload: {} }] }) }); await r.body?.cancel(); if (!r.ok) console.error("figures-now tell", r.status); } catch (e) { console.error("figures-now tell", String(e)); }
}
function json(o: unknown, status: number) { return new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json" } }); }
