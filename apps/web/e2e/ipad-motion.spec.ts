import { test, expect, type Page } from "./test";
import { searchAirports, settle, sheetUpToType, showTabs } from "./helpers";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

// About motion: the page's transitions and animations as a pilot sees them (test.ts).
test.use({ motion: true });

/**
 * On an iPad (the webkit-ipad project), what the pilot touches moves with
 * the map that makes room for it, on the Drawer's time: a card in the
 * inspector slides in from the right edge and fades (the apple-design
 * audit of 2026-11-23, H1), there in one frame once while the map eased
 * beside it. A card whose caller goes with its close is gone at once, its
 * content gone with it (cardMotion's GONE); the side panel is put in and
 * out with a cut, a panel beside the map, where a hand-made clip glide
 * once ran (H2). Read from the
 * browser's own transition and animation events, not sampled frames: an
 * iPad's WebKit without a GPU draws a frame a second at times, and a
 * sampled frame missed the 450 ms ease.
 */

/** The transitions run on the inspector's card from now on. */
async function watchMotion(page: Page) {
  await page.evaluate(() => {
    const w = window as unknown as { motion: string[] };
    w.motion = [];
    document.addEventListener("transitionrun", (e) => {
      const el = e.target as Element;
      if (el.matches('[data-slot="map-inspector"] [data-sheet-card]'))
        w.motion.push(`card:${e.propertyName}:${getComputedStyle(el).transitionDuration}`);
    });
  });
}
const motion = (page: Page) => page.evaluate(() => (window as unknown as { motion: string[] }).motion);

test(
  "on an iPad on its side a card in the inspector comes in from its edge and fades, and is gone at once as it is put away",
  { tag: "@layout" },
  async ({ page }) => {
    await page.setViewportSize({ width: 1194, height: 834 });
    await page.goto("/app/plan");
    await settle(page);
    await showTabs(page);
    await sheetUpToType(page);
    await page.getByTestId("search-airports").fill("KORD");
    const row = searchAirports(page).first();
    await expect(row).toBeVisible();
    await watchMotion(page);
    await row.click();
    const card = page.locator('[data-slot="map-inspector"] [data-sheet-card][data-open]');
    await expect(card).toBeVisible();
    // Its fade on the Drawer's time (WebKit names no transitionrun for the
    // move from the edge, which eases with it on the same time).
    await expect.poll(() => motion(page)).toEqual(expect.arrayContaining(["card:opacity:0.45s"]));
    await expect.poll(() => card.evaluate((c) => getComputedStyle(c).opacity)).toBe("1");
    await page.evaluate(() => ((window as unknown as { motion: string[] }).motion.length = 0));
    await card.focus();
    await page.keyboard.press("Escape");
    // Its caller gone, it goes with no fade: nothing left on it to fade.
    await expect(page.locator('[data-slot="map-inspector"] [data-sheet-card]')).toHaveCount(0);
    expect(await motion(page)).toEqual([]);
  },
);
