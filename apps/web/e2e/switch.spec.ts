import { test, expect, type Page } from "./test";
import {
  consolePage,
  consoleSheet,
  settle,
  roleMenu,
  openPanel,
  typeRoute,
  closeSidebarWithTheStockKey,
  expectDrawerClosed,
  noTips,
  sideDrawer,
} from "./helpers";
// The planner's answers from recordings (e2e/recorded), not the stack's: C81 to KDLH's plan and Brief, the nearest airports.
test.beforeEach(async ({ planner }) => {
  await planner.briefed();
  await planner.nearest();
});

/**
 * The two pages and the switch between them: the Dev-mode switch, the
 * header they share, and the old addresses that land on one or other.
 */

test("the console's role menu flips to the dev page, the console staying out, and back to where it was flipped from", async ({ page }) => {
  // From the planner's search bar, where its console's button is: a
  // route on screen takes the bar's place, and the button with it.
  await page.goto("/app/plan");
  await settle(page);

  // Pilot on Plan, in the console's title -- the one control that
  // switches roles, in the same place on both pages.
  let roles = await roleMenu(page);
  await expect(roles.pilot).toHaveAttribute("aria-checked", "true");

  // Developer: the dev page, on its own route, and the console still
  // out -- the developer's now.
  await roles.developer.click();
  await page.waitForURL(/\/app\/dev/);
  // The dev page drawn, its console out again: drawn afresh there, the
  // page open in it (Pilot Details, the role's menu) went with the old one.
  await settle(page);
  await expect(consoleSheet(page)).toBeVisible();
  // Its You the pilot's, with the developer's own Status under Settings'
  // Help & About (DevPanel; the owner, 2026-11-13): the stack's Services
  // with the pilot's status.
  await consolePage(consoleSheet(page), "Status");
  await expect(consoleSheet(page).getByRole("button", { name: /^Services/ })).toBeVisible({ timeout: 15000 });
  roles = await roleMenu(page);
  await expect(roles.developer).toHaveAttribute("aria-checked", "true");

  // Pilot again: back to exactly where it was flipped from (`state.from`,
  // useDevMode's own).
  await roles.pilot.click();
  // The planner as it was, all the way up being its address's (`view`).
  await page.waitForURL(/\/app\/plan(\?view=full)?$/);
});

test("the panel's head looks the same on both pages: the console's role says which one this is", { tag: "@layout" }, async ({ page }) => {
  await page.goto("/app/plan");
  await settle(page);
  // At rest, as the dev page opens: the planner opens half way up.
  await closeSidebarWithTheStockKey(page);
  await expectDrawerClosed(page);
  // The pill on both pages the tab bar alone, no head under it: the panel's own.
  const pilotBg = await page.locator('[data-slot="map-panel"]').evaluate((el) => getComputedStyle(el).backgroundColor);
  await expect(page.locator("[data-mode]")).toHaveAttribute("data-mode", "pilot");
  await expect((await roleMenu(page)).developer).toHaveAttribute("aria-checked", "false");
  await page.goto("/app/dev");
  await settle(page);
  const devBg = await page.locator('[data-slot="map-panel"]').evaluate((el) => getComputedStyle(el).backgroundColor);
  await expect(page.locator("[data-mode]")).toHaveAttribute("data-mode", "dev");
  await expect((await roleMenu(page)).developer).toHaveAttribute("aria-checked", "true");
  expect(devBg).toBe(pilotBg);
});

test("the route box leads the pill's head the same, signed in or out", { tag: "@layout" }, async ({ page, browser }) => {
  // Where the box starts in its row: the same for someone signed out,
  // whose actions differ. (The dev page's form has no pill to set it
  // against: its pill is the tabs.) From the panel's edge: at the pill's
  // size the route is the pill's, not in the panel's header.
  const lead = (p: Page) =>
    sideDrawer(p).evaluate((panel) => {
      const form = panel.querySelector("[data-testid=route-box]")!.getBoundingClientRect();
      return Math.round(form.left - panel.getBoundingClientRect().left);
    });
  const leads: number[] = [];
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  // The route's box, its field: the timeline's toggle turns the grouped
  // box into it (typeRoute; the owner, 2026-11-22), where the timeline is
  // what a whole route opens on.
  await typeRoute(page);
  leads.push(await lead(page));
  const signedOut = await browser.newContext({
    baseURL: new URL(page.url()).origin,
    viewport: page.viewportSize(),
    storageState: { cookies: [], origins: [] },
  });
  await signedOut.addInitScript(noTips);
  const planner = await signedOut.newPage();
  await planner.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(planner);
  await openPanel(planner);
  await typeRoute(planner);
  leads.push(await lead(planner));
  await signedOut.close();
  expect(Math.max(...leads) - Math.min(...leads)).toBeLessThanOrEqual(1);
  expect(Math.max(...leads)).toBeLessThanOrEqual(16);
});

test("dev page opened on its own: Pilot falls back to the planner with the dev page's own route", async ({ page }) => {
  await page.goto("/app/dev?dep=C81&dest=KDLH");
  await settle(page);
  await (await roleMenu(page)).pilot.click();
  await page.waitForURL(/\/app\/plan\?dep=C81&dest=KDLH$/);
});

test("the old Settings address lands on the planner", async ({ page }) => {
  await page.goto("/app/settings");
  await page.waitForURL("**/app/plan");
});
