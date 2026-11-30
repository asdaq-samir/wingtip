import { test, expect, type Page, NOON } from "./test";
import { recording, type Planner } from "./fixtures/planner";
import { airportSearch, closeCard, drawn, inSheet, settle, sheetUpToType, sideDrawer, slow } from "./helpers";
import { fields, searched } from "./fixtures/plannerFields";
// The planner's answers from recordings (e2e/recorded), not the stack's: the KUGN card, the search for near C81.
test.beforeEach(async ({ planner }) => {
  await fields(planner, "KUGN");
  await searched(planner, "near C81");
});

/**
 * A search sent (the one search's "Search Nearby"), laid out as Apple Maps
 * lays out a search's results (the owner's screenshots, 2026-11-10): the
 * title row's ✕, the field keeping what was typed, the chips (stock
 * Toggles and Menus) and the Filters page they share one state with, the
 * fields in one group, each opening its card, whose close comes back to
 * the list; and the fields marked on the map, clustered, a mark opening
 * its card. The fields are the planner's Nearest, put in its answer here,
 * so where they are is known.
 */

/** Three fields round C81 as the planner's Nearest gives them (e2e/recorded/nearest/c81.json). */
const FIELDS = recording("nearest/c81.json").airports;

/** Each field's forecast at the time asked (`at`), as the planner reads it
 *  from the TAF: Waukegan IFR then, the rest VFR. */
const forecastAt = (at: number) =>
  FIELDS.map((f) => ({ ...f, forecast: { at, category: f.ident === "KUGN" ? "IFR" : "VFR", station: "KUGN", distance_nm: null } }));

async function nearestStubbed(planner: Planner, asked: (number | null)[] = []) {
  await planner.answer("/api/airports/nearest", (url) => {
    const at = url.searchParams.get("at");
    asked.push(at == null ? null : Number(at));
    return { airports: at == null ? FIELDS : forecastAt(Number(at)) };
  });
}

/** "near C81" typed and sent from its Search Nearby row. */
async function sendNear(page: Page, words = "near C81") {
  const search = await airportSearch(page);
  // Typing leaves the sheet where it is (5db1f8b10): from the pill the
  // Search Nearby row is under its edge, so it is pulled up half way.
  await sheetUpToType(page);
  await search.fill(words);
  await sideDrawer(page).getByTestId("search-do-nearby").click();
  const list = sideDrawer(page).getByTestId("search-results");
  await expect(list).toBeVisible({ timeout: slow(10_000) });
  return list;
}

test("a search sent lists the fields round the place, its chips and Filters narrow them, a row's card closes back to it, and ✕ clears it", async ({
  page,
  planner,
}) => {
  await nearestStubbed(planner);
  await page.goto("/app/plan");
  await settle(page);
  const list = await sendNear(page);
  // The field keeps what was typed, let go; Cancel beside it in the
  // account button's place, as Apple Maps' is.
  await expect(page.getByTestId("search-airports")).toHaveValue("near C81");
  await expect(page.getByTestId("search-airports")).not.toBeFocused();
  await expect(sideDrawer(page).getByTestId("one-search-cancel")).toBeVisible();
  const rows = list.getByTestId("search-result");
  await expect(rows).toHaveCount(3);
  await expect(rows.first()).toContainText("Airport · 0.1 nm");
  await expect(rows.nth(1)).toContainText("Towered");

  // A chip on, filled in the tint, narrows the list.
  const towered = list.getByTestId("chip-towered");
  await towered.click();
  await expect(towered).toHaveAttribute("aria-pressed", "true");
  await expect(rows).toHaveCount(1);
  await expect(rows.first()).toHaveAttribute("data-ident", "KUGN");

  // The Filters page, in the sheet in the list's place: its switch is the
  // chip's state; Cancel lets a change go, Apply keeps one.
  await list.getByTestId("chip-filters").click();
  const filters = sideDrawer(page).getByTestId("search-filters");
  await expect(filters).toBeVisible();
  await expect(filters.getByTestId("filter-towered")).toHaveAttribute("aria-checked", "true");
  await filters.getByTestId("filter-towered").click();
  await filters.getByTestId("filters-cancel").click();
  await expect(rows).toHaveCount(1);
  await list.getByTestId("chip-filters").click();
  await filters.getByTestId("filter-towered").click();
  await filters.getByTestId("filters-apply").click();
  await expect(rows).toHaveCount(3);

  // A row opens its card, the search put away over it; its close comes
  // back to the list, the words still in the field.
  await rows.nth(1).click();
  const card = sideDrawer(page).getByTestId("place-card");
  await expect(card.getByTestId("place-name")).toHaveText("KUGN", { timeout: slow(10_000) });
  await expect(page.getByTestId("search-airports")).toBeHidden();
  await closeCard(page, "place-close");
  await expect(card).toHaveCount(0);
  await expect(list).toBeVisible();
  await expect(page.getByTestId("search-airports")).toHaveValue("near C81");

  // Cancel: the search let go, the start again.
  await sideDrawer(page).getByTestId("one-search-cancel").click();
  await expect(list).toHaveCount(0);
  await expect(page.getByTestId("search-airports")).toHaveValue("");
  await expect(sideDrawer(page).getByTestId("sheet-page-toggle")).toBeVisible();
});

test("a search sent marks its fields on the map, and a mark opens its card", { tag: "@layout" }, async ({ page, planner }) => {
  await nearestStubbed(planner);
  await page.goto("/app/plan");
  await settle(page);
  await sendNear(page);
  // Marked once the map has fitted them and come to rest (useGlProbe).
  let mark: Record<string, unknown> | undefined;
  await expect(async () => {
    mark = (await drawn(page, "search-result-marks")).find((m) => m.ident === "KUGN");
    expect(mark).toBeTruthy();
  }).toPass({ timeout: slow(15_000) });
  const map = (await page.getByTestId("gl-map").first().boundingBox())!;
  await page.mouse.click(map.x + Number(mark!.x), map.y + Number(mark!.y));
  await expect(sideDrawer(page).getByTestId("place-card").getByTestId("place-name")).toHaveText("KUGN", { timeout: slow(10_000) });
});

test("a search's fuel, approach, surface and VFR at… filters narrow its fields, and each row says its weather and facilities", async ({
  page,
  planner,
}) => {
  const asked: (number | null)[] = [];
  await nearestStubbed(planner, asked);
  await page.goto("/app/plan");
  await settle(page);
  const list = await sendNear(page);
  const rows = list.getByTestId("search-result");
  await expect(rows).toHaveCount(3);
  // The METAR's wind and visibility, and what the field has.
  await expect(rows.first().getByTestId("search-result-weather")).toContainText("Wind 270°T 12G18 kt · 10 SM");
  await expect(rows.first().getByTestId("search-result-facts")).toContainText("Paved, Turf · Approach · 100LL");

  // Jet A from the fuel chip's menu: Waukegan alone.
  await list.getByTestId("chip-fuel").click();
  await page.getByTestId("chip-fuel-jet-a").click();
  await page.keyboard.press("Escape");
  await expect(rows).toHaveCount(1);
  await expect(rows.first()).toHaveAttribute("data-ident", "KUGN");
  await expect(list.getByTestId("chip-fuel")).toContainText("Jet A");
  await list.getByTestId("chip-fuel").click();
  await page.getByTestId("chip-fuel-jet-a").click();
  await page.keyboard.press("Escape");
  await expect(rows).toHaveCount(3);

  // An instrument approach: Galt Field has none.
  await list.getByTestId("chip-approach").click();
  await expect(rows).toHaveCount(2);
  await list.getByTestId("chip-approach").click();

  // Turf, from the Filters page's surfaces (a stock ToggleGroup): Campbell and Galt.
  await list.getByTestId("chip-filters").click();
  const filters = sideDrawer(page).getByTestId("search-filters");
  // Half way, where the search was sent: the surfaces under the sheet's
  // edge are reached by pulling it up (the card rule's 11: nothing raises it).
  const turf = filters.getByTestId("filter-surface").getByRole("button", { name: "Turf" });
  await inSheet(page, turf);
  await turf.click();
  await filters.getByTestId("filters-apply").click();
  await expect(rows).toHaveCount(2);
  await expect(rows.nth(1)).toHaveAttribute("data-ident", "10C");
  await list.getByTestId("chip-surface").click();
  await page.getByTestId("chip-surface-turf").click();
  await page.keyboard.press("Escape");
  await expect(rows).toHaveCount(3);

  // VFR at… three hours on: the planner asked for the forecast at the top
  // of that hour, Waukegan forecast IFR then and left out, each row
  // saying its category then.
  await list.getByTestId("chip-vfr-at").click();
  await page.getByTestId("chip-vfr-at-3").click();
  await expect(rows).toHaveCount(2);
  await expect(rows.first().getByTestId("search-result-weather")).toContainText(/VFR at \d\d:00/);
  const at = asked.find((t) => t != null)!;
  expect(at % 3600).toBe(0);
  expect(at * 1000).toBeGreaterThan(NOON.getTime() + 2 * 3600_000);
});
