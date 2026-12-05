import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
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

/** An instant in a query (a forecast "at" a leg's arrival, an alternate's
 *  ETA): the page's day is pinned at NOON but runs on with the test's
 *  seconds, which the recording, waiting on the stack, spends more of than
 *  the replay, so it is put on its hour, recording and replaying alike.
 *  Not page.clock, which would hold every instant still: installed, it
 *  fakes the page's timers and performance (e2e/test.ts, dayFrom). */
const INSTANT = /^\d{4}-\d\d-\d\dT[\d:.]+Z$/;

/** What a test's HAR holds, for harFetch. */
const readHar = (path: string) => (JSON.parse(readFileSync(path, "utf8")) as Har).log.entries;

/** A body as a HAR holds it: a file in the store, or its text. */
export const bodyOf = (content: Content & { text?: string; encoding?: string }) =>
  content._file
    ? readFileSync(join(HAR_DIR, content._file))
    : Buffer.from(content.text ?? "", content.encoding === "base64" ? "base64" : "utf8");

/**
 * An ask as its HARs key it, which Playwright's lookup then finds by its
 * whole URL, method and body, as stock: the page's address put back on the
 * one recorded at (a run's own port, E2E_HAR_PORT), and an instant on its
 * hour. Everything else the page asks the same in every run (docs/CI.md,
 * "HAR specs"), and an ask no HAR holds fails the test, named.
 */
export function asRecorded(asked: string) {
  const url = new URL(asked.startsWith(HAR_PAGE_URL) ? HAR_RECORDED_URL + asked.slice(HAR_PAGE_URL.length) : asked);
  for (const [key, value] of url.searchParams) if (INSTANT.test(value)) url.searchParams.set(key, `${value.slice(0, 13)}:00:00.000Z`);
  return url.toString();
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
  // An answer the page let go before it was whole (a nav log's stream, the
  // route changed or the page left under it) is one that never came
  // (status -1), which Playwright's replay leaves unanswered, as the stack
  // had: answered whole at once, the page went on to what it asks once the
  // plan is in, which the recording never reached.
  for (const { response } of har.log.entries)
    if (response.status >= 200 && response.status !== 204 && !response.content._file && response.content.text === undefined)
      response.status = -1;
  // The route.fetch answers last: the HAR's lookup answers the page with
  // an ask's first entry, the page's own (the chart's cycle pinned), and
  // harFetch reads the fetched one. (Playwright's recorder keeps no
  // route.fetch of a routeFromHAR context: harFetch adds them.)
  // And an ask that never came after any answer to the same, kept first
  // below: one asked again must not be the one that hangs.
  const last = (e: Entry) => 2 * Number(!!e._apiRequest) + Number(e.response.status < 0);
  har.log.entries.sort((a, b) => last(a) - last(b));
  har.log.entries = har.log.entries.filter(({ request, response, _apiRequest, _wasFulfilled }) => {
    // A spec's own answer (page.route's fulfil) is the spec's, answered by
    // it again on replay, but the chart's with its cycle pinned (e2e/test.ts),
    // which the replay's lookup answers.
    if (_wasFulfilled && new URL(request.url).pathname !== CHART) return false;
    // As the replay asks it: the recorder keeps the URL as the page asked
    // it, not always as the route sent it on.
    request.url = asRecorded(request.url);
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
  writeFileSync(path, JSON.stringify(har));
  rmSync(dirname(recorded), { recursive: true, force: true });
}

/** A `har` context's HARs, what it asked them for that they do not hold,
 *  and, recording, its route.fetch answers (e2e/harFetch.ts) and the
 *  folder their bodies go to until scrub puts them in the store. */
export const answering = new WeakMap<BrowserContext, { entries: Entry[]; unrecorded: string[]; fetched: Entry[]; folder: string }>();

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
  // No read ahead (the Recents and Saved planned once the page is idle,
  // usePlanAhead; Fly Here's nav log before the tap, useFlyHere), as on a
  // connection the pilot asked to spare: whether a test's page fell idle
  // for one, and for which, was as the frames fell, recording or not, and
  // no HAR spec is about it.
  await context.addInitScript(() =>
    Object.defineProperty(Navigator.prototype, "connection", { get: () => ({ saveData: true }), configurable: true }),
  );
  // Recording, the asks still out (a nav log the stack is still working
  // out, and the asks its answer brings: the NOTAMs ranked by its time),
  // which the replay, answered at once, asks within the test.
  const out = new Set<Request>();
  if (HAR_UPDATE) {
    context.on("request", (ask) => RECORDED.test(ask.url()) && out.add(ask));
    context.on("requestfinished", (ask) => out.delete(ask));
    context.on("requestfailed", (ask) => out.delete(ask));
  }
  // None of its own where the test skips itself on this project (a
  // desktop's layout), which its beforeEach says after the context is made.
  const own = HAR_UPDATE || existsSync(path);
  if (own)
    await context.routeFromHAR(HAR_UPDATE ? recorded : path, {
      url: RECORDED,
      notFound: "fallback",
      update: HAR_UPDATE,
      updateMode: "minimal",
      updateContent: "attach",
    });
  // After the HAR, so asked first: the ask as it keys it (asRecorded),
  // which its lookup reads, and the recording, and the stack is asked.
  const entries = HAR_UPDATE || !own ? [] : readHar(path);
  const fetched: Entry[] = [];
  answering.set(context, { entries, unrecorded, fetched, folder: dirname(recorded) });
  await context.route(RECORDED, (route) => route.fallback({ url: asRecorded(route.request().url()) }));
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
    // A test that skipped itself on this project (a desktop's layout) has
    // no HAR of its own, recorded or not.
    if (HAR_UPDATE && testInfo.status === "skipped") {
      await context.close();
      return void rmSync(dirname(recorded), { recursive: true, force: true });
    }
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
