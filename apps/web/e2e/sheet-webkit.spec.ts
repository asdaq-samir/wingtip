import { test, expect, type Page } from "./test";
import { consolePage, grabberTo, openConsole, settled, sideDrawer, slow, withFoot } from "./helpers";
import { go, pick } from "./cardEntries";
import { extrasOn } from "./extras";

// About motion: the page's transitions and animations as a pilot sees them (test.ts).
test.use({ motion: true });
// The parked features it exercises, on (Settings' Extras, src/lib/extras).
test.beforeEach(({ page }) => extrasOn(page, "atcCopilot", "threeD"));

/**
 * The phone's sheet in Safari's engine (the webkit-phone project, an
 * iPhone's size and touch), where the owner's iPhone found every sheet bug
 * of 2026-11-10/11 that Chromium did not: the list showing through the head
 * band, a sliver of it over the sheet's top, the airport card's pinned head
 * and tabs part way down the sheet, a card at the pill drawn empty. The
 * sheet's head is sticky in its one scroller now (SheetParts), nothing of
 * it measured, and a card is the stock Drawer's nested drawer over the
 * sheet with a scroller of its own (CardStack); this holds where the
 * browser puts them. One @smoke, run after
 * merge on main's push (tier 2: it needs the whole stack, docs/CI.md).
 */

const panel = (page: Page) => sideDrawer(page);
const top = async (page: Page) => (await panel(page).boundingBox())!.y;

/** What is drawn at (x, y): its test id and whether it is in the sheet's head band. */
const at = (page: Page, x: number, y: number) =>
  page.evaluate(
    ([px, py]) => {
      const hit = document.elementFromPoint(px, py);
      return {
        // The grabber takes a finger a little over the sheet's top
        // (SheetGrabber's 44-point hit area): its, not the sheet's drawing.
        inPanel: !!hit?.closest('[data-slot="map-panel"]') && !hit?.closest('[data-testid="sidebar-trigger-button"]'),
        inBand: !!hit?.closest("[data-head-band]"),
        inBody: !!hit?.closest("[data-panel-body]"),
        inHead: !!hit?.closest("[data-sheet-head]"),
      };
    },
    [x, y] as const,
  );

test(
  "the sheet in WebKit: its heads pinned, nothing over or through them, the radio and the map's buttons on its top, Settings at the pill",
  { tag: ["@smoke", "@layout"] },
  async ({ page }) => {
    // The home list, all the way up and scrolled: nothing of it above the
    // sheet's top, and the head band its own all across (frosted over the list).
    await go(page, "/app/plan");
    await grabberTo(page, "full");
    await settled(panel(page));
    // Search's page, the one up with no route: each of the sheet's two pages
    // (SheetPage) has its own scroller and head band.
    const search = panel(page).locator('[data-sheet-page="0"]');
    const scroller = search.locator("[data-sheet-scroll]").first();
    await scroller.evaluate((el) => el.scrollTo({ top: 240 }));
    const band = (await search.locator("[data-head-band]").boundingBox())!;
    const width = page.viewportSize()!.width;
    for (const x of [20, width / 2, width - 20]) {
      expect((await at(page, x, (await top(page)) - 3)).inPanel, `nothing of the sheet over its top at x ${x}`).toBe(false);
      for (let y = band.y + 2; y < band.y + band.height - 1; y += 10)
        expect((await at(page, x, y)).inBody, `the list drawn through the head band at ${x},${Math.round(y)}`).toBe(false);
    }

    // The 3D's circle rides the sheet's top, 24 over it at the left (the
    // account button is in the search's row since the owner's 2026-11-20,
    // not over the map), and the map's buttons the same at the right with
    // the radio's over them (the owner, 2026-11-11: "just above the search
    // bar on the right"), at half and at the pill, clear of each other,
    // each tap landing on its own, the account button's in the sheet too.
    const left = page.getByTestId("map-3d-button").locator("..");
    const controls = page.locator("[data-map-controls]");
    const over = async (part: typeof left) => {
      const b = (await part.boundingBox())!;
      return Math.round((await top(page)) - b.y - b.height);
    };
    for (const size of ["half", "peek"] as const) {
      await grabberTo(page, size);
      await settled(panel(page));
      await expect.poll(() => over(left), { timeout: slow(5_000) }).toBe(24);
      await expect.poll(() => over(controls), { timeout: slow(5_000) }).toBe(24);
      const [m, c] = [(await left.boundingBox())!, (await controls.boundingBox())!];
      expect(m.x + m.width, "the 3D's circle clear of the map's buttons").toBeLessThan(c.x);
      expect(width - (c.x + c.width), "the map's buttons at the right edge").toBeLessThan(20);
      await expect(page.locator("[data-map-food]").getByTestId("account-button")).toHaveCount(0);
      const account = panel(page).getByRole("search").getByTestId("account-button");
      for (const id of ["map-settings-button", "my-position-button", "radio-button", "map-3d-button", "account-button"]) {
        const b = (await (
          id === "account-button" ? account : id === "map-3d-button" ? page.getByTestId(id) : controls.getByTestId(id)
        ).boundingBox())!;
        const hit = await page.evaluate(
          ([x, y]) => document.elementFromPoint(x, y)?.closest("[data-testid]")?.getAttribute("data-testid"),
          [b.x + b.width / 2, b.y + b.height / 2] as const,
        );
        expect(hit, `${id} takes its own tap`).toBe(id);
      }
    }

    // The airport card, a nested drawer of its own over the sheet: its
    // pinned head at its own scroller's top, and its tabs a bar floating at
    // its foot (CardTabBar; the owner, 2026-11-14, from Maps' place card),
    // whole and in the same place with the page at its end and at its top.
    await pick(page, "duluth", "airport");
    const card = page.getByTestId("place-card");
    await expect(card).toBeVisible({ timeout: slow(20_000) });
    await expect(panel(page)).toHaveAttribute("data-nested-drawer-open", "");
    await grabberTo(page, "full");
    await settled(panel(page));
    const cardScroller = page.locator("[data-sheet-card]").filter({ has: card }).locator("[data-sheet-scroll]");
    const head = card.getByTestId("card-head-pinned");
    const bar = withFoot(card).getByRole("tablist");
    for (const end of [true, false]) {
      await cardScroller.evaluate((el, toEnd) => el.scrollTo({ top: toEnd ? el.scrollHeight : 0 }), end);
      // Polled: the head and the bar, until the scroll has settled.
      await expect(async () => {
        const [h, s, b] = [(await head.boundingBox())!, (await cardScroller.boundingBox())!, (await bar.boundingBox())!];
        expect(Math.abs(h.y - s.y), "the pinned head at the sheet's content top").toBeLessThanOrEqual(2);
        const under = s.y + s.height - (b.y + b.height);
        expect(under, "the tabs' bar at the card's foot, none of it under the foot").toBeGreaterThanOrEqual(0);
        expect(under, "the tabs' bar at the card's foot, its own margin over it").toBeLessThanOrEqual(40);
      }).toPass({ timeout: slow(5_000) });
      await expect(bar).toBeInViewport({ ratio: 1 });
    }

    // At the pill the card is its title row: its name and ✕ in the pill's room.
    await grabberTo(page, "peek");
    await settled(panel(page));
    const close = page.getByTestId("place-close").filter({ visible: true }).first();
    await expect(close).toBeInViewport();
    const c = (await close.boundingBox())!;
    expect((await at(page, c.x + c.width / 2, c.y + c.height / 2)).inHead).toBe(true);

    // You: at the pill its title and ✕; Help & About's three links; no
    // credits row on the map; Status with the FAA data's cycles.
    await go(page, "/app/plan");
    await openConsole(page);
    await grabberTo(page, "peek");
    await settled(panel(page));
    const consoleClose = page.getByTestId("console-close");
    await expect(consoleClose).toBeInViewport();
    const k = (await consoleClose.boundingBox())!;
    expect((await at(page, k.x + k.width / 2, k.y + k.height / 2)).inHead).toBe(true);
    await grabberTo(page, "full");
    // Help & About, Settings' row (the owner's option A, 2026-11-13): the legal links at its foot.
    await page.getByTestId("settings-row").click();
    await page.getByTestId("help-row").click();
    const foot = page.getByTestId("settings-foot");
    await foot.scrollIntoViewIfNeeded();
    await expect(foot.locator("button, a")).toHaveText(["Privacy", "Terms", "Legal"]);
    await expect(page.locator(".maplibregl-ctrl-attrib")).toHaveCount(0);
    await consolePage(page.getByTestId("console-sheet"), "Status");
    await expect(page.getByTestId("status-data-cycle").first()).toBeVisible({ timeout: slow(15_000) });
  },
);
