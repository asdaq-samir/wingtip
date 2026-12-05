import { test, expect } from "./test";
import { answerMapLayer } from "./fixtures/mapLayers";
import { frontSheet, grabberTo, mapStill, openPanel, settle, settled, sideDrawer, waypointMarks, typeRoute } from "./helpers";
import { stopsAre } from "./stopsParam";
import { zoomTo } from "./mapZoom";
import { drawnMarks, markWith } from "./marks";
import { pickAirplane } from "./startState";
import { watchFor, steady } from "./pacing";

// The planner's and the gateway's answers from this spec's HARs (e2e/har/stops-waypoints).
test.use({ har: true });
// The overlay's archive by range from CI's cut of it (fixtures/overlay-tiles),
// as the stack on CI serves it: a HAR keeps only the first range it read.
test.beforeEach(({ page }) =>
  page.route(
    /\/api\/planner\/overlay-tiles(\/|$)/,
    async (route) => void (await answerMapLayer(route, new URL(route.request().url()), "")),
  ),
);
test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

/**
 * A VFR waypoint as a stop, typed in the route's box or tapped on the
 * chart (split from stops.spec at its size budget). VPBNG, by Bangs Lake,
 * 4 nm south-west of Campbell (C81), is in the suite's overlay tiles.
 */

test("a stop may be a VFR waypoint, offered after the airports as it is typed and flown through", { tag: "@layout" }, async ({ page }) => {
  // Nothing of the route through it is asked of the planner past its
  // course: its two hops' chart would be read on CI's runner.
  await page.route(
    (url) => /\/(checkpoints|navlog|briefing)$/.test(url.pathname) && url.searchParams.get("stops") === "VPBNG",
    (route) => route.abort(),
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  // The route box's pills are in its field (typeRoute), not the timeline.
  await typeRoute(page);

  await sideDrawer(page).getByTestId("route-dest").click();
  await page.getByTestId("pill-menu-add-before").click();
  await page.getByTestId("search-airports").fill("VPBNG");
  const waypoint = page.getByTestId("search-waypoint").filter({ hasText: "VPBNG" }).first();
  await expect(waypoint).toBeVisible({ timeout: 10000 });
  await waypoint.click();
  await expect(page).toHaveURL(stopsAre("VPBNG"));

  // On the map as a point the route turns at, not as an airport's chip:
  // the ringed dot exactly on it, always drawn, and its name beside it
  // outside the turn (the owner's option A, 2026-11-14). With the whole
  // route in sight the name lies under C81's mark, 4 nm off, and MapLibre's
  // collision leaves it out: the map zoomed in on C81, the sheet down out
  // of its way, to where the two are drawn apart (4 nm, some 130 points at 12).
  await grabberTo(page, "peek");
  await expect.poll(async () => (await drawnMarks(page, "route-turns")).map((t) => t.name), { timeout: 15000 }).toContain("VPBNG");
  await mapStill(page);
  await zoomTo(page, 12, { at: (await markWith(page, "route-marks", "C81")())!, centre: true });
  await expect.poll(async () => (await markWith(page, "route-marks", "VPBNG")())?.kind, { timeout: 10_000 }).toBe("fix");
  // The dot on the point itself, and its name's side a compass direction.
  const turn = (await drawnMarks(page, "route-turns")).find((t) => t.name === "VPBNG")!;
  const mark = (await markWith(page, "route-marks", "VPBNG")())!;
  expect(Math.hypot(turn.x - mark.x, turn.y - mark.y)).toBeLessThan(1);
  expect(turn.out).toBeGreaterThanOrEqual(0);
  expect(turn.out).toBeLessThan(360);
});

test(
  "a VFR waypoint on the chart is a magenta triangle with its ident, and its card adds it as a stop",
  { tag: "@layout" },
  async ({ page }) => {
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    // The planner's own, through the gateway: Chicago's VFR waypoints,
    // asked from the page so the spec's HAR answers it as it answers the page.
    const idents = await page.evaluate(async () => {
      const answer = await fetch("/api/planner/waypoints/in-view?south=41.5&west=-88.5&north=42.5&east=-87.5");
      return answer.ok ? ((await answer.json()) as { waypoints: { ident: string }[] }).waypoints.map((w) => w.ident) : [];
    });
    expect(idents).toContain("VPBNG");

    // VPBNG, by Campbell, from the map's overlay tiles. In close enough for
    // the waypoints' marks, from 10 as the GPS waypoints are: C81 put in the
    // map's middle at 11, VPBNG 4 nm south-west some 65 points off it. Once
    // the route has been fitted, which would take the map back out (PR
    // #591's run).
    await expect.poll(markWith(page, "route-marks", "C81"), { timeout: 30000 }).not.toBeNull();
    await mapStill(page);
    await zoomTo(page, 11, { at: (await markWith(page, "route-marks", "C81")())!, centre: true });
    // The waypoint drawn, its magenta triangle and ident (WaypointsLayer).
    await expect.poll(async () => (await waypointMarks(page)).map((w) => w.ident), { timeout: 10_000 }).toContain("VPBNG");
    // Once the marks are at rest, VPBNG's own tapped: further in, others are
    // drawn with it.
    const marks = await steady(() => waypointMarks(page));
    const vpbng = marks.find((w) => w.ident === "VPBNG")!;
    await page.mouse.click(vpbng.x, vpbng.y);
    const add = page.getByTestId("waypoint-add-stop");
    await expect(add).toBeVisible({ timeout: 10_000 });
    // Its ident the name, what it is the line under it (the owner,
    // 2026-11-18), in its card's head; opened by its address, as its link
    // opens it.
    const popup = page.locator(".maplibregl-popup, [data-sheet-card]");
    await expect(popup.getByRole("heading", { name: "VPBNG" })).toBeVisible();
    await expect(popup.getByTestId("card-sub").filter({ hasText: "VFR Waypoint" })).toBeVisible();
    expect(new URL(page.url()).searchParams.get("mark")).toMatch(/^vfr:VPBNG@/);
    // Where: off the nearest VOR, as a controller places it (WaypointCard's
    // fixRadialDistance); the overlay tiles' waypoints carry no description,
    // and the stubbed "3 nm SW of Campbell" went with the in-view layer.
    await expect(popup.getByTestId("waypoint-frd")).toHaveText(/^[A-Z]{3} \d{3}° \d+ nm$/);
    // And the map holds still under the open card, once it has panned it
    // into sight: it crept a point a second as the card was drawn again. The
    // pan comes as the card's drawer comes to rest, half a second in.
    await settled(frontSheet(page));
    await mapStill(page);
    const pane = () => page.evaluate(() => document.querySelector<HTMLElement>("[data-testid=gl-map]")!.dataset.center);
    const before = await pane();
    // It crept slowly: only a window of time shows it does not.
    await watchFor(page, 2000);
    expect(await pane()).toBe(before);
    await add.click();
    await expect(page).toHaveURL(/[?&]stops=VPBNG/);
  },
);
