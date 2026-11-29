import { test, expect } from "@playwright/test";
import { grabberTo, openNavLog, navLogSheet, settle, sideDrawer, sheetFoot, slow } from "./helpers";

/**
 * With no airplane picked, the plan shows what the route is -- its
 * destination, its miles, its legs' courses and checkpoints -- and none of
 * what an airplane would make of it: no time, fuel, groundspeed, arrival
 * or tops of climb and descent. The owner (2026-11-08): "If no airplane is
 * entered, only show the distance and the things you can without airplane
 * profile, don't assume." It was a C172 at 40 gal, unsaid (the FPL audit's
 * A14).
 */

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    const kept = JSON.parse(localStorage.getItem("wingtip.preferences") ?? '{"state":{},"version":6}');
    localStorage.setItem(
      "wingtip.preferences",
      JSON.stringify({ ...kept, version: 6, state: { ...kept.state, aircraft: { profile: "", label: "", none: true } } }),
    );
  });
});

test(
  "no airplane picked: the strip is To and Dist, the nav log its courses and miles, and nothing of a C172",
  { tag: "@layout" },
  async ({ page }) => {
    await page.goto("/app/plan?dep=KUGN&dest=KOSH");
    await settle(page);
    const strip = sheetFoot(page).getByTestId("flight-line");
    await expect(strip).toContainText(/DIST/i, { timeout: slow(60000) });
    await expect(strip.getByTestId("navlog-ete")).toHaveCount(0);
    await expect(strip.getByTestId("navlog-fuel")).toHaveCount(0);
    // The columns kept, the time a dash that asks for an
    // airplane, where the two went unsaid (the UI audit's C2, 2026-11-17).
    const asks = strip.getByTestId("strip-pick-airplane");
    await expect(asks).toHaveCount(1);
    await expect(asks.first()).toHaveText("—");
    // The figure's name as WORDING says it, a name in Title Case (rules.md,
    // "A name is in Title Case": "Time En Route").
    await expect(asks.first()).toHaveAccessibleName("Time En Route: pick an airplane for it");
    // At the pill a tap on the figures opens the sheet half way (SheetParts'
    // foot), and at half a short route's figures pass under the actions'
    // floating bar (docs/design/web.md, FplTabBar): all the way up, each dash
    // is its own button.
    await grabberTo(page, "full");
    await asks.first().click();
    await expect(page.getByTestId("aircraft-input")).toBeFocused();
    await page.getByTestId("aircraft-input").blur();
    // The arrival's time a dash like the rest: the airplane is asked for in
    // the N-number field alone (the UI audit's C3, the owner, 2026-11-17).
    await expect(sideDrawer(page).getByTestId("point-pick-airplane")).toHaveCount(0);
    await openNavLog(page);
    // A desktop's table (docs/design/web.md §4): only the columns no
    // airplane changes -- no heading, groundspeed, time or fuel.
    const desk = (page.viewportSize()?.width ?? 0) >= 1024;
    const log = navLogSheet(page).getByTestId(desk ? "navlog-table" : "navlog-list");
    await expect(log.locator('[role="row"][data-kind="destination"]')).toBeVisible({ timeout: slow(60000) });
    await expect(log.locator('[role="row"][data-kind="toc"], [role="row"][data-kind="tod"]')).toHaveCount(0);
    if (desk) {
      for (const column of ["mh", "gs", "ete", "fuel", "eta"]) await expect(log.getByTestId(`navlog-row-${column}`)).toHaveCount(0);
      await expect(log.getByTestId("navlog-row-dist").last()).toHaveText(/^\d+\.\d$/);
      return;
    }
    await expect(log).not.toContainText(/\d min\b/);
    await expect(log.getByTestId("navlog-list-heads")).not.toContainText("ETA");
    await expect(log.getByTestId("navlog-row-dist").first()).toContainText(/nm/);
  },
);
