import { test, expect } from "./test";
import {
  openRoute,
  settle,
  tapTheChart,
  settled,
  closeCard,
  sideDrawer,
  sheetFoot,
  expectDrawerClosed,
  expectDrawerOpen,
  closeSidebarWithTheStockKey,
  openedDrawerBox,
  openBrief,
  openBriefing,
  openTab,
  openSection,
  panelTabs,
  grabberTo,
  controlsInSight,
  openNavLog,
  closeNavLog,
  navLogSheet,
  briefPage,
  toastSaying,
} from "./helpers";
import { watchFor } from "./pacing";

// The planner's and the gateway's answers from this spec's HARs (e2e/har/briefing), but for the journey that walks the real stack (@e2e).
test.use({ har: true });

/**
 * The flight planning panel: how it opens -- from its grabber, a pasted
 * link, a route arriving as it opens -- and closes, what its head
 * holds, and how the briefing in it ends.
 */

test(
  "plan page: the flight planning drawer opens the way the Model Training drawer does, the same panel beside the map, with the two inputs and Print in its header and the totals in the nav log's own section",
  { tag: "@layout" },
  async ({ page }) => {
    const viewport = page.viewportSize();
    if (!viewport) throw new Error("no viewport configured");

    // The Model Training drawer first, on the dev page: where it sits
    // and how wide it is.
    await page.goto("/app/dev");
    await settle(page);
    await grabberTo(page, "full");
    const drawer = sideDrawer(page);
    const devBox = await openedDrawerBox(page);
    expect(devBox).not.toBeNull();

    // The flight planning panel: the URL says briefing, and it is the
    // same panel in the same place -- a strip of map beside it from md
    // up; on a phone the sheet, the screen's width all the way out, as
    // Maps' is.
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await grabberTo(page, "full");
    await expect(page).toHaveURL(/[?&]view=full/);
    const box = await openedDrawerBox(page);
    expect(box).not.toBeNull();
    expect(Math.abs(box!.width - devBox!.width)).toBeLessThan(2);
    expect(Math.abs(box!.x - devBox!.x)).toBeLessThan(2);
    if (viewport.width >= 660) expect(box!.width).toBeLessThan(viewport.width);
    else expect(Math.round(box!.width)).toBe(viewport.width);

    // The panel's controls are the two inputs the log is computed from
    // -- the airplane in the route's box, the departure time on the
    // departure's step in the route's list (the owner's ask) -- and nothing
    // else of the log's.
    await controlsInSight(page);
    await expect(drawer.getByTestId("aircraft-select")).toBeVisible();
    await openRoute(page);
    await expect(drawer.getByTestId("procedures").getByTestId("depart-date")).toBeVisible();
    expect(await drawer.getByRole("tabpanel", { includeHidden: true }).getByTestId("aircraft-select").count()).toBe(0);
    // The panel's tabs, in the pilot's order, the nav log's up: it holds
    // the totals above the table.
    // "Perf" on its tab, its name whole (PanelTabs). No Airports tab: the
    // airports are the Brief's sections, at the pilot's ask.
    // The route's pages, the Brief's, all the way up.
    await openBrief(page);
    await grabberTo(page, "full");
    // Opened on its grouped list, a row a part of the flight (the owner's
    // option A), each opening its page; the pages' tabs over a page.
    await expect(drawer.getByTestId("brief-glance").locator("button[data-testid^='brief-glance-']")).toHaveCount(4);
    await briefPage(page, "Preflight");
    await expect(panelTabs(page).getByRole("tab")).toHaveText(["Preflight", "Depart", "En Route", "Arrive"]);
    // All four on the panel's line, none past its edge.
    const tabsBox = (await panelTabs(page).boundingBox())!;
    for (const tab of await panelTabs(page).getByRole("tab").all()) {
      const box = (await tab.boundingBox())!;
      expect(box.x).toBeGreaterThanOrEqual(tabsBox.x - 1);
      expect(box.x + box.width).toBeLessThanOrEqual(tabsBox.x + tabsBox.width + 1);
    }
    await expect(panelTabs(page).getByRole("tab", { name: "Preflight" })).toHaveAttribute("aria-selected", "true");
    // FPL all the way up, the route in order; the nav log in its own sheet.
    await openTab(page, "Nav Log");
    await openRoute(page);
    await expect(drawer.getByTestId("procedures")).toBeVisible();
    await openNavLog(page);
    await expect(navLogSheet(page).getByRole("table", { name: /Navigation log from/i })).toBeVisible();
    await closeNavLog(page);
    // The altitude, its chip beside the airplane in the pill, once the log
    // has streamed in.
    await controlsInSight(page);
    await expect(drawer.getByTestId("altitude-why")).toHaveAccessibleName(/\d,\d{3} feet|FL\d{3}/, { timeout: 60000 });
    await grabberTo(page, "full");
    // The figure and its unit held together by a no-break space (FigureStrip).
    await expect(sheetFoot(page).locator('[data-slot="section-summary"]').first()).toContainText(/\d\snm/, { timeout: 60000 });
    // Leaving's weather on Depart, laid open, the nav log out of the page.
    await openTab(page, "Depart");
    await expect(drawer.locator('[data-tab="depart"]').getByRole("heading", { name: "Weather" })).toBeVisible();
    await expect(drawer.getByRole("table", { name: /Navigation log from/i })).toHaveCount(0);

    // Back on FPL all the way up, the route's box over its chips and side
    // view, where the pill has them, the figures pinned at the foot; the
    // account button beside the search, not a gear in the head.
    await openTab(page, "Nav Log");
    await expect(sheetFoot(page).getByTestId("flight-line")).toBeVisible();
    await expect(drawer.getByTestId("route-summary").or(drawer.getByTestId("route-editor")).first()).toBeVisible();
    expect(await page.locator("header").getByTestId("account-button").count()).toBe(0);

    // The Brief, the Nav Log and the route's ••• one floating bar at the
    // sheet's foot (FplTabBar; the owner, 2026-11-17: "move everything to the
    // tab bar with a ... instead of share"), none of them in the airplane's
    // and the altitude's line over the route; the Profile is the altitude
    // pill's own button there (the owner, 2026-11-20: "can FL show profile
    // button rather than in the tab bar?").
    const tiles = await Promise.all(
      ["route-brief", "route-navlog", "share-route"].map(async (id) => (await sheetFoot(page).getByTestId(id).boundingBox())!),
    );
    for (const tile of tiles) expect(Math.abs(tile.y - tiles[0]!.y)).toBeLessThan(2);
    await expect(drawer.getByTestId("route-strip").getByTestId("share-route")).toHaveCount(0);
    await expect(sheetFoot(page).getByTestId("fpl-actions").getByTestId("route-profile")).toHaveCount(0);
    await expect(drawer.getByTestId("altitude-group").getByTestId("route-profile")).toBeVisible();
    const airplane = (await drawer.getByTestId("aircraft-select").boundingBox())!;
    expect(tiles[0]!.y).toBeGreaterThan(airplane.y + airplane.height);
    // The departure's time on its step in the route's list, not in this
    // line, at the owner's ask: the airplane's chip leads the line instead.
    await openRoute(page);
    await expect(drawer.getByTestId("procedures").getByTestId("depart-date")).toBeVisible();
    await sheetFoot(page).getByTestId("share-route").click();
    // More keeps the link; Save is the Brief's and File the button beside
    // the tab bar (the owner, 2026-11-21).
    await expect(page.getByRole("menu").getByTestId("share-link")).toBeVisible();
    await expect(page.getByRole("menu").getByTestId("save-flight-button")).toHaveCount(0);
    await expect(page.getByRole("menu").getByTestId("file-flight-plan")).toHaveCount(0);
    await expect(page.getByRole("menu").getByTestId("print-briefing")).toHaveCount(0);
    await page.keyboard.press("Escape");
  },
);

test(
  "each card's Share is its own: the Brief's prints the briefing, the nav log's the nav log, and neither has the route's",
  { tag: "@layout" },
  async ({ page }) => {
    // The owner's asks ("every share button needs to be specific to that
    // card. So printing briefing should only be in brief card"; "printing
    // navlog should be in navlog").
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await grabberTo(page, "full");
    const drawer = sideDrawer(page);
    const menu = page.getByRole("menu");
    await openBrief(page);
    await page.getByTestId("card-share").click();
    await expect(menu.getByTestId("print-briefing")).toBeVisible();
    // Its Refresh in its menu, the head keeping Share and ✕ alone (rules.md).
    await expect(menu.getByTestId("brief-refresh")).toHaveText("Refresh");
    await expect(page.getByTestId("brief-card").locator("[data-sheet-head] [data-testid=brief-refresh]")).toHaveCount(0);
    await expect(menu.getByTestId("print-kneeboard")).toHaveCount(0);
    await expect(menu.getByTestId("route-clear")).toHaveCount(0);
    await page.keyboard.press("Escape");
    await expect(menu).toHaveCount(0);
    await settled(drawer);
    await closeCard(page, "brief-close");
    await expect(drawer.getByTestId("brief-card")).toHaveCount(0);
    await openNavLog(page);
    await page.getByTestId("card-share").click();
    await expect(menu.getByTestId("print-kneeboard")).toHaveText("Print Nav Log");
    await expect(menu.getByTestId("print-briefing")).toHaveCount(0);
    await expect(menu.getByTestId("brief-refresh")).toHaveCount(0);
    await expect(menu.getByTestId("route-clear")).toHaveCount(0);
    await page.keyboard.press("Escape");
  },
);

test(
  "plan page: the nav log and the summary on screen, the 'planning aid only' reminder no longer under them",
  { tag: "@layout" },
  async ({ page }) => {
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);

    await openBriefing(page);
    // In Settings' About now, at the pilot's ask, not at the foot of the
    // tabs; never a toast, which covered the nav log's last rows.
    await expect(sideDrawer(page).getByTestId("planning-aid-note")).toHaveCount(0);
    await expect(toastSaying(page, "planning aid for VFR and IFR flight")).toHaveCount(0);

    // FPL's route in order, the nav log a sheet of its own, and the briefing
    // in the Brief's pages. No "Flight Plan Summary": the line at the foot
    // carries the totals, its chip beside the airplane the altitude.
    const drawer = sideDrawer(page);
    await openTab(page, "Nav Log");
    await openRoute(page);
    const route = drawer.getByTestId("procedures");
    await expect(route).toBeVisible();
    await expect(drawer.getByText("Flight Plan Summary")).toHaveCount(0);
    await openNavLog(page);
    await expect(navLogSheet(page).getByRole("table", { name: /Navigation log from/i })).toBeVisible();
    await closeNavLog(page);
    // Another tab takes its place, and back.
    await openTab(page, "Brief");
    await openSection(page, "C81 · Departure");
    await expect(drawer.locator('[data-tab="depart"] [data-title="C81 · Departure"]')).toBeVisible();
    // Kept, hidden, for the way back (Activity).
    await expect(route).toBeHidden();
    await openTab(page, "Nav Log");
    await openRoute(page);
    await expect(route).toBeVisible();
  },
);

test("plan page: the drawer closes the way the stock components close, and nothing else", { tag: "@layout" }, async ({ page }) => {
  // This app binds no key of its own to the drawer. A hand-written
  // Escape listener used to, and it is gone: a phone's drawer is a
  // stock Sheet and closes on Escape by itself, a desktop's is
  // shadcn's panel and toggles on Cmd/Ctrl+B. Whatever those do is
  // what this does.
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);

  await openBriefing(page);
  const drawer = sideDrawer(page);
  await openTab(page, "Weather");
  await expect(drawer.getByRole("heading", { name: "Adverse Conditions" })).toBeVisible();
  // No toggle to a narrower nav log: the drawer has the one width.
  expect(await drawer.getByTestId("sidebar-expand-toggle").count()).toBe(0);

  // The Weather is a page of the Brief's card over FPL, the Drawer's own
  // nested drawer: every close goes back one (the card rule), so the stock
  // Escape takes the page back to the Brief's cards (PanelTabs), then puts
  // the card away, then lowers the sheet.
  await closeSidebarWithTheStockKey(page);
  await expect(drawer.getByTestId("brief-glance")).toBeVisible();
  await expect(page.locator("[data-sheet-card][data-open]")).toHaveCount(1);
  await closeSidebarWithTheStockKey(page);
  await expect(page.locator("[data-sheet-card][data-open]")).toHaveCount(0);
  await closeSidebarWithTheStockKey(page);
  await expectDrawerClosed(page);
  await expect(page).not.toHaveURL(/[?&]view=full/);
});

// The journey that walks the real stack (@e2e), not the HARs.
test.describe(() => {
  test.use({ har: false });
  test(
    "plan page: a pasted briefing link opens the panel, and its grabber closes and reopens it",
    { tag: ["@smoke", "@e2e", "@layout"] },
    async ({ page }) => {
      await page.goto("/app/plan?dep=C81&dest=KDLH&view=full");
      await settle(page);
      const drawer = sideDrawer(page);
      await expect(drawer).toBeVisible();
      // All the way up the route's box and chips with Share, the figures
      // pinned at the foot.
      await expect(sheetFoot(page).getByTestId("flight-line")).toBeVisible();
      await expect(sheetFoot(page).getByTestId("share-route")).toBeVisible();

      // No letter shortcuts on this page any more: the arrows walk the
      // checkpoints and everything else has a button. `n` used to toggle
      // this drawer and now does nothing.
      await page.keyboard.press("n");
      await watchFor(page, 300);
      await expect(page).toHaveURL(/[?&]view=full/);

      const grabber = page.getByTestId("sidebar-trigger-button");
      // Down a size at a tap: half, the address dropping the parameter, the
      // route's line and its chips' Share in sight; then the pill, its one
      // line; back all the way up. The side panel is in or out, half and all
      // the way up one box there: a tap puts it away (sheet/grabberSizes).
      const side = page.viewportSize()!.width >= 660;
      if (!side) {
        await grabber.click();
        await expect(drawer).toHaveAttribute("data-panel", "half");
        await expect(page).not.toHaveURL(/[?&]view=full/);
        await expect(drawer.getByTestId("route-summary")).toBeVisible();
        await expect(sheetFoot(page).getByTestId("share-route")).toBeVisible();
      }
      await grabber.click();
      await expectDrawerClosed(page);
      await expect(page).not.toHaveURL(/[?&]view=full/);
      await expect(sheetFoot(page).getByTestId("flight-line")).toBeVisible();

      await grabberTo(page, "full");
      await expect(page).toHaveURL(/[?&]view=full/);
      await expect(sheetFoot(page).getByTestId("flight-line")).toBeVisible();
    },
  );
});

// A tap on the grabber steps the three sizes up from the pill and back
// down again, as the October 11 panel the owner picked back did.
test(
  "plan page: the panel's grabber cycles it up and back down, a tap on the map beside it leaves it out, and Escape lowers it",
  { tag: "@layout" },
  async ({ page }) => {
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    const viewport = page.viewportSize();
    if (!viewport) throw new Error("no viewport configured");
    const grabber = page.getByTestId("sidebar-trigger-button");
    const panel = sideDrawer(page);
    const size = () => panel.getAttribute("data-panel");
    // The side panel in and out at each tap, never all the way up, the same
    // box as half there, where a tap moved nothing (the owner's Mac,
    // 2026-11-18; sheet/grabberSizes).
    const side = viewport.width >= 660;
    if (side)
      for (let tap = 0; tap < 3; tap++) {
        const was = await size();
        await grabber.click();
        await expect.poll(size).toBe(was === "peek" ? "half" : "peek");
      }
    else
      for (const height of ["half", "full", "half", "peek"]) {
        await grabber.click();
        await expect.poll(size).toBe(height);
      }
    await grabberTo(page, "full");
    await grabber.click();
    await expect.poll(size).toBe(side ? "peek" : "half");
    await grabberTo(page, "full");
    await expectDrawerOpen(page);
    // Not modal: the map beside the card stays live, and a click there is
    // the map's. (On a phone the sheet all the way up leaves no map
    // beside it.)
    // Somewhere on the chart with nothing on it (tapTheChart): a fixed
    // point beside the card could land on a field's mark, whose card opening
    // lowered the panel (CI, 2026-10-28, three tries of three).
    if (viewport.width >= 660) {
      await tapTheChart(page);
      await expectDrawerOpen(page);
    }
    await closeSidebarWithTheStockKey(page);
    await expectDrawerClosed(page);
  },
);
