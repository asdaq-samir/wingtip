import { test, expect, type Locator, type Page } from "./test";
import { openPanel, sideDrawer, slow, typeRoute } from "./helpers";
import { stopsAre } from "./stopsParam";
import { heldAnswer } from "./pacing";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

/**
 * The route picker's search -- the one search, scoped to the field it
 * sets (the one card rule, 2026-11-10): Enter takes a row only when the rows answer
 * what is in the box. The lookup is held, so the box runs ahead of it
 * the way it does on a slow link -- the planner's lookup, as before the
 * phone has its own copy of the search (lib/airportIndex), which these
 * keep from it: with the copy in, the rows answer the box at once
 * (places.spec).
 */

const airport = (ident: string, name: string) => ({ ident, name, municipality: null, region: "US-MN" });

/** The route's destination changed: from its pill's menu, a tap on it
 *  opening the airport's card (RouteBox), in the route's field opened from
 *  the route's ••• (Type the Route; decision 0047). */
async function changeDestination(page: Page) {
  // The field with the route's pills: on a whole route the timeline's box
  // turned into it by its toggle (Type the route, TypeRouteButton; the
  // owner, 2026-11-22), where openRoute leaves the timeline.
  await typeRoute(page);
  await page.getByTestId("route-dest").click();
  await page.getByTestId("pill-menu-change").click();
  // Change asks for what goes in the point's place, Apple Maps' Change
  // Stop (RouteToken's changePoint, 2026-11-23): "Search for an airport in
  // place of KMSP", its ident in the field to start.
}

async function slowSearch(page: Page, heldFor: string) {
  const held = heldAnswer();
  await page.route(
    (url) => url.pathname.endsWith("/airports/index"),
    (route) => route.fulfill({ status: 503, body: "" }),
  );
  await page.route("**/airports/search?**", async (route) => {
    const q = new URL(route.request().url()).searchParams.get("q") ?? "";
    if (q.toUpperCase() === heldFor) await held.until;
    const airports =
      q.toUpperCase() === "KD"
        ? [airport("KDAA", "First KD field"), airport("KDLH", "Duluth International")]
        : q.toUpperCase().startsWith("KDLH")
          ? [airport("KDLH", "Duluth International")]
          : [];
    await route.fulfill({ status: 200, contentType: "application/json", body: JSON.stringify({ airports }) });
  });
  return held;
}

test(
  "Enter before the lookup has answered keeps what was typed, not the first row of an older answer",
  { tag: "@smoke" },
  async ({ page }) => {
    const lookup = await slowSearch(page, "KDLH");
    await page.goto("/app/plan?dep=C81&dest=KMSP");
    await openPanel(page);
    // The destination's pill, named "Destination KMSP" (RoutePill).
    const destination = page.getByTestId("route-dest");
    await changeDestination(page);
    const box = page.getByLabel("Search for an airport in place of KMSP");
    await box.fill("KD");
    await expect(page.getByRole("option", { name: /KDAA/ })).toBeVisible();

    await box.pressSequentially("LH");
    await box.press("Enter");
    // Its answer only now, after the Enter.
    lookup.release();
    await expect(destination).toHaveAccessibleName(/^Destination KDLH\b/);
  },
);

test("once the rows answer the box, Enter takes the highlighted row", async ({ page }) => {
  await slowSearch(page, "");
  await page.goto("/app/plan?dep=C81&dest=KMSP");
  await openPanel(page);
  // The destination's pill, named "Destination KMSP" (RoutePill).
  const destination = page.getByTestId("route-dest");
  await changeDestination(page);
  const box = page.getByLabel("Search for an airport in place of KMSP");
  await box.fill("KD");
  await expect(page.getByRole("option", { name: /KDAA/ })).toBeVisible();
  await expect(page.getByRole("listbox")).not.toHaveAttribute("aria-busy", "true");

  await box.press("Enter");
  await expect(destination).toHaveAccessibleName(/^Destination KDAA\b/);
});

/** How a search's row is drawn: its height, its ident's weight, its two
 *  lines' sizes and the town's grey. */
const rowLook = (row: Locator) =>
  row.evaluate((el) => {
    // Its lines of words, each a truncated block: the field's chart mark
    // at its left (ChartMark) is a block too, but a picture, not a line.
    const lines = [...el.querySelectorAll<HTMLElement>("span.block.truncate")];
    const ident = el.querySelector<HTMLElement>(".font-mono")!;
    return {
      height: Math.round(el.getBoundingClientRect().height),
      ident: getComputedStyle(ident).fontWeight,
      lines: lines.length,
      name: getComputedStyle(lines[0]!).fontSize,
      // In the grey of the surface it is on: the sheet's grey is a shade
      // darker for its glass than a menu's over the map (index.css).
      town: lines[1] ? [getComputedStyle(lines[1]).fontSize, lines[1].classList.contains("text-muted-foreground")] : null,
    };
  });

test("a stop from a route pill's Insert Before and the route's ends are picked in the one search, scoped to them", async ({
  page,
}, info) => {
  // One search field (the one card rule, 2026-11-10): a pill's Insert
  // Before asks the one search for a stop there, as Change asks it for an
  // end, where it opened a field of its own.
  test.skip(info.project.name !== "mobile", "judged as a phone");
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await openPanel(page);
  // The route box's pills are in its field (typeRoute), not the timeline.
  await typeRoute(page);
  await sideDrawer(page).getByTestId("route-dest").click();
  await page.getByTestId("pill-menu-add-before").click();
  const field = page.getByTestId("search-airports");
  await expect(field).toHaveAccessibleName("Search airports and waypoints");
  await expect(field).toBeFocused();
  await expect(sideDrawer(page).getByRole("search")).toHaveCount(1);
  await field.fill("madison");
  const typedRow = page.getByTestId("airport-result").filter({ hasText: "KMSN" }).first();
  await expect(typedRow).toBeVisible({ timeout: slow(10000) });
  const inSearch = await rowLook(typedRow);
  // Two lines, 52 tall at the least, as the search's every row.
  expect(inSearch.lines).toBe(2);
  expect(inSearch.height).toBeGreaterThanOrEqual(52);
  // Picked, it is the stop between the two.
  await typedRow.click();
  await expect(page).toHaveURL(stopsAre("KMSN"));
  await expect(page).toHaveURL(/[?&]dest=KDLH(&|$)/);

  // The airport picker asks the one search itself, scoped to it (the one card rule, 2026-11-10): one field.
  await page.goto("/app/plan?dep=C81&dest=KMSP");
  await openPanel(page);
  await changeDestination(page);
  await expect(page.getByTestId("search-airports")).toHaveAccessibleName("Search for an airport in place of KMSP");
  await expect(sideDrawer(page).getByRole("search")).toHaveCount(1);
});
