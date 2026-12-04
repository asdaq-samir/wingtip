import type { BrowserContext } from "@playwright/test";

/*
 * No live internet in the browser suite (docs/CI.md, "Rules"): on CI a
 * request to any host but the stack's own is answered here and never sent.
 * A test that did go out could not be replayed from its HAR with the same
 * answer, and the host's bad hour was the test's (2026-11-30: the USGS's
 * tiles on every map spec). A spec's own page.route for a host still comes
 * first (a page's routes are asked before its context's); this answers
 * what no spec stubbed.
 *
 *  - The tile hosts the map draws from (TILE_HOSTS) get a blank 1 px tile.
 *    The suite asserts on the map's structure, layers and camera, never on
 *    its pixels (infra/docker-compose.ci.yml), and the specs that count a
 *    host's tiles already stub it the same way (overlay.spec, route-fit.spec),
 *    so a picture of the basemap would add a recording to keep and no
 *    assertion that reads it.
 *  - The airplane photo's hosts (features/traffic/planePhoto.ts) answer as
 *    planespotters does for an airplane with no photo, and its thumbnail host
 *    a blank picture: every airplane card asks, and only tracking.spec's
 *    photo test reads one, with its own stub.
 *  - Any other outside host is aborted and written down, and the test then
 *    fails with the host named (`outsideAsked`), so a new one is seen the
 *    first time it is asked, not the night its server is slow.
 */

/** The hosts the page's map asks for tiles: the USGS's imagery and its
 *  land-and-water base (lib/map/sources/imagery.ts, BaseGl), and the
 *  weather loop's radar and satellite (features/weather-loop). */
const TILE_HOSTS = new Set(["basemap.nationalmap.gov", "mesonet.agron.iastate.edu", "nowcoast.noaa.gov"]);

/** planespotters' photo lookup and its thumbnails (planePhoto.ts). */
const PHOTO_API = "api.planespotters.net";
const PHOTO_HOST = "t.plnspttrs.net";

const LOCAL = new Set(["localhost", "127.0.0.1", "[::1]"]);

/** One transparent pixel, a PNG: what MapLibre's raster source can decode. */
export const BLANK = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==",
  "base64",
);

/** Every outside request the context was asked for and refused: "METHOD host". */
export type Refused = Set<string>;

export async function closeTheOutside(context: BrowserContext): Promise<Refused> {
  const refused: Refused = new Set();
  await context.route(
    (url) => /^https?:$/.test(url.protocol) && !LOCAL.has(url.hostname),
    (route) =>
      unlessLetGo(() => {
        const { hostname } = new URL(route.request().url());
        const get = route.request().method() === "GET";
        if (get && (TILE_HOSTS.has(hostname) || hostname === PHOTO_HOST)) return route.fulfill({ body: BLANK, contentType: "image/png" });
        if (get && hostname === PHOTO_API) return route.fulfill({ json: { photos: [] } });
        refused.add(`${route.request().method()} ${hostname}`);
        return route.abort("blockedbyclient");
      }),
  );
  return refused;
}

/** What Playwright says of a request it no longer holds for a route to answer. */
const LET_GO = ["Route is already handled", "Test ended"];

/**
 * A context route's answer, given up when Playwright has already let its
 * request go on. A request the page's routes could match is the page's to
 * answer first; when the spec takes the page's routes off
 * (page.unrouteAll, as places.spec does between its two fields, and
 * test.ts's page fixture after each test on the stack) while a context
 * route is still answering one of them, Playwright continues the request
 * itself, and the context route's fulfill then fails a test that had
 * passed ("Route is already handled!",
 * places.spec in run 46763129554). And a route still answering when its
 * test ends, a route.fetch to the stack in flight as the body's last step
 * passed, finds the test over ("route.fetch: Test ended.", test.ts's chart
 * route after navaid-card.spec in run 46800402057), which Playwright
 * reports as an error outside any test and fails the shard. Nothing is left
 * to answer then either; any other failure is still the test's.
 */
export async function unlessLetGo(answer: () => Promise<void>): Promise<void> {
  try {
    await answer();
  } catch (error) {
    if (!(error instanceof Error && LET_GO.some((said) => error.message.includes(said)))) throw error;
  }
}

/** The test's failure when it asked for an outside host: the hosts, named. */
export function outsideAsked(refused: Refused): Error | undefined {
  if (refused.size === 0) return undefined;
  return new Error(
    `The page asked for hosts outside the stack, refused (no live internet in the browser suite, docs/CI.md): ${[...refused].join(", ")}. ` +
      "Stub the host in the spec (page.route), or add it to TILE_HOSTS in e2e/outside.ts if it is a map's tile server.",
  );
}
