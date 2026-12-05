import { test, expect } from "./test";
import { airportSearch, searchAirports, settle, sideDrawer } from "./helpers";
// The planner's and the gateway's answers from this spec's HARs (e2e/har/search-desk).
test.use({ har: true });

/**
 * The one search on a desktop (docs/design/web.md §1), Base UI's
 * Autocomplete as it is: the first row highlighted as the results come
 * (autoHighlight "always"), so Enter opens its card. The mobile project, a
 * phone's width, skips it.
 */
test.beforeEach(({ page }) => {
  test.skip((page.viewportSize()?.width ?? 0) < 1024, "a desktop's layout");
});

test("Enter opens the first airport's card, the row the search highlights", { tag: "@layout" }, async ({ page }) => {
  await page.goto("/app/plan");
  await settle(page);
  // The search page's Nearest, of the map's middle, in first: asked once
  // the map's middle is known, before the card opened or after as the
  // frames fell, and with the card open never.
  await expect(sideDrawer(page).getByTestId("nearest-strip-field").first()).toBeVisible({ timeout: 30_000 });
  const search = await airportSearch(page);
  await search.fill("KOSH");
  await expect(searchAirports(page).filter({ hasText: "KOSH" }).first()).toBeVisible({ timeout: 10_000 });
  await expect(search).toHaveAttribute("aria-activedescendant", /.+/);
  await search.press("Enter");
  const card = sideDrawer(page).getByTestId("place-card");
  await expect(card.getByTestId("place-name")).toHaveText("KOSH", { timeout: 10_000 });
  expect(new URL(page.url()).searchParams.get("dest")).toBeNull();
});
