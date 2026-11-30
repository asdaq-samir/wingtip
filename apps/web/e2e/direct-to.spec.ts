import { test, expect } from "./test";
import { grabberTo, typeRoute, searchAirports, settle, sheetUpToType, showTabs } from "./helpers";
import { ownHomeBase } from "./oneSearch";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

/**
 * Fly Here as an EFB's Direct-To, at the pilot's ask: from where the
 * pilot is -- the present position itself, as in the air a Direct-To goes
 * from wherever the airplane is -- over Home. The position is near
 * Campbell Airport (C81), and Home is set to Madison, elsewhere.
 */
test.use({ geolocation: { latitude: 42.3246, longitude: -88.0741 }, permissions: ["geolocation"] });

test("Fly Here goes direct from the present position, not from Home", { tag: "@layout" }, async ({ page }) => {
  // Home is the account's (lib/homeAirport): Madison, kept to this page,
  // never written to the suite's shared account.
  await ownHomeBase(page, "KMSN");
  await page.goto("/app/plan");
  await settle(page);
  // The one search, at the pill: the sheet's first row.
  await grabberTo(page, "peek");
  await showTabs(page);
  const search = page.getByTestId("search-airports");
  await search.click();
  await sheetUpToType(page);
  await search.fill("KDLH");
  await searchAirports(page).filter({ hasText: "KDLH" }).first().click();
  await page.getByTestId("place-card").getByTestId("fly-here").click();
  await expect(page).toHaveURL(/[?&]dest=KDLH/, { timeout: 15_000 });
  await expect(page).toHaveURL(/[?&]dep=(%40|@)42\.3246(%2C|,)-88\.0741/);
  // Half way, where the card was, the route folded to its line, opened to
  // its box from the present position: put away, the pill is the route's
  // figures alone.
  await typeRoute(page);
  await expect(page.getByTestId("route-dep")).toContainText("POS0");
});
