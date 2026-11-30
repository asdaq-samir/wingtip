import { test, expect, type Page } from "./test";
import { drawn, openPanel, settle, sheetFoot, sideDrawer, slow, suggestedRoutes } from "./helpers";
import { stopsAre } from "./stopsParam";
import { pickAirplane } from "./startState";
import { expectDrawnOnce, installFrameRecorder } from "./drawnOnce";
import { watchFor } from "./pacing";
import { heldAnswer } from "./pacing";
// The planner's answers from recordings (e2e/recorded), not the stack's: every recorded route, field and search.
test.beforeEach(({ planner }) => planner.routes());
test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

/**
 * FPL's route line, at the owner's ask ("make it more like the runway
 * folding with the route symbol, and no need for accept or not buttons.
 * You can simply have none in the beginning", 2026-10-26): under the
 * departure, the route's glyph and the chip picked, "As typed" at first; a tap
 * on it the planner's ways as chips, a tap on one the route at once,
 * planned, and "As typed" the route as typed again. No Routes button.
 *
 * The ways are the planner's (wingtip.route_options, its chips app.routers.
 * route_options, tested there); here /api/route-options is answered, so
 * the page is tried without the day's weather.
 */

const WAYS = {
  options: [
    {
      kind: "fastest",
      kinds: ["fastest", "stops"],
      title: "Fastest",
      stops: ["DLH/180/40.0"],
      fuel: [],
      path: [
        [42.23, -88.0],
        [46.0, -92.2],
        [46.84, -92.19],
      ],
      distance_nm: 352.4,
      air_min: 181,
      ground_min: 0,
      fuel_gal: 25.6,
      landings: 0,
      crosses: [],
      marginal: [],
      bands: [{ kind: "vfr", min: 181 }],
      tail_kt: 12,
      floor_ft: 2200,
    },
    {
      kind: "weather",
      kinds: ["weather"],
      title: "Best weather",
      stops: ["KEAU"],
      fuel: ["KEAU"],
      path: [
        [42.23, -88.0],
        [44.87, -91.48],
        [46.84, -92.19],
      ],
      distance_nm: 371.2,
      air_min: 190,
      ground_min: 30,
      fuel_gal: 27.0,
      landings: 1,
      crosses: [],
      marginal: [1],
      bands: [
        { kind: "vfr", min: 90 },
        { kind: "mvfr", min: 40 },
        { kind: "vfr", min: 60 },
      ],
      tail_kt: 4,
      floor_ft: 2400,
    },
  ],
  own: null,
  direct: [0],
  ends: [],
  current: [],
  current_marginal: [],
  current_along: {
    bands: [
      { kind: "vfr", min: 60 },
      { kind: "storm", min: 30 },
      { kind: "vfr", min: 82 },
    ],
    tail_kt: 6,
    floor_ft: 2100,
  },
  chips: [
    { key: "none", label: "As typed", stops: [], fuel: [], crosses: [0] },
    { key: "weather", label: "Avoid Weather", stops: ["KEAU"], fuel: ["KEAU"], crosses: [] },
    { key: "fastest", label: "Fastest", stops: ["DLH/180/40.0"], fuel: [], crosses: [] },
  ],
  hazards: [
    { kind: "storm", name: "Thunderstorms forecast at KCWA" },
    { kind: "marginal", name: "KRHI forecast marginal (ceiling 2,500 ft)" },
  ],
  unchecked: [],
};

async function ways(page: Page) {
  await page.route(
    (url) => url.pathname.endsWith("/route-options"),
    (route) => route.fulfill({ json: WAYS }),
  );
}

test.afterEach(async ({ page }) => {
  await page.unrouteAll({ behavior: "ignoreErrors" });
});

test(
  "FPL's Routes are one row of chips, As typed at first, and a chip tapped is the route at once",
  { tag: "@layout" },
  async ({ page, planner }) => {
    await ways(page);
    // The plan under them from its recording: the Routes wait for it, and
    // planned cold on CI it took over their minute (the planner fixture's direct).
    await planner.direct();
    const planned: string[] = [];
    page.on("request", (request) => {
      if (new URL(request.url()).pathname.endsWith("/navlog")) planned.push(new URL(request.url()).searchParams.get("stops") ?? "");
    });
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await openPanel(page);
    // No Routes button: the chips do its job.
    await expect(sideDrawer(page).getByTestId("route-routes")).toHaveCount(0);
    const line = await suggestedRoutes(page);
    const chips = line.getByTestId("route-line-chip");
    // One row of chips, each its name and time (the owner's pick of the
    // routes canvas, 2026-11-16): None, the route as typed, planned at once
    // and filled; its miles, fuel and what it meets said in its name (WCAG
    // 2.5.3, Label in Name: RouteLine's label).
    await expect(chips).toHaveText([/^As typed/, /^Avoid Weather/, /^Fastest/], { timeout: slow(30_000) });
    await expect(chips.first()).toHaveAttribute("data-pressed", "");
    await expect(chips.first()).toHaveAccessibleName(/^As typed, the route as typed, .*\d+ nm.*crosses storms/);
    await expect(chips.nth(1)).toHaveAccessibleName(/^Avoid Weather, .*\d+ nm, \d+\.\d gal/);
    // In the foot strip, in the figures' place below the route's one folded
    // line (the owner, 2026-11-23, 730d03aa8), with no airport cards among
    // them: the cards are the route's editor, which hides the chips while open.
    await expect(sheetFoot(page).locator("[data-foot-strip]").getByTestId("route-line")).toBeVisible();
    // Below the route's lines: the summary's box runs on behind the fixed bar
    // (its Add a Stop scrolls clear of it, sheet/FootBar), its lines do not.
    const lineBox = (await line.boundingBox())!,
      last = (await sideDrawer(page).getByTestId("route-summary").getByTestId("timeline-line").last().boundingBox())!;
    expect(lineBox.y, "below the route's line").toBeGreaterThanOrEqual(last.y + last.height - 1);
    await expect(sideDrawer(page).getByTestId("route-field")).toHaveCount(0);
    await expect.poll(() => planned.length, { timeout: slow(15_000) }).toBeGreaterThan(0);
    // Every way drawn on the chart beside the course, as the chips' probe says (WaysGl).
    await expect.poll(async () => (await drawn(page, "route-way-chips")).length).toBe(2);
    // Named on the chart in the map's sentence case, the sheet's chip in
    // Title Case (docs/design/rules.md, the map's words).
    expect((await drawn(page, "route-way-chips")).map((c) => c.name)).toContain("Avoid weather");

    // A chip tapped: the route at once, its fuel stop named, and planned.
    await chips.filter({ hasText: "Avoid Weather" }).click();
    await expect(page).toHaveURL(stopsAre("KEAU"));
    await expect(page).toHaveURL(/[?&]fuel=KEAU(&|$)/);
    await expect.poll(() => planned.some((stops) => stops.includes("KEAU")), { timeout: slow(15_000) }).toBe(true);
    await expect(chips.filter({ hasText: "Avoid Weather" })).toHaveAttribute("data-pressed", "");

    // As typed: the route as typed again.
    await chips.filter({ hasText: "As typed" }).click();
    await expect(page).not.toHaveURL(/[?&]stops=/);
    await expect(chips.filter({ hasText: "As typed" })).toHaveAttribute("data-pressed", "");
  },
);

test("the routes' chips and their ways stay, whichever is picked", async ({ page, planner }) => {
  await ways(page);
  await planner.direct();
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  const line = await suggestedRoutes(page);
  await line
    .getByTestId("route-line-chip")
    .filter({ hasText: "Fastest" })
    .click({ timeout: slow(30_000) });
  // Left alone, they stay, their ways on the chart (the owner, 2026-10-28:
  // "Keep the routes and runway opened until folded"; they fold no more).
  await watchFor(page, 3000);
  await expect(line.getByTestId("route-line-chip")).toHaveCount(3);
  await expect(line.getByTestId("route-line-chip").filter({ hasText: "Fastest" })).toHaveAttribute("data-pressed", "");
  await expect.poll(async () => (await drawn(page, "route-way-chips")).length).toBeGreaterThan(0);
});

test.describe("on a phone", () => {
  test.use({ viewport: { width: 393, height: 852 }, hasTouch: true, isMobile: true });
  test("Routes swaps the foot's figures for the routes' chips in the same place, and back", async ({ page, planner }) => {
    // The owner, 2026-11-23: "When routes is tapped, show the routes instead
    // of the figures strip." One slot over the tab bar (FlightFoot's
    // GroundFoot): the tabs do not move, a chip picked keeps them out.
    await ways(page);
    await planner.direct();
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await openPanel(page);
    const foot = page.getByTestId("foot-bar");
    const tabs = page.getByTestId("fpl-actions");
    await expect(foot.getByTestId("flight-line")).toBeVisible({ timeout: slow(30_000) });
    const before = (await tabs.boundingBox())!;
    const line = await suggestedRoutes(page);
    await expect(foot.getByTestId("route-line")).toBeVisible();
    await expect(foot.getByTestId("flight-line")).toHaveCount(0);
    expect((await tabs.boundingBox())!.y, "the tabs stay put").toBeCloseTo(before.y, 0);
    const strip = (await foot.locator("[data-foot-strip]").boundingBox())!;
    expect(strip.y + strip.height, "the chips over the tabs").toBeLessThanOrEqual(before.y + 1);
    await line
      .getByTestId("route-line-chip")
      .filter({ hasText: "Fastest" })
      .click({ timeout: slow(30_000) });
    await expect(line.getByTestId("route-line-chip").filter({ hasText: "Fastest" })).toHaveAttribute("data-pressed", "");
    await expect(page.getByTestId("routes-toggle")).toHaveAttribute("aria-pressed", "true");
    await page.getByTestId("routes-toggle").click();
    await expect(foot.getByTestId("route-line")).toHaveCount(0);
    await expect(foot.getByTestId("flight-line")).toBeVisible();
  });
});

test("another airplane picked keeps the Routes row in its place, dimmed, till its own ways come", { tag: "@layout" }, async ({ page }) => {
  // The first airplane's ways at once, the next one's a second late, as the
  // planner's grid is for an airplane it has not planned.
  let asked = 0;
  const next = heldAnswer();
  await page.route(
    (url) => url.pathname.endsWith("/route-options"),
    async (route) => {
      if (asked++ > 0) await next.until;
      await route.fulfill({ json: WAYS });
    },
  );
  await page.route(
    (url) => url.pathname.endsWith("/traffic/registered"),
    (route) => route.fulfill({ json: { n_number: "N181PA", mode_s_hex: "A1B2C3", manufacturer: "Piper", model: "PA-28-181", year: 1999 } }),
  );
  await installFrameRecorder(page);
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  const line = await suggestedRoutes(page);
  await expect(line.getByTestId("route-line-chip").first()).toHaveText(/^As typed/, { timeout: slow(30_000) });
  // Whether the row is on the page, every frame from the pick on: it went
  // for half a second at every change of airplane, the list under it
  // jumping up and back (the flicker audit's FL-12).
  await page.evaluate(() => {
    const w = window as unknown as { routeLineGone: number };
    w.routeLineGone = 0;
    const until = performance.now() + 3000;
    const look = () => {
      if (!document.querySelector('[data-testid="route-line"]')) w.routeLineGone++;
      if (performance.now() < until) requestAnimationFrame(look);
    };
    requestAnimationFrame(look);
  });
  const picker = page.getByTestId("aircraft-input");
  await expectDrawnOnce(
    page,
    async () => {
      await picker.fill("N181PA");
      await picker.press("Enter");
      // Kept, dimmed and not to be picked, while the new airplane's come.
      await expect(line).toHaveAttribute("data-stale", "");
      next.release();
      await expect(line).not.toHaveAttribute("data-stale", { timeout: slow(10_000) });
    },
    // Nothing moves but the figures' own widths as the plan comes in.
    { maxMoves: 0, shiftBudget: 0.005, settleMs: 1000 },
  );
  expect(await page.evaluate(() => (window as unknown as { routeLineGone: number }).routeLineGone)).toBe(0);
});

test("a way that is the best of several kinds is named short on its chip, in full in its name", async ({ page }) => {
  // "Avoid Weather & Fastest & Over Land" ran off the row (the UI audit's C7, 2026-11-17).
  const chips = WAYS.chips.map((c) => (c.key === "weather" ? { ...c, label: "Avoid Weather & Fastest & Over Land" } : c));
  await page.route(
    (url) => url.pathname.endsWith("/route-options"),
    (route) => route.fulfill({ json: { ...WAYS, chips } }),
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  const chip = (await suggestedRoutes(page)).getByTestId("route-line-chip").nth(1);
  await expect(chip).toHaveText(/^Avoid Weather \+2/, { timeout: slow(30_000) });
  await expect(chip).toHaveAccessibleName(/^Avoid Weather & Fastest & Over Land, /);
});

test("Avoid Class B is asked at the planned altitude, shown as a chip like the others, and tapped is the route round it", async ({
  page,
}) => {
  // The owner, 2026-11-17: "You can still avoid class B in the suggested
  // routes". The plan flies through Class B with its clearance (14 CFR
  // 91.131(a)(1)); the way round it is the planner's (wingtip.class_b_route).
  // Round by a fix the planner knows, the Badger VOR: a point it does not
  // know opens the route's field (decision 0047), where the suggested
  // routes are not offered, and the chip picked was never shown pressed.
  const round = {
    ...WAYS.options[0],
    kind: "class_b",
    kinds: ["class_b"],
    title: "Avoid Class B",
    stops: ["BAE"],
    distance_nm: 360.1,
    fuel_gal: 26.2,
  };
  const asked: (string | null)[] = [];
  await page.route(
    (url) => url.pathname.endsWith("/route-options"),
    (route) => {
      asked.push(new URL(route.request().url()).searchParams.get("altitude_ft"));
      return route.fulfill({
        json: {
          ...WAYS,
          class_b: round,
          chips: [...WAYS.chips, { key: "class_b", label: "Avoid Class B", stops: ["BAE"], fuel: [], crosses: [] }],
        },
      });
    },
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  const chips = (await suggestedRoutes(page)).getByTestId("route-line-chip");
  await expect(chips).toHaveText([/^As typed/, /^Avoid Weather/, /^Fastest/, /^Avoid Class B/], { timeout: slow(30_000) });
  // Its own miles and fuel, as every way's.
  await expect(chips.last()).toHaveAccessibleName(/^Avoid Class B, .*360 nm, 26\.2 gal/);
  // Asked again at the plan's altitude once it is planned.
  await expect.poll(() => asked.some((ft) => ft !== null && Number(ft) > 0), { timeout: slow(30_000) }).toBe(true);
  await chips.filter({ hasText: "Avoid Class B" }).click();
  await expect(page).toHaveURL(stopsAre("BAE"));
  await expect(chips.filter({ hasText: "Avoid Class B" })).toHaveAttribute("data-pressed", "");
});

test("a route short of fuel is offered With Fuel Stops, tapped the route with them put in", async ({ page }) => {
  // The owner, 2026-11-17: "Suggested routes should also have 'add fuel
  // stops'": the route as typed with the fuel stops it needs, each landing
  // with 14 CFR 91.151's reserve (the engine's route_options `own`).
  const own = { ...WAYS.options[1], kind: "own", kinds: ["own"], title: "Your Route", stops: ["KEAU"], fuel: ["KEAU"] };
  await page.route(
    (url) => url.pathname.endsWith("/route-options"),
    (route) =>
      route.fulfill({
        json: {
          ...WAYS,
          own,
          chips: [
            WAYS.chips[0],
            { key: "fuel", label: "With Fuel Stops", stops: ["KEAU"], fuel: ["KEAU"], crosses: [] },
            ...WAYS.chips.slice(2),
          ],
        },
      }),
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  const chips = (await suggestedRoutes(page)).getByTestId("route-line-chip");
  await expect(chips).toHaveText([/^As typed/, /^With Fuel Stops/, /^Fastest/], { timeout: slow(30_000) });
  await expect(chips.nth(1)).toHaveAccessibleName(/^With Fuel Stops, .*\d+ nm, \d+\.\d gal/);
  await chips.filter({ hasText: "With Fuel Stops" }).click();
  await expect(page).toHaveURL(stopsAre("KEAU"));
  await expect(page).toHaveURL(/[?&]fuel=KEAU(&|$)/);
});
