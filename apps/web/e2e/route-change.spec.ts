import { test, expect, type Page } from "./test";
import { expectDrawerClosed, mapStill, openPanel, settle, settled, sideDrawer, slow, typeRoute, grabberTo } from "./helpers";
import { courseBox } from "./mapProbes";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

/**
 * The route changed in its box: every point sits as close to the next
 * as the next, and the map fits the whole course again into the room
 * above the sheet, a stop taken out as much as a new destination, and
 * the sheet turning under the fit (the owner, 2026-11-11: "Look at the
 * spacing of first airport in route and also it didn't center the
 * course on the map").
 */

/** The course inside the room above a phone's sheet, its middle the
 *  room's middle, give or take the margin's rounding. */
async function centredAboveSheet(page: Page) {
  // Polled: the course's box, until the map has fitted it above the sheet.
  await expect(async () => {
    const line = await courseBox(page);
    const sheet = (await sideDrawer(page).boundingBox())!;
    expect(line.y, "the course's top on the screen").toBeGreaterThanOrEqual(0);
    expect(line.y + line.height, "the course clear of the sheet").toBeLessThanOrEqual(sheet.y);
    expect(Math.abs(line.y + line.height / 2 - sheet.y / 2), `course ${JSON.stringify(line)} above the sheet at ${sheet.y}`).toBeLessThan(
      24,
    );
  }).toPass({ timeout: slow(10_000) });
}

type Lowered = Window & { __loweredInFlight?: boolean };

/** The sheet's stock key (Escape, on its trigger) pressed in the task the
 *  map's next fitBounds is made in, the fit just started: whether the map
 *  was moving then is kept on window.__loweredInFlight. The map is the one
 *  the app puts on window.__wingtipMaps in a browser a test drives. */
async function lowerAsTheFitStarts(page: Page) {
  await page.evaluate(() => {
    type GlMap = { fitBounds: (...a: unknown[]) => unknown };
    const map = (window as unknown as { __wingtipMaps: GlMap[] }).__wingtipMaps.at(-1)!;
    const fitBounds = map.fitBounds;
    map.fitBounds = function (this: unknown, ...a: unknown[]) {
      map.fitBounds = fitBounds;
      const made = fitBounds.apply(this, a);
      (window as Lowered).__loweredInFlight = document.querySelector("[data-testid=gl-map]")!.hasAttribute("data-moving");
      document
        .querySelector("[data-testid=sidebar-trigger-button]")!
        .dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", code: "Escape", bubbles: true, cancelable: true }));
      return made;
    };
  });
}

test(
  "the route box's pills read left to right with no arrows, each the same gap from the next, a three-letter departure too",
  { tag: "@layout" },
  async ({ page }) => {
    await page.goto("/app/plan?dep=C81&stops=KUGN&dest=KPWK");
    await settle(page);
    await openPanel(page);
    await typeRoute(page);
    const slide = sideDrawer(page).getByTestId("route-slide");
    await expect(slide.locator("[data-point]")).toHaveCount(3);
    // ForeFlight's route editor (the owner, 2026-11-23): no arrow between two
    // pills, the gap between each two the same, gap-2's 8; and each ident as
    // far in from its pill's edge as the others are (C81 sat 14 points short
    // once). The pill is its ident alone, no mark (b1ebeeb1b, "Keep it simple
    // pills"): its text first, a caution's "!" after it.
    await expect(slide.getByTestId("route-arrow")).toHaveCount(0);
    const pills = await slide.evaluate((el) =>
      [...el.querySelectorAll<HTMLElement>("[data-point]")].map((pill) => {
        const box = pill.getBoundingClientRect();
        const range = document.createRange();
        range.selectNodeContents(pill.firstChild!);
        return { left: box.left, right: box.right, top: box.top, before: range.getBoundingClientRect().left - box.left };
      }),
    );
    const befores = pills.map((p) => p.before);
    expect(Math.max(...befores) - Math.min(...befores), JSON.stringify(pills)).toBeLessThan(1.5);
    const gaps = pills.slice(1).map((p, i) => p.left - pills[i]!.right);
    for (const gap of gaps) expect(Math.abs(gap - 8), JSON.stringify(pills)).toBeLessThan(1.5);
  },
);

test("a stop taken out fits the map to the course again, above the half sheet", { tag: "@layout" }, async ({ page }) => {
  test.skip(page.viewportSize()!.width >= 660, "a phone's sheet; from md up the card is at the side");
  await page.goto("/app/plan?dep=C81&stops=KDPA&dest=KPWK");
  await settle(page);
  await openPanel(page);
  // Opened to edit, all the way up, the stop taken out, and back at half,
  // where the route folds (the one layout).
  await typeRoute(page);
  await settled(sideDrawer(page));
  // The same two ends: the fit was once per departure and destination,
  // and a stop put in or taken out left the map where it was.
  await sideDrawer(page).getByRole("button", { name: "Stop 1 KDPA" }).focus();
  await page.keyboard.press("Delete");
  await expect(page).not.toHaveURL(/[?&]stops=/);
  await grabberTo(page, "half");
  await mapStill(page);
  await centredAboveSheet(page);
});

// The fit's flight, as a pilot sees it: with the calm start's reduced
// motion MapLibre jumps the fit in one go, so there is no fit in flight
// for the sheet to turn under, and nothing moving to see.
test.describe("the fit flying", () => {
  test.use({ motion: true });

  test(
    "a destination typed as the sheet goes down is fitted to the room the sheet leaves, not left half way",
    { tag: "@layout" },
    async ({ page }) => {
      test.skip(page.viewportSize()!.width >= 660, "a phone's sheet; from md up the card is at the side");
      await page.goto("/app/plan?dep=C81&dest=KUGN");
      await settle(page);
      await openPanel(page);
      await typeRoute(page);
      await settled(sideDrawer(page));
      await mapStill(page);
      // Lowered while the fit flies, as the keyboard going or a flick of the
      // grabber turns it: the sheet's own ease of the padding stopped the
      // fit where it was, the course off the middle and part under the sheet.
      // The stock key is sent from the page as the fit starts: the fit flies
      // CAMERA_MS (400 ms), and on CI's slowed runner the Enter, the URL's
      // check and a look for data-moving took longer, so the fit was over
      // before the sheet was touched (full run 46428728597, mobile, twice).
      await lowerAsTheFitStarts(page);
      const field = sideDrawer(page).getByTestId("route-type");
      await field.fill("KPWK");
      await field.press("Enter");
      await expect(page).toHaveURL(/[?&]dest=KPWK(&|$)/);
      await expect.poll(() => page.evaluate(() => (window as Lowered).__loweredInFlight), { timeout: slow(10_000) }).toBe(true);
      await expectDrawerClosed(page);
      await mapStill(page);
      await centredAboveSheet(page);
    },
  );
});
