import { existsSync, readFileSync } from "node:fs";
import { gunzipSync } from "node:zlib";
import type { Route } from "@playwright/test";
import { recordedAt, recordedPlace } from "./routes";

/*
 * The map's own asks of the planner with no stack (E2E_NO_STACK,
 * e2e/noStack.ts): what every page draws whatever its route, from files.
 *
 *  - The chart's tiles, and the pictures of a field (its aerial, its
 *    diagram's runways) and of an airplane, a blank pixel, as
 *    e2e/outside.ts answers the basemap's: the suite asserts on the map's
 *    structure, layers and camera, never on a picture's pixels.
 *  - The ground's tiles one flat terrarium tile (fixtures/flat-terrain.png,
 *    240 m: 128, 240, 0, about C81's 788 ft, NASR), so the relief and the 3D
 *    view have a surface, and the pilot's view held on C81's runway is over
 *    its field (terrain.spec).
 *  - The overlay tiles, the e2e's cut of the cycle's around Chicago and
 *    Duluth (fixtures/overlay-tiles, which CI's stack serves too), by range
 *    as protomaps reads them.
 *  - The chart's editions, the airplanes' profiles, the layers' ages, the
 *    Class B fields, the airports in view, the obstacles and the airspace
 *    volumes from recorded/map.json (scripts/dev/record-stackless.py), the
 *    same answer for any box; the airports' index from its gzip; the TFRs
 *    of the day the routes were recorded, and what the page asks around
 *    wherever it is (the copilot's look around, the airspace ahead, the
 *    live feeds) from the recordings at C81, for a spec that answers only
 *    its route (planner.briefed()); the planner's status and a
 *    stream (the chart vision's detections) by path and query from
 *    recorded/streams.json; any ask recorded by its path and query
 *    (recorded/asks.json), for a spec that answers only its route, before
 *    those asked wherever the page is (the airspace ahead too); a POST by
 *    its path and body (recorded/posts.json); a field's photo and an FAA
 *    chart's page a blank pixel too.
 */

const file = (name: string) => readFileSync(new URL(name, import.meta.url));
const once = <T>(make: () => T) => {
  let made: T | undefined;
  return () => (made ??= make());
};

type Answer = { status: number; body: unknown };
const recorded = once(() => JSON.parse(file("../recorded/map.json").toString()) as Record<string, Answer>);
const index = once(() => gunzipSync(file("../recorded/airports-index.json.gz")));
const streams = once(() => JSON.parse(file("../recorded/streams.json").toString()) as Record<string, string>);
const tfrs = once(() => file("../recorded/tfrs.json"));
/** Asked wherever the page is: the recording at C81 for any position. */
const AROUND: Record<string, string> = {
  "/copilot/around": "../recorded/c81-kdlh/copilot-around.json",
  "/live/itws": "../recorded/c81-kdlh/itws.json",
  "/live/saa": "../recorded/c81-kdlh/saa.json",
  "/airspace/ahead": "../recorded/c81-kdlh/airspace-ahead.json",
};
/** A POST's answer by its path and body (recorded/posts.json, record-stackless.py --post). */
const posts = once(() => JSON.parse(file("../recorded/posts.json").toString()) as Record<string, unknown>);
/** A body as posts.json keys it: its JSON with the keys in order. */
const postKey = (path: string, body: unknown) => `${path} ${JSON.stringify(body, (_, v) => (v && typeof v === "object" && !Array.isArray(v) ? Object.fromEntries(Object.entries(v).sort()) : v))}`;
const flat = once(() => file("./flat-terrain.png"));
const overlays = once(() => JSON.parse(file("./overlay-tiles/overlays.json").toString()) as { name: string });
const archive = once(() => file(`./overlay-tiles/${overlays().name}.pmtiles`));

/** A file the planner sends (a ForeFlight pack), recorded by its path
 *  (record-stackless.py --file) under recorded/files, "/" as "__". */
const fileAt = (path: string) => new URL(`../recorded/files/${path.slice(1).replaceAll("/", "__")}`, import.meta.url);

/** Whether a planner path (past /api/planner) is a recorded file. */
export const isRecordedFile = (path: string) => existsSync(fileAt(path));

/** The recording of an ask like this one: the same path and the same
 *  words, what changes from run to run aside: a time (a forecast "at" the
 *  arrival, which moves with the seconds the spec took) or a list of fixes
 *  (a route drawn a little differently each run): /plates/flight by its
 *  route, /airport/KDLH/forecast-wind whatever the minute. */
const VOLATILE = /^\d{4}-\d\d-\d\dT|;/;
function likeAsked(url: URL) {
  const steady = (u: URL) =>
    [...u.searchParams]
      .filter(([, v]) => !VOLATILE.test(v))
      .sort()
      .join("&");
  const path = url.pathname.slice("/api/planner".length);
  if (![...url.searchParams].some(([, v]) => VOLATILE.test(v))) return undefined;
  for (const recorded of asksLike()) {
    const r = new URL(recorded, "http://r");
    if (r.pathname === path && steady(r) === steady(url)) return recordedAt(new URL(`/api/planner${recorded}`, url));
  }
  return undefined;
}
const asksLike = once(() => Object.keys(JSON.parse(file("../recorded/asks.json").toString()) as object));

/** One transparent pixel, a PNG (as e2e/outside.ts's). */
const BLANK = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==", "base64");

/** The archive's bytes a Range asks for, as the planner sends them (206). */
async function ranged(route: Route, bytes: Buffer) {
  const range = /bytes=(\d+)-(\d*)/.exec(route.request().headers()["range"] ?? "");
  if (!range) return route.fulfill({ body: bytes, contentType: "application/octet-stream" });
  const start = Number(range[1]);
  const end = Math.min(range[2] ? Number(range[2]) : bytes.length - 1, bytes.length - 1);
  await route.fulfill({
    status: 206,
    body: bytes.subarray(start, end + 1),
    headers: {
      "content-type": "application/octet-stream",
      "content-range": `bytes ${start}-${end}/${bytes.length}`,
      "accept-ranges": "bytes",
    },
  });
}

/** Answers a map ask of the planner (its path past /api/planner), or false
 *  where it is not one; the chart's editions are said to be `cycle`'s, the
 *  page's pinned cycle (e2e/test.ts), when one is given. */
export async function answerMapLayer(route: Route, url: URL, cycle: string): Promise<boolean> {
  const path = url.pathname.slice("/api/planner".length);
  if (route.request().method() === "POST") {
    const answer = posts()[postKey(path, route.request().postDataJSON())];
    if (answer === undefined) return false;
    await route.fulfill({ json: answer });
    return true;
  }
  if (route.request().method() !== "GET") return false;
  if (/^\/(chart-tile|airport-aerial|airport-diagram|airport-photo|approach-plate(-page)?|faa-chart\/page)\/|^\/airplanes\/[^/]+\/photo$/.test(path))
    await route.fulfill({ body: BLANK, contentType: "image/png" });
  else if (path.startsWith("/terrain-tile/")) await route.fulfill({ body: flat(), contentType: "image/png" });
  else if (path === "/overlay-tiles") await route.fulfill({ json: overlays() });
  else if (path === `/overlay-tiles/${overlays().name}.pmtiles`) await ranged(route, archive());
  else if (path === "/airports/index") await route.fulfill({ body: index(), contentType: "application/json" });
  else if (recordedAt(url) !== undefined) await route.fulfill({ json: recordedAt(url) });
  else if (existsSync(fileAt(path))) await route.fulfill({ body: readFileSync(fileAt(path)), contentType: "application/octet-stream" });
  else if (recordedPlace(url)) await route.fulfill(recordedPlace(url)!);
  else if (likeAsked(url) !== undefined) await route.fulfill({ json: likeAsked(url) });
  else if (AROUND[path]) await route.fulfill({ body: file(AROUND[path]), contentType: "application/json" });
  else if (path === "/tfrs") await route.fulfill({ body: tfrs(), contentType: "application/json" });
  else if (streams()[path + url.search] !== undefined)
    await route.fulfill({ body: streams()[path + url.search], contentType: "application/x-ndjson" });
  else if (path === "/chart") {
    const chart = recorded()["/chart"]!.body as object;
    await route.fulfill({ json: cycle ? { ...chart, chart_cycle: cycle } : chart });
  } else {
    const answer = recorded()[path];
    if (!answer) return false;
    await route.fulfill({ status: answer.status, json: answer.body });
  }
  return true;
}
