import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { basename, dirname, join } from "node:path";
import { expect, type BrowserContext, type Request, type TestInfo } from "@playwright/test";
import { answerMapLayer } from "./fixtures/mapLayers";
import { HAR_PAGE_URL, HAR_RECORDED_URL } from "./noStack";
import { BLANK, unlessLetGo } from "./outside";

/*
 * The specs answered from HARs (test.use({ har: true }); docs/CI.md, "HAR
 * specs"): Playwright's own routeFromHAR, recorded on the live stack with
 * HAR_UPDATE=1 and replayed with no stack. One HAR a test and project, all
 * in one folder, so their bodies, each kept once by its hash, are shared by
 * every spec: the airports index every map spec asks is one file.
 */

/** HAR_UPDATE=1, against the live stack: each `har` spec's asks recorded
 *  again into its HARs (routeFromHAR's update). */
export const HAR_UPDATE = !!process.env.HAR_UPDATE;

/** Recording, how long the page's asks are waited on after the test: none
 *  out for QUIET_MS, at most SETTLE_MS. */
const QUIET_MS = 2000;
const SETTLE_MS = 30_000;

/** Where the HARs are, and their bodies under it. A HAR's `_file` must stay
 *  inside the HAR's own folder (Playwright refuses one that escapes it), so
 *  every HAR sits in this one folder and points into _bodies/. */
export const HAR_DIR = "e2e/har";
export const BODIES = "_bodies";

/** A header no committed HAR may carry: the session, its cookie, the XSRF
 *  token and the gateway's own identity headers (security/*.java). Dropped
 *  on every recording (scrub) and checked on every HAR (e2e/har.test.ts). */
export const SECRET_HEADER = /^(cookie|set-cookie|authorization|proxy-authorization|x-pilot-id|x-client-id)$|xsrf|csrf|token|session/i;

/** What changes in every answer and nothing reads: kept out of the HAR so a
 *  recording again differs only where the answers do. */
const NOISE_HEADER = /^(date|x-request-id|etag|expires)$/i;

/** The planner's pictures (the chart's tiles, a field's aerial, diagram and
 *  photo, a plate's page, an airplane's photo): a blank pixel, as
 *  e2e/outside.ts answers the basemap's. The suite asserts on the map's
 *  structure, never a picture's pixels, and a HAR of every tile was most of
 *  its megabytes. */
const PICTURE =
  /^\/api\/planner\/(chart-tile|airport-aerial|airport-diagram|airport-photo|approach-plate(-page)?|faa-chart\/page)\/|^\/api\/planner\/airplanes\/[^/]+\/photo$/;
const TERRAIN = /^\/api\/planner\/terrain-tile\//;
const DIAGNOSTICS = "/api/diagnostics";
const CHART = "/api/planner/chart";
/** Answered as with no stack (fixtures/mapLayers.ts), never recorded: the
 *  overlay archive, read by byte range, of which a HAR keeps only the first
 *  range read; and the airports in view, whose answer differs with every
 *  box and every hour's weather (they were 34 MB of the HARs' 49 MB), one
 *  recording of the specs' area for any box. */
const LAYER = /^\/api\/planner\/(overlay-tiles(\/[^/]+\.pmtiles)?|airports\/in-view)$/;

/** What the HAR holds: every /api/ ask but those answered here (above), so
 *  neither the recording nor the replay sees them. */
const RECORDED =
  /^https?:\/\/[^/]+\/api\/(?!diagnostics(?:[?#]|$)|planner\/(?:overlay-tiles|airports\/in-view)(?:[/?#]|$)|planner\/(?:chart-tile|terrain-tile|airport-aerial|airport-diagram|airport-photo|approach-plate|approach-plate-page|faa-chart\/page)\/|planner\/airplanes\/[^/?#]+\/photo(?:[?#]|$))/;

/** The ground's tiles one flat terrarium tile (fixtures/flat-terrain.png,
 *  240 m, about C81's 788 ft, NASR): the relief and the 3D view have a
 *  surface, and which tiles a camera asks varies from run to run. */
const FLAT = readFileSync(new URL("./fixtures/flat-terrain.png", import.meta.url));

/** One HAR a test and project (a spec's tests run at once, and each context
 *  writes its HAR whole): <spec>.<project>-<test>.har. */
function harOf(testInfo: TestInfo) {
  const slug = testInfo.title
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 60);
  return join(HAR_DIR, `${basename(testInfo.file, ".spec.ts")}.${testInfo.project.name}-${slug}.har`);
}

/** An instant in a query (a forecast "at" a leg's arrival): the page's day
 *  is pinned at NOON but runs on with the test's seconds, so it is put on its
 *  hour, recording and replaying alike. */
const INSTANT = /^\d{4}-\d\d-\d\dT[\d:.]+Z$/;
const BOX = ["south", "west", "north", "east"] as const;
type Box = { s: number; w: number; n: number; e: number };

function boxOf(url: URL): Box | undefined {
  if (!BOX.every((k) => url.searchParams.has(k))) return undefined;
  const at = (k: (typeof BOX)[number]) => Number(url.searchParams.get(k));
  return { s: at("south"), w: at("west"), n: at("north"), e: at("east") };
}
/** A box ask's kind: its path and every parameter but the box's. */
const kindOf = (url: URL) =>
  `${url.pathname}?${[...url.searchParams]
    .filter(([k]) => !(BOX as readonly string[]).includes(k))
    .map(([k, v]) => `${k}=${v}`)
    .sort()
    .join("&")}`;
const area = (b: Box) => Math.max(0, b.n - b.s) * Math.max(0, b.e - b.w);
/** How much of a and b is the same (intersection over union), then how
 *  near their centres are, so the box most like the one asked comes first. */
function likeness(a: Box, b: Box) {
  const both = area({ s: Math.max(a.s, b.s), w: Math.max(a.w, b.w), n: Math.min(a.n, b.n), e: Math.min(a.e, b.e) });
  const overlap = both / (area(a) + area(b) - both || 1);
  const apart = Math.hypot((a.s + a.n - b.s - b.n) / 2, (a.w + a.e - b.w - b.e) / 2);
  return overlap - apart * 1e-6;
}

/** What rides on an ask, there or not as the frames fell, and changes
 *  nothing in its answer: the chart's cycle (`c`, a cache key the planner
 *  does not read, there once /chart has answered) and `ahead` (the Recents
 *  and Saved planned before the pilot asks, only queued behind the pilot's
 *  own chart reads). Taken off, recording and replaying alike. */
const RIDERS = ["c", "ahead"];
/** `url` with RIDERS off; only where there, as a change writes the whole query again. */
function offRiders(url: URL) {
  for (const key of RIDERS) if (url.searchParams.has(key)) url.searchParams.delete(key);
  return url;
}

type Asked = { raw: string; url: URL };
/** What a spec's HARs answer, this test's first: each "METHOD url", its
 *  GETs, to fold an ask into, and its entries, for harFetch. */
function readHars(paths: string[]) {
  const asks = new Set<string>();
  const gets: Asked[] = [];
  const posts: { url: string; body: string }[] = [];
  const entries: Entry[] = [];
  for (const path of paths)
    for (const entry of (JSON.parse(readFileSync(path, "utf8")) as Har).log.entries) {
      const { request } = entry;
      entries.push(entry);
      asks.add(`${request.method} ${request.url}`);
      if (request.method === "GET") gets.push({ raw: request.url, url: new URL(request.url) });
      if (request.method === "POST" && request.postData) posts.push({ url: request.url, body: bodyOf(request.postData).toString() });
    }
  return { asks, gets, posts, entries };
}

/** The first of `found` by `score`, highest first (so this test's own on a tie). */
const best = <T>(found: T[], score: (t: T) => number) =>
  found.reduce<T | undefined>((top, t) => (top === undefined || score(t) > score(top) ? t : top), undefined);

/** A body as a HAR holds it: a file in the store, or its text. */
export const bodyOf = (content: Content & { text?: string; encoding?: string }) =>
  content._file
    ? readFileSync(join(HAR_DIR, content._file))
    : Buffer.from(content.text ?? "", content.encoding === "base64" ? "base64" : "utf8");

/** A JSON object's fields, or nothing for a body that is not one (a file sent). */
function fieldsOf(body: string): Record<string, unknown> | undefined {
  try {
    const json: unknown = JSON.parse(body);
    return json && typeof json === "object" && !Array.isArray(json) ? (json as Record<string, unknown>) : undefined;
  } catch {
    return undefined;
  }
}

/**
 * A POST's body as its HARs key it, `url` as they do (asRecorded): as sent
 * where one holds it; else, for a JSON body, the recorded one to the same
 * URL with the most fields the same. What the page posts as answers fall
 * (the NOTAMs ranked by the nav log's time and the runways picked by the
 * winds) differs with how fast the stack answered, which the replay's does
 * at once.
 */
export function postedAs(url: string, body: string | null, har: ReturnType<typeof readHars>) {
  const asked = body === null ? undefined : fieldsOf(body);
  if (!asked || har.posts.some((p) => p.url === url && p.body === body)) return body;
  const alike = (recorded: string) => {
    const fields = fieldsOf(recorded);
    return fields ? Object.keys(asked).filter((k) => JSON.stringify(asked[k]) === JSON.stringify(fields[k])).length : -1;
  };
  return (
    best(
      har.posts.filter((p) => p.url === url),
      (p) => alike(p.body),
    )?.body ?? body
  );
}

/**
 * An ask as its HARs key it: what moves from run to run put the same each
 * time. The page's address is the one recorded at, and RIDERS are taken
 * off. An instant goes on its hour. A GET none of them holds, when the
 * recording is of a page that asked as the frames and the answers fell:
 *  - a map box (the camera's early boxes on its way to the route) is the
 *    recorded box of its kind most like it, which the next box supersedes;
 *  - an ask on the way to a fuller one (the briefing before the route's
 *    fixes came) is the recorded one with all its parameters and the
 *    fewest more, which the page asks next.
 * Anything else stays as asked, and fails the test as unrecorded.
 */
export function asRecorded(asked: string, method: string, har: ReturnType<typeof readHars>) {
  const url = new URL(asked.startsWith(HAR_PAGE_URL) ? HAR_RECORDED_URL + asked.slice(HAR_PAGE_URL.length) : asked);
  offRiders(url);
  for (const [key, value] of url.searchParams) if (INSTANT.test(value)) url.searchParams.set(key, `${value.slice(0, 13)}:00:00.000Z`);
  const now = url.toString();
  if (method !== "GET" || har.asks.has(`GET ${now}`)) return now;
  const box = boxOf(url);
  if (box) {
    const like = best(
      har.gets.filter((g) => boxOf(g.url) && kindOf(g.url) === kindOf(url)),
      (g) => likeness(box, boxOf(g.url)!),
    );
    return like?.raw ?? now;
  }
  // A feed asked where the airplane is (the dry run's or a flight's
  // airspace ahead, copilot around): where it is when the page asks moves
  // with the run's own seconds, so it is the recorded one of its feed
  // nearest it (PR #739: terrain.spec asked lat=42.410000000000004).
  const lat = Number(url.searchParams.get("lat"));
  const lon = Number(url.searchParams.get("lon"));
  if (url.searchParams.has("lat") && url.searchParams.has("lon")) {
    const near = best(
      har.gets.filter((g) => g.url.pathname === url.pathname && g.url.searchParams.has("lat") && g.url.searchParams.has("lon")),
      (g) => -Math.hypot(Number(g.url.searchParams.get("lat")) - lat, Number(g.url.searchParams.get("lon")) - lon),
    );
    if (near) return near.raw;
  }
  const fuller = best(
    har.gets.filter((g) => g.url.pathname === url.pathname && [...url.searchParams].every(([k, v]) => g.url.searchParams.get(k) === v)),
    (g) => -[...g.url.searchParams].length,
  );
  return fuller?.raw ?? now;
}

type Header = { name: string; value: string };
export type Content = { _file?: string; [key: string]: unknown };
export type Entry = {
  /** Playwright's: an ask of Node's (route.fetch), and a page's ask a route answered. */
  _apiRequest?: boolean;
  _wasFulfilled?: boolean;
  request: { method: string; url: string; headers: Header[]; cookies?: unknown[]; postData?: Content & { text?: string } };
  response: { status: number; headers: Header[]; cookies?: unknown[]; content: Content & { mimeType?: string } };
};
export type Har = { log: { entries: Entry[] } };

/** A body Playwright wrote beside the recording, copied into the shared
 *  store unless the same answer, from this spec or another, is there. */
function intoStore(content: Content | undefined, recorded: string) {
  if (!content?._file) return;
  const to = join(HAR_DIR, BODIES, content._file);
  if (!existsSync(to)) copyFileSync(join(dirname(recorded), content._file), to);
  content._file = `${BODIES}/${content._file}`;
}

/**
 * The HAR just recorded (in the test's own output folder, so no other test's
 * recording is half-written beside it), made fit to commit as `path`: no
 * secret header and no cookie (SECRET_HEADER), no header that only changes,
 * the request's headers but its type (Playwright's lookup reads only that,
 * for a multipart boundary), no answer of the spec's own, an ask asked
 * again kept once (the lookup answers the first), and its bodies in the
 * shared store.
 */
function scrub(recorded: string, path: string, fetched: Entry[]) {
  const har = JSON.parse(readFileSync(recorded, "utf8")) as Har;
  har.log.entries.push(...fetched);
  mkdirSync(join(HAR_DIR, BODIES), { recursive: true });
  const seen = new Set<string>();
  har.log.entries = har.log.entries.filter(({ request, response, _apiRequest, _wasFulfilled }) => {
    // A spec's own answer (page.route's fulfil) is the spec's, answered by
    // it again on replay, but the chart's with its cycle pinned (e2e/test.ts),
    // which the replay's lookup answers.
    if (_wasFulfilled && new URL(request.url).pathname !== CHART) return false;
    // As the replay asks it: the recorder keeps the URL as the page asked
    // it, not always as the route sent it on.
    request.url = offRiders(new URL(request.url)).toString();
    // A route.fetch's answer (harFetch) is kept apart from the page's own.
    const key = `${_apiRequest ? "fetch " : ""}${request.method} ${request.url} ${request.postData?._file ?? request.postData?.text ?? ""}`;
    if (seen.has(key)) return false;
    seen.add(key);
    request.headers = request.headers.filter((h) => h.name.toLowerCase() === "content-type");
    response.headers = response.headers.filter((h) => !SECRET_HEADER.test(h.name) && !NOISE_HEADER.test(h.name));
    request.cookies = [];
    response.cookies = [];
    intoStore(request.postData, recorded);
    intoStore(response.content, recorded);
    return true;
  });
  // The route.fetch answers last: the HAR's lookup answers the page with
  // an ask's first entry, the page's own (the chart's cycle pinned), and
  // harFetch reads the fetched one. (Playwright's recorder keeps no
  // route.fetch of a routeFromHAR context: harFetch adds them.)
  // And an ask the page gave up on before its answer came (status -1),
  // after any answer to the same: the lookup gives the first, and one the
  // RIDERS made the same as another must not be the one that hangs.
  const last = (e: Entry) => 2 * Number(!!e._apiRequest) + Number(e.response.status < 0);
  har.log.entries.sort((a, b) => last(a) - last(b));
  writeFileSync(path, JSON.stringify(har));
  rmSync(dirname(recorded), { recursive: true, force: true });
}

/** A `har` context's HARs, what it asked them for that they do not hold,
 *  and, recording, its route.fetch answers (e2e/harFetch.ts) and the
 *  folder their bodies go to until scrub puts them in the store. */
export const answering = new WeakMap<
  BrowserContext,
  { har: ReturnType<typeof readHars>; unrecorded: string[]; fetched: Entry[]; folder: string }
>();

/**
 * The context of a `har` spec answered from its HAR (or recording into it),
 * and, after the test, what it asked that the HAR does not hold: the test
 * fails with each one named, as a no-stack spec does (noStack.ts).
 */
export async function routeFromHar(context: BrowserContext, testInfo: TestInfo) {
  const path = harOf(testInfo);
  const recorded = testInfo.outputPath("har", "recorded.har");
  const unrecorded: string[] = [];
  // First, so asked last: what neither the spec, the HAR nor the stubs
  // below answered.
  if (!HAR_UPDATE)
    await context.route(/\/api\//, (route) => {
      const ask = route.request();
      // A POST with its body, which the lookup matches whole.
      unrecorded.push(`${ask.method()} ${ask.url()}${ask.postData() ? ` ${ask.postData()!.slice(0, 400)}` : ""}`);
      return route.abort("connectionrefused");
    });
  // Recording, the asks still out (a nav log the stack is still working
  // out, and the asks its answer brings: the NOTAMs ranked by its time),
  // which the replay, answered at once, asks within the test.
  const out = new Set<Request>();
  if (HAR_UPDATE) {
    context.on("request", (ask) => RECORDED.test(ask.url()) && out.add(ask));
    context.on("requestfinished", (ask) => out.delete(ask));
    context.on("requestfailed", (ask) => out.delete(ask));
  }
  // The spec's other tests' HARs, then this test's own (so asked first):
  // what the page asks ahead at idle (the Saved and Recents) falls in one
  // test's recording and not another's, as the frames fell.
  const spec = `${basename(testInfo.file, ".spec.ts")}.`;
  const siblings = HAR_UPDATE
    ? []
    : readdirSync(HAR_DIR).filter((f) => f.startsWith(spec) && f.endsWith(".har") && join(HAR_DIR, f) !== path);
  const options = { url: RECORDED, notFound: "fallback" } as const;
  for (const sibling of siblings) await context.routeFromHAR(join(HAR_DIR, sibling), options);
  // None of its own where the test skips itself on this project (a
  // desktop's layout), which its beforeEach says after the context is made.
  const own = HAR_UPDATE || existsSync(path);
  if (own)
    await context.routeFromHAR(HAR_UPDATE ? recorded : path, {
      ...options,
      update: HAR_UPDATE,
      updateMode: "minimal",
      updateContent: "attach",
    });
  // After the HARs, so asked first: the ask as they key it, which their
  // lookup and the recording then read. Recording, it is asked of the
  // stack as it is.
  const har = readHars(HAR_UPDATE ? [] : [...(own ? [path] : []), ...siblings.map((f) => join(HAR_DIR, f))]);
  const fetched: Entry[] = [];
  answering.set(context, { har, unrecorded, fetched, folder: dirname(recorded) });
  await context.route(RECORDED, (route) => {
    const ask = route.request();
    const url = asRecorded(ask.url(), ask.method(), har);
    const posted = postedAs(url, ask.postData(), har);
    return route.fallback({ url, ...(posted !== ask.postData() && { postData: posted! }) });
  });
  // Each let go where the test ends with the page still asking (outside.ts).
  await context.route(
    (url) => PICTURE.test(url.pathname),
    (route) => unlessLetGo(() => route.fulfill({ body: BLANK, contentType: "image/png" })),
  );
  await context.route(
    (url) => LAYER.test(url.pathname),
    (route) =>
      unlessLetGo(async () => void ((await answerMapLayer(route, new URL(route.request().url()), "")) || (await route.fallback()))),
  );
  await context.route(
    (url) => TERRAIN.test(url.pathname),
    (route) => unlessLetGo(() => route.fulfill({ body: FLAT, contentType: "image/png" })),
  );
  // The page's own fault and speed reports (lib/diagnostics), different in
  // every run and answered with nothing the page reads.
  await context.route(
    (url) => url.pathname === DIAGNOSTICS,
    (route) => unlessLetGo(() => route.fulfill({ status: 204 })),
  );
  return async () => {
    if (HAR_UPDATE) {
      // Its asks answered and none asked for QUIET_MS (a stream that never
      // ends, at most SETTLE_MS), so the HAR holds what the test's page
      // would ask had the stack answered at once.
      let since = Date.now();
      const quiet = () => {
        if (out.size) since = Date.now();
        return Date.now() - since >= QUIET_MS;
      };
      await expect
        .poll(quiet, { timeout: SETTLE_MS, intervals: [100] })
        .toBe(true)
        .catch(() => undefined); // a stream still open: the HAR as it is
      // The HAR is written as its context closes: closed here, so it can be
      // scrubbed before anything reads it.
      await context.close();
      scrub(recorded, path, fetched);
      return;
    }
    if (unrecorded.length)
      throw new Error(
        `Not in ${path}: ${[...new Set(unrecorded)].join(", ")}. Record it again on the live stack (HAR_UPDATE=1; docs/CI.md, "HAR specs"), or answer it in the spec (page.route).`,
      );
  };
}
