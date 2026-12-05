import { expect, type Page } from "@playwright/test";
import { frontSheet, grabberTo, inSheet, openMapSettings, settle } from "./helpers";
import { escapeAway } from "./sheetHelpers";

/* The Map card, the Settings its gear opens, and the map's 3D button
   (features/map-settings, features/settings, ThreeDButton; the owner's
   option A, 2026-11-13), apart from helpers.ts, which is at its size. */

/** The app's Settings opened by the Map card's gear, at its Map group
 *  (lib/openSettings; the owner's option A, 2026-11-13), the card opened
 *  first where it is not; and from it a page -- the alerts, ATC, Help &
 *  About or its Sources -- where one is asked for. */
export async function openSettingsPage(page: Page, sub?: "alerts" | "atc" | "help" | "sources") {
  const card = page.getByTestId("map-settings");
  if (!(await card.isVisible())) await openMapSettings(page);
  await card.getByTestId("card-settings").click();
  await expect(page.getByTestId("settings-page")).toBeVisible();
  for (const row of sub === "sources" ? ["help-row", "sources-row"] : sub ? [`${sub}-row`] : []) await page.getByTestId(row).click();
}

/** The Map card and Settings over it put away: Escape goes back a page at
 *  a time, as each close does, then puts each card away (escapeAway). */
export async function closeMapSettings(page: Page) {
  await escapeAway(page, "map-settings", "console-sheet");
}

/** The map's round 3D button (ThreeDButton) set on or off on the planner,
 *  before a route is loaded, as Apple Maps' 3D is: "2D" while the map
 *  stands in 3D, named by what a tap does (ThreeDButton). Over a phone's sheet all the way up the map's buttons
 *  give way: the sheet lowered first. */
export async function setMap3d(page: Page, on: boolean) {
  // What the bare planner asks, left for the next page as soon as the
  // button is tapped (the Saved list, the airspace in view at the camera's
  // first rest), never comes, as from a stack slower than the test: whether
  // it came before the next page, and what it asked after, was as the
  // frames fell (a HAR spec's recording; docs/CI.md, "HAR specs"). Only
  // while the page is the bare one: the next page's are its own.
  await page.route(
    (url) => (url.pathname === "/api/flights" || url.pathname === "/api/planner/airspace/volumes") && page.url().endsWith("/app/plan"),
    () => {},
  );
  await page.goto("/app/plan");
  await tapMap3d(page, on);
}

/** The 3D button tapped on the page as it is, as a pilot does over the
 *  route already on the map, where setMap3d opens the planner bare first:
 *  in 3D that is a whole 3D scene drawn for no route, which on a software
 *  renderer is tens of seconds (airspace-3d.spec). */
export async function tapMap3d(page: Page, on: boolean) {
  if ((page.viewportSize()?.width ?? 0) < 660 && (await frontSheet(page).getAttribute("data-panel")) === "full")
    await grabberTo(page, "peek");
  const button = page.getByTestId("map-3d-button");
  if ((await button.textContent()) !== (on ? "2D" : "3D")) await button.click();
  await expect(button).toHaveText(on ? "2D" : "3D");
  await expect(button).toHaveAccessibleName(on ? "Show in 2D" : "Show in 3D");
}

/** The Map card's Route Checkpoints switch (`waypoints-toggle`; moved from
 *  the route's ••• menu, 2026-11-21, when More kept three items), turned
 *  over, remembered per browser, so the route loaded after shows it. */
export async function routeMenuSwitch(page: Page, testId: "waypoints-toggle", on: boolean, route = "/app/plan?dep=C81&dest=KDLH") {
  await page.goto(route);
  await settle(page);
  await openMapSettings(page);
  const item = page.getByTestId("map-settings").getByTestId(testId);
  await expect(item).toBeChecked({ checked: !on });
  // Below the layers' tiles: the card pulled up to it, as a pilot does.
  await inSheet(page, item);
  await item.click();
  await expect(item).toBeChecked({ checked: on });
  await closeMapSettings(page);
}
