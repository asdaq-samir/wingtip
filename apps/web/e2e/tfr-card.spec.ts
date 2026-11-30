import { test, expect, type Page } from "./test";
import { drawn, mapStill, settle, settled, sideDrawer, slow } from "./helpers";
import { setMap3d } from "./mapCard";
import { extrasOn } from "./extras";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());
// The parked features it exercises, on (Settings' Extras, src/lib/extras).
test.beforeEach(({ page }) => extrasOn(page, "threeD"));

// A route's handler still running as the test ends found the page closed
// and failed the test (devconsole.spec): taken off, errors let go.
test.afterEach(async ({ page }) => {
  await page.unrouteAll({ behavior: "ignoreErrors" });
});

/** One security TFR over the whole country, so a tap anywhere on the
 *  chart's open ground is inside it; into next year, as 6/4116 runs. */
async function stubTfr(page: Page) {
  await page.route(
    (url) => url.pathname.endsWith("/tfrs"),
    (route) =>
      route.fulfill({
        json: {
          tfrs: [
            {
              notam_id: "6/4116",
              title: "GRAND FORKS, ND",
              kind: "Security",
              effective: "2026-11-01T07:00:00Z",
              expires: "2027-03-14T06:59:00Z",
              rule: "special security instructions (99.7)",
              purpose: null,
              floor_ft: 0,
              floor_ref: "MSL",
              ceiling_ft: 18000,
              ceiling_ref: "MSL",
              geometry: {
                type: "MultiPolygon",
                coordinates: [
                  [
                    [
                      [-130, 20],
                      [-60, 20],
                      [-60, 55],
                      [-130, 55],
                      [-130, 20],
                    ],
                  ],
                ],
              },
            },
          ],
        },
      }),
  );
}

/**
 * A TFR's card, opened by a tap inside it on the chart (TfrGl, TfrCard).
 * The owner's iPhone, 2026-11-14, TFR 6/4116 near Grand Forks: a red
 * badge before its name pushed the name off the line's centre, its rule
 * read "special security instructions (99.7)" in grey under the rows, and
 * its times "Sun 1 Nov 01:00 – Sun 14 Mar 00:59" had no zone and no year.
 */
test(
  "a TFR's card has every card's head, its rule as the regulation and its times with their zone and year",
  { tag: "@layout" },
  async ({ page }) => {
    await stubTfr(page);
    await page.goto("/app/plan");
    await settle(page);
    await settled(sideDrawer(page));
    await mapStill(page);
    // The TFR drawn before the tap: its list answers after the map settles,
    // and a tap on bare chart before it opened no card (PR #591's run, passed
    // on its retry).
    await expect.poll(async () => (await drawn(page, "tfr-picked")).some((t) => t.id === "6/4116"), { timeout: slow(10000) }).toBe(true);
    // Open chart above the sheet, clear of the map's buttons at its sides.
    const map = (await page.getByTestId("gl-map").first().boundingBox())!;
    await page.mouse.click(map.x + map.width * 0.4, map.y + Math.min(map.height * 0.25, 200));

    const card = page.getByTestId("tfr-card");
    await expect(card).toBeVisible();
    // Opened by its address, as its link opens it, its edge lit in the
    // selection's yellow while its card is up (the owner, 2026-11-18).
    expect(new URL(page.url()).searchParams.get("tfr")).toBe("6/4116");
    await expect
      .poll(async () => (await drawn(page, "tfr-picked")).some((t) => t.id === "6/4116" && t.picked), { timeout: slow(10000) })
      .toBe(true);
    const head = page.locator("[data-sheet-head]").filter({ visible: true }).last();
    // Its NOTAM number the name, centred across the card, what it is under it
    // (the owner, 2026-11-18), Share at the start, ✕ at the end, and no badge
    // before the name.
    const name = head.getByRole("heading", { name: "6/4116" });
    await expect(head.getByTestId("card-sub")).toContainText("TFR");
    const [box, named] = await Promise.all([head.boundingBox(), name.boundingBox()]);
    expect(Math.abs(named!.x + named!.width / 2 - (box!.x + box!.width / 2)), "centred").toBeLessThan(2);
    await expect(head.locator("[data-slot=head-start]").getByTestId("card-share")).toBeVisible();
    await expect(head.locator("[data-slot=head-end] button")).toHaveCount(1);
    await expect(head.locator("svg.lucide-ban")).toHaveCount(0);
    // In force now: "Active", a badge beside its kind under the name.
    await expect(head.getByTestId("status-active")).toHaveText("Active");

    // The rule in words with its section, a row like the rest (14 CFR 99.7).
    await expect(card.getByTestId("tfr-purpose")).toHaveText("Special security instructions, 14 CFR 99.7");
    // Each end with its zone and UTC beside it, and the year, as it ends next year.
    const times = card.getByTestId("tfr-times");
    await expect(times).toContainText("(0700Z)");
    await expect(times).toContainText("(0659Z)");
    await expect(times).toContainText("2027");
  },
);

// Every card reached by a link (the owner's rule): its Share sends
// /app/plan?tfr=6/4116, which opens the same card.
test("a TFR's link opens its card, and its Share sends that link", async ({ page }) => {
  await stubTfr(page);
  await page.goto("/app/plan?tfr=6%2F4116");
  const card = page.getByTestId("tfr-card");
  await expect(card).toBeVisible({ timeout: slow(15000) });
  await expect(page.locator("[data-sheet-head]").filter({ visible: true }).last().getByRole("heading")).toHaveText("6/4116");
  // Shared where the browser can, copied where not: what it would send.
  await page.evaluate(() => {
    (window as unknown as { sent: unknown[] }).sent = [];
    navigator.share = (data?: ShareData) => {
      (window as unknown as { sent: unknown[] }).sent.push(data);
      return Promise.resolve();
    };
  });
  await page.getByTestId("card-share").filter({ visible: true }).click();
  const sent = await page.evaluate(() => (window as unknown as { sent: { url: string }[] }).sent);
  expect(new URL(sent[0]!.url).search).toBe("?tfr=6%2F4116");
  // Its ✕ takes the link's key off.
  await page.getByTestId("sheet-card-close").filter({ visible: true }).click();
  await expect(card).toBeHidden();
  expect(new URL(page.url()).searchParams.get("tfr")).toBeNull();
});

// In 3D the TFR stands as a volume (AirspaceVolumesGl), and a tap on it
// opens its card the way a tap in 2D does: by its address, so the two act
// alike and the card has its link.
test("in 3D a tap on a TFR's volume opens its card by its address", { tag: "@layout" }, async ({ page }) => {
  await stubTfr(page);
  await setMap3d(page, true);
  await page.goto("/app/plan");
  await settle(page);
  await settled(sideDrawer(page));
  const gl = page.getByTestId("gl-map").first();
  await expect(gl).toHaveAttribute("data-terrain", "3d", { timeout: slow(20_000) });
  await expect.poll(async () => Number((await gl.getAttribute("data-tfr3d")) ?? 0), { timeout: slow(60_000) }).toBeGreaterThan(0);
  await mapStill(page);
  const map = (await gl.boundingBox())!;
  // Inside the stub's box, which stands over most of the country in the
  // view, its top a quarter of the way down the screen: two fifths down,
  // over the country's middle the map opened on (data-offset), is on it,
  // clear of the fields' marks. Not the window's two fifths across: on a
  // desktop the view stands right of the side panel, and there the box's
  // near edge leans in past it.
  const [middle = 0] = ((await gl.getAttribute("data-offset")) ?? "").split(",").map(Number);
  await page.mouse.click(map.x + middle, map.y + map.height * 0.4);

  await expect(page.getByTestId("tfr-card")).toBeVisible();
  expect(new URL(page.url()).searchParams.get("tfr")).toBe("6/4116");
});
