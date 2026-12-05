import { test, expect, type Page } from "./test";
import { mapStill, settle } from "./helpers";
import { drawnMarks } from "./marks";
import { noCheckpoints, pickAirplane } from "./startState";
import { zoomTo } from "./mapZoom";
// The planner's and the gateway's answers from this spec's HARs (e2e/har/map-clutter).
test.use({ har: true });
test.beforeEach(({ page }) => pickAirplane(page)); // its tops of climb and descent

/**
 * The map over the whole country with a coast-to-coast route (the owner's
 * iPhone screenshot, 2026-11-23: KUGN west to KLAS, its TOD's pill, a
 * plate's tags and every Class B field's ring and ident piled on the
 * route's own names). Out there the route is its line, its ends and its
 * stops, named clear of each other and of own ship; its tops of climb and
 * descent from map.zoom.route-tags (6), the Class B fields named from
 * class-b-named (5).
 */

const ROUTE = "/app/plan?dep=KUGN&dest=KLAS&stops=KAHQ,KLXV";

const fieldIdents = async (page: Page) =>
  (await drawnMarks(page, "route-marks")).filter((m) => m.kind === "field").map((m) => String(m.text));

test("over the whole country the route's ends are named and its tops of climb and descent are not", async ({ page }) => {
  // The checkpoints off, as a pilot has them (lib/preferences; the suite's
  // session turns them on): each splits the legs at its own mark, which a
  // top of climb or descent gives way to (LegPointsGl), as in the owner's
  // screenshot they were not there.
  await noCheckpoints(page);
  await page.goto(ROUTE);
  await settle(page);
  // The route drawn and fitted first: zoomed before its fit, the fit took
  // the map back out past where the tops are drawn (PR #591's run). Its
  // points are the address's, the planner's answers recorded, so the route
  // is fitted once.
  await expect.poll(async () => (await drawnMarks(page, "route-marks")).length, { timeout: 30_000 }).toBeGreaterThan(0);
  await mapStill(page);
  // Closer in, a leg long enough to read: its TOC and TOD are drawn, the
  // C172's round KAHQ, once the plan has them.
  await zoomTo(page, 7, { lon: -98.5, lat: 41 });
  await expect.poll(async () => (await drawnMarks(page, "leg-points")).length, { timeout: 30_000 }).toBeGreaterThan(0);
  // Out over the country: each end named, each on its pill clear of the
  // others (MapLibre leaves out a pill it cannot place; an end's is placed
  // first), and none of the tops.
  await zoomTo(page, 4, { lon: -98, lat: 38 });
  await expect.poll(() => fieldIdents(page), { timeout: 10_000 }).toEqual(expect.arrayContaining(["KUGN", "KLAS"]));
  expect(await drawnMarks(page, "leg-points")).toEqual([]);
});

test("a route field's pill goes outside the course's turn, off the leg", async ({ page }) => {
  await page.goto(ROUTE);
  await settle(page);
  // The route drawn and fitted first, as above: settle passes a page whose
  // map is not yet mounted (its chunk still on its way), and a zoom before
  // the fit is taken back out by it.
  await expect.poll(async () => (await drawnMarks(page, "route-marks")).length, { timeout: 30_000 }).toBeGreaterThan(0);
  await mapStill(page);
  await zoomTo(page, 6, { lon: -96.6, lat: 41.2 });
  // Wahoo, where the course from Waukegan bends south-west: the pill
  // above the field, not east of it along the leg it came in on.
  // A field's mark carries `out`, the angle outside the turn (degrees
  // clockwise from up), and its ident goes on the nearest of four sides
  // (routeMarks' fieldSide, its one line here).
  const side = (deg: number) => (["bottom", "left", "top", "right"] as const)[Math.round((((deg % 360) + 360) % 360) / 90) % 4];
  await expect
    .poll(async () => {
      const out = (await drawnMarks(page, "route-marks")).find((m) => m.text === "KAHQ")?.out;
      return out == null ? null : side(Number(out));
    })
    .toBe("bottom");
});
