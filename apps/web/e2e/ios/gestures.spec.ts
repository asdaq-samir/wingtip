import { devices } from "@playwright/test";
import { test, expect, type Page } from "../test";
import { airportMarks, drawn, mapStill, openMapSettings, settle, slow } from "../helpers";
import { hold } from "../pacing";

// About motion: the page's transitions and animations as a pilot sees them (test.ts).
test.use({ motion: true });

/**
 * The map under a finger, as on an iPhone: what is drawn on the chart
 * keeps up while the finger is still down, a pan's and a pinch's, where it
 * waited for the fingers to lift (the owner, 2026-10-16: "Why doesn't the
 * map update while zooming in/out or even panning? Only updates when the
 * finger is off the screen"). Safari's user agent, from which the map takes
 * a phone's ways -- once, on one, it asked for a layer's tiles only once a pan
 * had ended -- and the fingers Chromium's own touches (CDP), which WebKit here has
 * none of.
 */
test.use({ userAgent: devices["iPhone 15 Pro"].userAgent });
test.skip(({ browserName }) => browserName !== "chromium", "two fingers through Chromium's own touches (CDP)");

const PIXEL = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==", "base64");

/** The map opening on Campbell (C81), where the pilot last was, at the
 *  region's zoom. */
async function openOnC81(page: Page) {
  await page.addInitScript(() =>
    localStorage.setItem(
      "wingtip.ownship",
      JSON.stringify({ state: { enabled: false, follow: true, lastFix: { lat: 42.325, lon: -88.074 } }, version: 0 }),
    ),
  );
}

/** The middle of the chart the panel leaves in sight: above a sheet
 *  across the screen's foot, beside a card at its side. */
function chartMiddle(page: Page) {
  return page.evaluate(() => {
    const map = document.querySelector(".maplibregl-map")!.getBoundingClientRect();
    const panel = document.querySelector('[data-slot="map-panel"]')?.getBoundingClientRect();
    if (panel && panel.width > map.width * 0.8) return { x: map.left + map.width / 2, y: map.top + (panel.top - map.top) / 2 };
    if (panel) return { x: panel.right + (map.right - panel.right) / 2, y: map.top + map.height / 2 };
    return { x: map.left + map.width / 2, y: map.top + map.height / 2 };
  });
}

/** Fingers on the screen, one or two, through Chromium's own touches. */
async function fingers(page: Page) {
  const cdp = await page.context().newCDPSession(page);
  return (type: "touchStart" | "touchMove" | "touchEnd", points: [number, number][]) =>
    cdp.send("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y], i) => ({ x, y, id: i + 1 })) });
}

test("the imagery over the chart comes in under a finger's pan, before it lifts", async ({ page }) => {
  await openOnC81(page);
  // The USGS's imagery stubbed, a tile a pixel, each counted as asked for.
  let asked = 0;
  await page.route(
    (url) => url.hostname === "basemap.nationalmap.gov",
    (route) => {
      asked++;
      return route.fulfill({ body: PIXEL, contentType: "image/png" });
    },
  );
  await page.goto("/app/plan");
  await settle(page);
  await openMapSettings(page);
  await page.getByTestId("overlay-select").getByRole("button", { name: "USGS" }).click();
  await page.keyboard.press("Escape");
  // The imagery on the map, not only the menu's picture of it (one of the
  // same host's tiles, which alone once passed the count below).
  await expect(page.locator(".maplibregl-map")).toHaveAttribute("data-imagery", /^usgs /);
  await expect.poll(() => asked, { timeout: slow(15_000) }).toBeGreaterThan(1);
  await mapStill(page);
  const before = asked;
  // Across the chart in sight, its middle between the finger's ends (the
  // map's buttons along its right edge left alone), leftwards farther than
  // one of the imagery's columns (256 points at the region's zoom, 7: a 256-pixel
  // tile of the level above, BaseGl's useTiles), so the strip that comes
  // into sight holds a column not yet asked for wherever the camera
  // rests. A pan of 240 points from the middle did not when the columns
  // asked already reached 246 points past the edge, where the camera had
  // come to rest 1.1 degrees west of where it opened, the menu just
  // closed (the iPad mini, run 46763129554; on ci-stack.sh, 2 runs of 3
  // under a 6x CPU throttle).
  const middle = await chartMiddle(page);
  const [x, y] = [middle.x + 140, middle.y];
  const touch = await fingers(page);
  await touch("touchStart", [[x, y]]);
  for (let i = 1; i <= 20; i++) {
    await touch("touchMove", [[x - i * 14, y]]);
    await hold(page, 30);
  }
  // Still held: the imagery asked for where the chart has come into sight.
  // On a phone the map once asked for it only after the pan had ended.
  await expect.poll(() => asked, { timeout: slow(5_000) }).toBeGreaterThan(before);
  await touch("touchEnd", []);
});

test("a pinch brings in the airports of each level it passes, before the fingers lift", async ({ page }) => {
  await openOnC81(page);
  // The chart's own fields, from the overlay tiles (the suite's archive
  // round Chicago, apps/web/e2e/fixtures/overlay-tiles): each kind from
  // its own level (wingtip.vector_tiles' AIRPORT_MIN_ZOOM), so a pinch in
  // passes levels that bring in fields not drawn further out.
  await page.goto("/app/plan");
  await settle(page);
  await mapStill(page);
  // Out to the region's zoom, 7: the page opens on the position at 8
  // since the owner's "make the current position zoom level the same as
  // class D airports" (2026-11-04, ownShip's OPEN_ZOOM), where these
  // fields are drawn already.
  // The map itself as the app hands it to a test it is driven by
  // (useGlProbe's probeLayers, window.__wingtipMaps), the one whose
  // element is the page's map. The map's element is made with the map and
  // parked outside React's tree (makeMap), so a walk of React's fibers
  // from it found no map ("reading 'setZoom'" of null, main's nightly
  // 44926432837 on the iPhone 16 Pro Max and the iPad).
  await page.evaluate(() => {
    type Zoomable = { getContainer: () => HTMLElement; setZoom: (z: number, o: object) => void };
    const maps = (window as unknown as { __wingtipMaps?: Zoomable[] }).__wingtipMaps ?? [];
    const box = document.querySelector(".maplibregl-map");
    const map = maps.find((m) => m.getContainer() === box) ?? maps[0];
    map?.setZoom(7, { animate: false });
  });
  await mapStill(page);
  // The fields drawn at the region's level (AirportsGl's probe).
  const idents = async () => new Set((await airportMarks(page)).map((m) => m.ident));
  await expect.poll(async () => (await idents()).size, { timeout: slow(15_000) }).toBeGreaterThan(0);
  const before = await idents();
  // Two fingers spreading from 60 to 180 points apart: three times as
  // close, a level and a half in, each 6 points out at a step. The first
  // move, sent straight after the fingers come down with no beat between,
  // is already 12 out, past the ruler's 10 (lib/map/ruler/ruler's
  // STILL_PX), so it is a pinch from its first move whatever the runner's
  // pace. Fingers within 10 points for the ruler's 400 ms are the ruler's
  // hold, as on an iPad, and the ruler rightly took the pinch (MapRuler)
  // where a beat ran long: at 3 a step the fourth move came at 476 ms
  // (run 41014180625), and at 6 a step from the first the first beat
  // (hold 30) took 515 ms, the second move after the hold (main's full
  // run 47024045721, ipad-pro-13).
  const at = await chartMiddle(page);
  const touch = await fingers(page);
  await touch("touchStart", [
    [at.x - 30, at.y],
    [at.x + 30, at.y],
  ]);
  for (let i = 2; i <= 10; i++) {
    await touch("touchMove", [
      [at.x - 30 - i * 6, at.y],
      [at.x + 30 + i * 6, at.y],
    ]);
    await hold(page, 30);
  }
  // A pinch, not a ruler.
  await expect(page.getByTestId("map-ruler")).toHaveCount(0);
  // Still held: fields drawn for the level the pinch is at that were not
  // drawn at the region's. They waited for the fingers to lift.
  await expect.poll(async () => [...(await idents())].some((i) => !before.has(i)), { timeout: slow(5_000) }).toBe(true);
  await touch("touchEnd", []);
});

test("a pinch is left where the fingers leave it, as ForeFlight's is, between the chart's levels", async ({ page }) => {
  // The owner's recording of ForeFlight (2026-10-16): its map rests where
  // the fingers left it. Where the map rests is read off the chart's
  // tiles: a level at its own size on a whole one, scaled between two.
  await openOnC81(page);
  await page.goto("/app/plan");
  await settle(page);
  await mapStill(page);
  // Where the map rests: its zoom (GlMapShell's data-zoom, the app's levels).
  const zoom = () => page.getByTestId("gl-map").getAttribute("data-zoom").then(Number);
  const at = await chartMiddle(page);
  const touch = await fingers(page);
  await touch("touchStart", [
    [at.x - 30, at.y],
    [at.x + 30, at.y],
  ]);
  // From 60 to 84 points apart: under half a level in. Each finger out 11
  // points at the first move, past the ruler's 10 (lib/map/ruler/ruler's
  // STILL_PX), sent straight after the fingers come down, as the pinch
  // above: a pinch from its first move whatever the runner's pace. At 1.1
  // points a move, nine of the ten moves were within it, and the ruler's
  // 400 ms hold came up and took the pinch, the map left at 8.000 (main's
  // run 46446758118); at 6 then 11 the second move still came after a beat
  // of the test's own, which a busy runner made 515 ms (run 47024045721).
  for (const out of [11, 12]) {
    await touch("touchMove", [
      [at.x - 30 - out, at.y],
      [at.x + 30 + out, at.y],
    ]);
    await hold(page, 30);
  }
  // A pinch, not a ruler.
  await expect(page.getByTestId("map-ruler")).toHaveCount(0);
  await touch("touchEnd", []);
  await mapStill(page);
  // Left between levels: the zoom not a whole one.
  await expect
    .poll(async () => {
      const z = await zoom();
      return Math.abs(z - Math.round(z));
    })
    .toBeGreaterThan(0.01);
});

test("a pinch draws the course line again at its own width as it zooms, not scaled up and settling back", async ({ page }) => {
  // The owner's notice (2026-10-16): "The course line seems to get thicker
  // with the zoom and then settles back". The old SVG renderer scaled
  // what it had drawn, strokes and all, until the fingers lifted.
  await openOnC81(page);
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await expect.poll(async () => (await drawn(page, "route-line")).length, { timeout: slow(30_000) }).toBeGreaterThan(0);
  await mapStill(page);
  // How much the map's canvas is scaled by CSS: never, as the WebGL map
  // draws every frame of a pinch itself.
  const scale = () =>
    page.evaluate(() => {
      const t = getComputedStyle(document.querySelector(".maplibregl-canvas")!).transform;
      return t === "none" ? 1 : new DOMMatrixReadOnly(t).a;
    });
  const at = await chartMiddle(page);
  const touch = await fingers(page);
  // From 60 to 180 points apart: three times as close, a level and a half in.
  await touch("touchStart", [
    [at.x - 30, at.y],
    [at.x + 30, at.y],
  ]);
  const seen: number[] = [];
  // 3 points a step, the first move already 12 out, past the ruler's 10
  // (STILL_PX) with no beat before it, as the pinch above: at 3 from the
  // first, the fourth move came after three beats of the test's own, and
  // on a busy runner one beat took 515 ms (run 47024045721), past the
  // ruler's 400 ms hold.
  for (let i = 4; i <= 20; i++) {
    await touch("touchMove", [
      [at.x - 30 - i * 3, at.y],
      [at.x + 30 + i * 3, at.y],
    ]);
    await hold(page, 30);
    seen.push(await scale());
  }
  // Still held: the line drawn again as the fingers zoom it, scaled a
  // little at most between two draws (PINCH_REDRAW_MS) -- where it was
  // scaled up to three times until they lifted.
  expect(Math.max(...seen), `the renderer's scale under the pinch: ${seen.map((s) => s.toFixed(2)).join(" ")}`).toBeLessThan(1.2);
  await expect.poll(async () => (await drawn(page, "route-line")).length).toBeGreaterThan(0);
  await touch("touchEnd", []);
});

test("a pinch out fills the chart's edges with tiles before the fingers lift, under half a level", async ({ page }) => {
  // The owner's notice (2026-10-16): "map is updating fine while panning
  // but not when zooming in or out". The chart's raster sources ask for
  // tiles as the map moves, a pinch's frames among them, so a pinch out
  // short of half a level fills the edges it bares as it goes. Kept so.
  await openOnC81(page);
  await page.route(
    (url) => url.pathname.startsWith("/api/planner/chart-tile/"),
    (route) => route.fulfill({ body: PIXEL, contentType: "image/png" }),
  );
  await page.goto("/app/plan");
  await settle(page);
  await mapStill(page);
  // How far the chart's tiles reach past the map's edges, points (bare where negative).
  // The WebGL map asks for the tiles a pinch bares as it goes: counted
  // from the chart's first draw.
  let asked = 0;
  page.on("request", (r) => {
    if (r.url().includes("/api/planner/chart-tile/")) asked += 1;
  });
  await expect.poll(() => page.getByTestId("gl-map").getAttribute("data-chart-zoom"), { timeout: slow(15_000) }).not.toBeNull();
  // In close, where a tile is a few miles across: the map now opens on the
  // last position at the region's zoom (MapLibre's 7), whose tiles, a
  // state across, already reach past every edge a half-level pinch bares,
  // so it asked for none and the test failed with nothing wrong. Just
  // short of MapLibre's 11, so the pinch stays on the same tiles' level.
  await page.evaluate(() =>
    (window as unknown as { __wingtipMaps: { jumpTo(o: { zoom: number }): void }[] }).__wingtipMaps.at(-1)!.jumpTo({ zoom: 10.9 }),
  );
  await mapStill(page);
  // Its tiles in before the count starts.
  await expect
    .poll(
      async () => {
        const was = asked;
        await hold(page, 500);
        return asked === was;
      },
      { timeout: slow(10_000) },
    )
    .toBe(true);
  const before = asked;
  // Two fingers in the middle of the chart in sight, from 180 to 130
  // points apart in four steps a tenth of a second apart, a finger's
  // pace: 0.47 of a level out. Moved a point at a time every 30 ms the
  // map took only the first step (0.02 of a level) and asked for no tile.
  // The first move is 12 points in, past the ruler's 10 (STILL_PX), with
  // no beat before it, as the pinch above: at 5 a step the second came a
  // beat later, and a beat on a busy runner took 515 ms (run
  // 47024045721), past the ruler's 400 ms hold.
  const at = await chartMiddle(page);
  const touch = await fingers(page);
  await touch("touchStart", [
    [at.x - 90, at.y],
    [at.x + 90, at.y],
  ]);
  for (const inward of [12, 15, 20, 25]) {
    await touch("touchMove", [
      [at.x - 90 + inward, at.y],
      [at.x + 90 - inward, at.y],
    ]);
    await hold(page, 100);
  }
  // Still held: every chart tile the view now needs is in, the edges it
  // bared filled. Counted by the tiles, not the requests: where the bared
  // edges' tiles were in already (MapLibre keeps the tiles just out of
  // sight), it asks for none and nothing is wrong, where a count of
  // requests read that as a failure (the night of 2026-11-27, the iPad
  // mini: 48 asked against 48). A tile still missing as the fingers stop
  // is one it has to ask for.
  const missing = await bareTiles(page);
  await expect.poll(() => bareTiles(page), { timeout: slow(5_000) }).toBe(0);
  if (missing > 0) expect(asked, `${missing} tiles were missing as the fingers stopped`).toBeGreaterThan(before);
  await touch("touchEnd", []);
});

/** How many of the tiles the view needs, on each chart in use, are not in
 *  yet: MapLibre's own covering tiles for each chart source (its tile size
 *  and levels), each looked up among the source's tiles; -1 with no chart
 *  drawn at all. */
function bareTiles(page: Page) {
  return page.evaluate(() => {
    type Id = { key: string };
    type Source = {
      tiles?: string[];
      tileSize: number;
      minzoom: number;
      maxzoom: number;
      roundZoom?: boolean;
      hasTile?: (id: Id) => boolean;
    };
    type Manager = { used: boolean; getSource(): Source; getTileByID(key: string): { state: string } | undefined };
    type GlMap = {
      style: { tileManagers: Record<string, Manager> };
      coveringTiles(o: { tileSize: number; minzoom: number; maxzoom: number; roundZoom?: boolean }): Id[];
    };
    const map = (window as unknown as { __wingtipMaps: GlMap[] }).__wingtipMaps.at(-1)!;
    let charts = 0;
    let bare = 0;
    for (const manager of Object.values(map.style.tileManagers)) {
      const source = manager.getSource();
      if (!manager.used || !source.tiles?.some((url) => url.includes("/api/planner/chart-tile/"))) continue;
      charts += 1;
      const { tileSize, minzoom, maxzoom, roundZoom } = source;
      for (const id of map.coveringTiles({ tileSize, minzoom, maxzoom, roundZoom })) {
        // Past the chart's own bounds there is no tile to have.
        if (source.hasTile && !source.hasTile(id)) continue;
        if (manager.getTileByID(id.key)?.state !== "loaded") bare += 1;
      }
    }
    return charts > 0 ? bare : -1;
  });
}
