import { test, expect } from "./test";
import { closeCard, grabberTo, mapLayersOn, mapStill, settle, slow } from "./helpers";
import { stopsAre } from "./stopsParam";
import { expectDrawnOnce, installFrameRecorder } from "./drawnOnce";

// The planner's answers from recordings (e2e/recorded), not the stack's; the @e2e journey walks the stack.
test.beforeEach(({ planner }, info) => (info.tags.includes("@e2e") ? undefined : planner.routes()));

// A route's handler still running as the test ends -- the Recents and
// Saved planned ahead at idle ask the planner then -- found the page
// closed and failed the test (navlog-fit.spec, CI, 2026-10-28): the
// handlers taken off, their errors let go, as each test ends.
test.afterEach(async ({ page }) => {
  await page.unrouteAll({ behavior: "ignoreErrors" });
});

/**
 * The airspace over a point (AirspaceCard): a right-click on the chart,
 * which a phone raises for a finger held on it, opens the card, held in
 * the address; the planner answers from the FAA's airspace file.
 */

test(
  "C81's column: G at the surface, E from 700 ft above it, Chicago's Class B over both, in the Mode C veil",
  { tag: ["@smoke", "@e2e", "@layout"] },
  async ({ page }) => {
    await page.goto("/app/plan?at=42.3172,-88.0905");
    const card = page.getByTestId("airspace-card");
    await expect(card.getByTestId("airspace-band").first()).toBeVisible({ timeout: slow(30000) });
    // At the pill's size the lowest two; every one all the way up.
    await grabberTo(page, "full");
    await expect(card.getByTestId("airspace-class")).toHaveText(["G", "E", "B", "E", "A"]);
    await expect(card.getByTestId("airspace-band").nth(2)).toContainText("Class B · Chicago");
    await expect(card.getByTestId("airspace-band").first()).toContainText("1 sm, clear of clouds");
    await expect(card.getByTestId("airspace-veil")).toContainText("KORD");
    await expect(card.getByTestId("airspace-where")).toContainText("N42°19.0′ W088°05.4′");
  },
);

test("a right-click on the chart asks what is there, and Close puts the card away", { tag: "@layout" }, async ({ page }) => {
  await page.goto("/app/plan");
  await settle(page);
  // Once the right-click's listener is on the map (PickedGl): the page
  // settled long before it on CI's runner, the chart's tiles slow, and
  // the right-click went to a canvas with nothing to hear it (PR #591).
  await mapLayersOn(page);
  const map = page.locator(".maplibregl-map");
  const box = (await map.boundingBox())!;
  await page.mouse.click(box.x + box.width * 0.5, box.y + box.height * 0.3, { button: "right" });
  await expect(page).toHaveURL(/[?&]at=-?\d+\.\d+(%2C|,)-?\d+\.\d+/);
  const card = page.getByTestId("airspace-card");
  await expect(card.getByTestId("airspace-band").first()).toBeVisible({ timeout: slow(30000) });
  await closeCard(page, "airspace-close");
  await expect(page).not.toHaveURL(/[?&]at=/);
  await expect(card).toHaveCount(0);
});

test("a point held on the chart goes into the route as the pilot's own point off the nearest fix: added, flown to direct, or held at", async ({
  page,
  planner,
}) => {
  // The owner's pick (mock 2 of the canvas's points, 2026-10-20): the
  // dropped point's card with Add to Route, Direct To and Hold Here. Its
  // name is the planner's (wingtip.fixes.frd_near), stubbed here.
  await page.route(
    (url) => url.pathname.endsWith("/airspace/at"),
    async (route) => {
      const real = planner.recordedAt(new URL(route.request().url())) as object;
      await route.fulfill({
        json: {
          ...real,
          point: {
            ident: "VPBNG/280/20",
            base: "VPBNG",
            course_deg: 280,
            distance_nm: 20,
            radial: false,
            name: "20 nm on 280° from VPBNG",
          },
        },
      });
    },
  );
  const open = async () => {
    await page.goto("/app/plan?dep=C81&dest=KDLH&at=42.35,-88.55");
    const card = page.getByTestId("airspace-card");
    // Named off the fix, the name the card's own; the line under the head
    // says where it is off it.
    await expect(card.getByTestId("airspace-name")).toHaveText("VPBNG/280/20", { timeout: slow(30000) });
    await expect(card.getByTestId("airspace-named")).toContainText("20 nm on 280° from VPBNG");
    return card;
  };
  // Added: in the stops, the card put away.
  await (await open()).getByTestId("point-add").click();
  await expect(page).toHaveURL(stopsAre("VPBNG/280/20"));
  await expect(page).not.toHaveURL(/[?&]at=/);
  // Flown to direct: from the departure with no position, the route as it
  // was kept for Cancel.
  await (await open()).getByTestId("point-direct").click();
  await expect(page).toHaveURL(/[?&]direct=VPBNG(%2F|\/)280(%2F|\/)20(&|$)/);
  await expect(page).toHaveURL(/[?&]was=/);
  // Held at: its hold's sheet once the plan has the leg to it.
  await (await open()).getByTestId("point-hold").click();
  await expect(page).toHaveURL(stopsAre("VPBNG/280/20"));
  const sheet = page.getByTestId("hold-sheet");
  await expect(sheet).toBeVisible({ timeout: slow(60000) });
  await expect(sheet.getByTestId("hold-course")).toHaveValue(/^\d{3}$/);
  await sheet.getByTestId("hold-set").click();
  await expect(page).toHaveURL(/[?&]holds=VPBNG(%2F|\/)280(%2F|\/)20(%3A|:)\d{3}(%3A|:)R(%3A|:)1M(%3A|:)2T(&|$)/);
});

test(
  "a point held opens its card at its size: the bands and the point's name come into the room held for them",
  { tag: "@layout" },
  async ({ page }) => {
    await installFrameRecorder(page);
    await page.goto("/app/plan");
    await settle(page);
    // Held once the map is at rest: held while it still flew to the pilot's
    // place, the click met no card (PR #591's run, passed on its retry).
    await mapStill(page);
    // And once the right-click's listener is on the map (PickedGl), as the
    // test above waits: still before it, CI's map took the click at 7.2 s
    // and mounted its layers at 8.2 s, and no card came (run 46425800470).
    await mapLayersOn(page);
    const box = (await page.locator(".maplibregl-map").first().boundingBox())!;
    // The lowest two bands' rows and the point's name from the first frame:
    // "Fetching the airspace here…" gave way to the bands with the point's
    // actions put in over them, a layout shift of 0.031 to 0.048 (the
    // flicker audit's FL-11).
    await expectDrawnOnce(
      page,
      async () => {
        await page.mouse.click(box.x + box.width * 0.45, box.y + box.height * 0.25, { button: "right" });
        await expect(page.getByTestId("airspace-card").getByTestId("airspace-band").first()).toBeVisible({ timeout: slow(30000) });
      },
      { card: "airspace-card", maxMoves: Number.POSITIVE_INFINITY, shiftBudget: 0.01 },
    );
  },
);
