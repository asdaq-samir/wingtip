import { test, expect } from "@playwright/test";
import { settle, settled, slow, frontSheet, withFoot } from "./helpers";
import { card, noPhotos, toCharts, withDiagram, withChartPages } from "./airportDiagram";

// A route's handler still running as the test ends -- the Recents and
// Saved planned ahead at idle ask the planner then -- found the page
// closed and failed the test (navlog-fit.spec, CI, 2026-10-28): the
// handlers taken off, their errors let go, as each test ends.
test.afterEach(async ({ page }) => {
  await page.unrouteAll({ behavior: "ignoreErrors" });
});

/**
 * An airport's diagram in its card, a row as the Chart Supplement's is
 * (PublicationRows), a tap away from full screen to pinch in on
 * (ChartViewer) -- the FAA's PDF drawn in the app where the picture
 * cannot be had, and the card's own sketch of the runways where the FAA
 * publishes none. Every other chart and the Chart Supplement show in the
 * app too, nothing leading out of it. The card and the pictures are
 * stubbed: the FAA's publications are not the suite's to depend on.
 */

test("an airport's card has its diagram as a row, and a tap shows it full screen, in the app", { tag: "@layout" }, async ({ page }) => {
  await withDiagram(page, "drawn");
  await page.goto("/app/plan?place=KDLH");
  await settle(page);
  // On the Charts tab, the card's last.
  await toCharts(page);
  // A row, as the Chart Supplement's is, not the sheet itself in the tab.
  const row = card(page).getByTestId("airport-diagram");
  await row.scrollIntoViewIfNeeded();
  await expect(row).toHaveText(/^Airport Diagram/);
  await expect(card(page).getByTestId("chart-supplement")).toBeVisible();
  await expect(card(page).locator("img[src*='/airport-diagram/2610/KDLH.png']")).toHaveCount(0);

  await row.click();
  const viewer = page.getByTestId("airport-diagram-viewer");
  await expect(viewer).toBeVisible();
  await expect(viewer.getByRole("heading", { name: "KDLH airport diagram" })).toBeVisible();
  // Nothing in it leads out of the app.
  await expect(viewer.locator("a[href^='http']")).toHaveCount(0);
  // The whole sheet in sight, inside the screen.
  const sheet = viewer.locator("[data-pages]");
  await expect(sheet).toBeVisible();
  const box = (await sheet.boundingBox())!;
  const screen = page.viewportSize()!;
  expect(box.x).toBeGreaterThanOrEqual(-1);
  expect(box.x + box.width).toBeLessThanOrEqual(screen.width + 1);
  expect(box.y + box.height).toBeLessThanOrEqual(screen.height + 1);

  await viewer.getByTestId("airport-diagram-close").click();
  await expect(viewer).toHaveCount(0);
  await expect(card(page)).toBeVisible();
});

// unique: the card's pictures, their order and the diagram's crop, where place-tabs.spec's walk to the same card reads its Weather tab.
test(
  "the card's runways are a page of its pictures under its title and actions, the FAA's diagram cropped to them, its elevation in its details",
  { tag: "@layout" },
  async ({ page }) => {
    await withDiagram(page, "drawn");
    await withChartPages(page);
    await noPhotos(page);
    await page.goto("/app/plan?place=KDLH");
    await settle(page);
    // Half way, as every card opens; no picture over its top, its pictures
    // lower in it (the owner, 2026-11-09).
    await expect(frontSheet(page)).toHaveAttribute("data-panel", "half");
    const sketch = card(page).getByTestId("place-runway-sketch");
    // KDLH's runways, named for a screen reader.
    await expect(sketch).toHaveAttribute("aria-label", /^KDLH runways .*09\/27.*, north up\./, { timeout: slow(15000) });
    // The ident at the top, and no line under it for a public field
    // (places.spec has the distance, in the Details).
    await expect(card(page).getByTestId("place-name")).toHaveText("KDLH");
    await expect(card(page).getByTestId("place-line")).toHaveCount(0);
    await expect(sketch.getByTestId("place-diagram-runways")).toHaveAttribute(
      "src",
      "/api/planner/airport-diagram/2610/runways/KDLH.png?v=2",
    );
    await expect(card(page).getByTestId("place-fact-elevation")).toContainText(/^Elev\.[\d,]+ ft$/);
    // The title, then the actions, then the pictures lower in the card.
    const [name, call, pictures] = await Promise.all(
      [card(page).getByTestId("place-name"), card(page).getByTestId("place-call"), card(page).getByTestId("place-pictures")].map(
        async (l) => (await l.boundingBox())!,
      ),
    );
    expect(name.y).toBeLessThan(call.y);
    expect(call.y).toBeLessThan(pictures.y);
    // A click on the runways' page opens its lightbox.
    await card(page).getByTestId("place-diagram-open").click();
    await expect(page.getByTestId("airport-diagram-viewer").getByRole("heading", { name: "KDLH airport diagram" })).toBeVisible();
  },
);

test(
  "where the photos cannot be had, their place is kept saying why, and the runways keep their width",
  { tag: "@layout" },
  async ({ page }) => {
    // The planner's photos failing (not its 404, a field with none): the
    // aerial's tile stays, still, and the runways do not grow to the card's
    // width as its skeleton goes (round 7's W5).
    await withDiagram(page, "drawn");
    await page.route(
      (url) => /\/api\/planner\/airport\/[^/]+\/photos$/.test(url.pathname),
      (route) => route.fulfill({ status: 503, json: { detail: "Unavailable" } }),
    );
    await page.goto("/app/plan?place=KDLH");
    await settle(page);
    const pages = card(page).getByTestId("place-pictures").locator('[data-slot="carousel-item"]');
    await expect(pages.nth(0).getByTestId("place-aerial-unhad")).toHaveText("Photos could not be fetched", { timeout: slow(30000) });
    await expect(pages).toHaveCount(2);
    const [strip, runways] = await Promise.all(
      [card(page).getByTestId("place-pictures"), pages.nth(1)].map(async (l) => (await l.boundingBox())!),
    );
    expect(runways.width).toBeLessThan(strip.width * 0.8);
  },
);

test("where the diagram's picture cannot be had, the card links the FAA's PDF", { tag: "@layout" }, async ({ page }) => {
  await withDiagram(page, "missing");
  await page.goto("/app/plan?place=KDLH");
  await settle(page);
  // Info's pictures, first on it (T4): the card's own sketch of the runways where the crop is not had.
  await expect(card(page).getByTestId("runway-sketch")).toBeVisible();
  await expect(card(page).getByTestId("place-diagram-runways")).toHaveCount(0);
  // On the Charts tab, the card's last.
  await toCharts(page);
  // A row that draws the FAA's PDF in the app instead, not a link out.
  const row = card(page).getByTestId("airport-diagram");
  await expect(row).not.toHaveAttribute("href", /.*/);
  await withChartPages(page);
  await row.click();
  await expect(page.getByTestId("airport-diagram-viewer").locator("[data-pages]")).toHaveAttribute("data-pages", "2");
});

test(
  "where the picture cannot be had and the FAA gives no PDF, the row says the diagram could not be loaded",
  { tag: "@layout" },
  async ({ page }) => {
    await withDiagram(page, "missing", false);
    await page.goto("/app/plan?place=KDLH");
    await settle(page);
    await toCharts(page);
    const row = card(page).getByTestId("airport-diagram");
    await row.scrollIntoViewIfNeeded();
    await row.click();
    await expect(row).toContainText("The airport diagram could not be fetched.");
    await expect(page.getByTestId("airport-diagram-viewer")).toHaveCount(0);
  },
);

/** The planner's pages for any FAA chart asked for: two, as a region's
 *  booklet gives a field's, each a sheet. */
test(
  "the Charts tab's charts and the Chart Supplement open in the app, the field's own pages of a booklet",
  { tag: "@layout" },
  async ({ page }) => {
    await page.route(
      (url) => url.pathname.endsWith("/api/planner/airport/KDLH"),
      async (route) => {
        const answer = await route.fetch();
        await route.fulfill({
          response: answer,
          json: {
            ...(await answer.json()),
            chart_supplement_url: "https://aeronav.faa.gov/afd/03Sep2026/nc_161_03SEP2026.pdf",
            procedures: [{ kind: "MIN", name: "TAKEOFF MINIMUMS", url: "https://aeronav.faa.gov/d-tpp/2610/NC1TO.PDF" }],
          },
        });
      },
    );
    const asked = await withChartPages(page);
    await page.goto("/app/plan?place=KDLH");
    await settle(page);
    await toCharts(page);
    const panel = card(page).getByTestId("place-charts");
    // No link out of the app in the tab.
    await expect(panel.getByTestId("terminal-chart")).toHaveText(/Takeoff minimums/, { timeout: slow(15000) });
    await expect(panel.locator("a[href^='http']")).toHaveCount(0);

    await panel.getByTestId("terminal-chart").click();
    const viewer = page.getByTestId("airport-diagram-viewer");
    await expect(viewer.getByRole("heading", { name: "TAKEOFF MINIMUMS" })).toBeVisible();
    await expect(viewer.locator("[data-pages]")).toHaveAttribute("data-pages", "2");
    await viewer.getByTestId("airport-diagram-close").click();

    await panel.getByTestId("chart-supplement").click();
    await expect(viewer.getByRole("heading", { name: "Chart Supplement" })).toBeVisible();
    expect(asked).toEqual(["https://aeronav.faa.gov/d-tpp/2610/NC1TO.PDF", "https://aeronav.faa.gov/afd/03Sep2026/nc_161_03SEP2026.pdf"]);
  },
);

test("the card's sketch draws a runway's turf green, C81's south-west 1,000 ft of its 06/24", async ({ page }) => {
  // The planner's answer as it reads the FAA's remarks ("SW 1000 FT
  // TURF-GRVL."), whatever this stack's remarks file says.
  await page.route(
    (url) => url.pathname.endsWith("/api/planner/airport/C81"),
    async (route) => {
      const answer = await route.fetch();
      const place = await answer.json();
      for (const runway of place.runways) runway.turf = runway.ends === "06/24" ? [{ end: "06", from_ft: 0, to_ft: 1000 }] : [];
      await route.fulfill({ response: answer, json: { ...place, airport_diagram_url: null, airport_diagram_cycle: null } });
    },
  );
  await page.goto("/app/plan?place=C81");
  await settle(page);
  const turf = card(page).getByTestId("runway-sketch").locator("[data-turf]");
  await expect(turf).toHaveCount(1, { timeout: slow(15000) });
  // From 06's end, south-west of the field, a little over a quarter of
  // the runway's length.
  const [x1, y1, x2, y2] = await turf.evaluate((line) => ["x1", "y1", "x2", "y2"].map((a) => Number(line.getAttribute(a))));
  const runway = card(page).getByTestId("runway-sketch").locator("g").first().locator("line").first();
  const [ax, ay, bx, by] = await runway.evaluate((line) => ["x1", "y1", "x2", "y2"].map((a) => Number(line.getAttribute(a))));
  expect(x1).toBeCloseTo(ax, 1);
  expect(y1).toBeCloseTo(ay, 1);
  expect(Math.hypot(x2 - x1, y2 - y1) / Math.hypot(bx - ax, by - ay)).toBeCloseTo(1000 / 3573, 1);
  // The south-west end: left of and below the other.
  expect(ax).toBeLessThan(bx);
  expect(ay).toBeGreaterThan(by);
  // Each end's number just past it, at the pilot's ask: 06 beyond the
  // south-west end, 24 beyond the north-east.
  const sketch = card(page).getByTestId("runway-sketch");
  const number = async (end: string) =>
    sketch.locator(`[data-runway-end="${end}"]`).evaluate((t) => [Number(t.getAttribute("x")), Number(t.getAttribute("y"))]);
  const [x06, y06] = await number("06");
  const [x24, y24] = await number("24");
  expect(x06).toBeLessThan(ax);
  expect(y06).toBeGreaterThan(ay);
  expect(x24).toBeGreaterThan(bx);
  expect(y24).toBeLessThan(by);
  // Looked up by end, not read in order: the order they are written in
  // is the longest runway's first, which is no business of the pilot's.
  for (const end of ["06", "24", "09", "27"]) await expect(sketch.locator(`[data-runway-end="${end}"]`)).toHaveText(end);
  await expect(sketch.locator("[data-runway-end]")).toHaveCount(4);
});

test(
  "a field the FAA draws no diagram for has the row all the same, showing the card's sketch of its runways",
  { tag: "@layout" },
  async ({ page }) => {
    await page.route(
      (url) => url.pathname.endsWith("/api/planner/airport/C81"),
      async (route) => {
        const answer = await route.fetch();
        await route.fulfill({
          response: answer,
          json: { ...(await answer.json()), airport_diagram_url: null, airport_diagram_cycle: null },
        });
      },
    );
    await page.goto("/app/plan?place=C81");
    await settle(page);
    await toCharts(page);
    const row = card(page).getByTestId("airport-diagram-sketch");
    await expect(row).toContainText("Airport Diagram");
    await expect(row).toContainText("A sketch of the runways");
    await row.click();
    const viewer = page.getByTestId("airport-sketch-viewer");
    await expect(viewer.getByRole("heading", { name: "C81 runways" })).toBeVisible();
    // Its runways drawn across the screen, not a thumbnail's box -- measured
    // once the dialog has grown in (its zoom-in from 95%): on CI's desktop
    // it measured 1,275 of 1,280 at the animation's end.
    const sketch = viewer.getByTestId("runway-sketch");
    await expect(sketch.locator("line").first()).toBeVisible();
    await settled(viewer);
    const box = (await sketch.boundingBox())!;
    expect(box.width).toBeGreaterThan(page.viewportSize()!.width - 2);
    // Marked as ours, the app's mark faint in its corner, and one line under it (the owner, 2026-11-20).
    await expect(viewer.getByTestId("airport-sketch-watermark")).toBeVisible();
    await expect(viewer).toContainText("Not an FAA diagram.");
    await viewer.getByTestId("airport-sketch-close").click();
    await expect(viewer).toHaveCount(0);
  },
);

test(
  "a tap on the card's sketch of a field the FAA draws no diagram for shows the sketch full screen",
  { tag: "@layout" },
  async ({ page }) => {
    await page.route(
      (url) => url.pathname.endsWith("/api/planner/airport/C81"),
      async (route) => {
        const answer = await route.fetch();
        await route.fulfill({
          response: answer,
          json: { ...(await answer.json()), airport_diagram_url: null, airport_diagram_cycle: null },
        });
      },
    );
    await noPhotos(page);
    await page.goto("/app/plan?place=C81");
    await settle(page);
    const thumbnail = card(page).getByTestId("place-runway-sketch");
    await expect(thumbnail).toHaveAccessibleName(/Runways sketch$/);
    await card(page).getByTestId("place-diagram-open").click();
    const viewer = page.getByTestId("airport-sketch-viewer");
    await expect(viewer.getByRole("heading", { name: "C81 runways" })).toBeVisible();
    await expect(viewer.getByTestId("runway-sketch").locator("line").first()).toBeVisible();
    // Not the Runways tab, which the tap used to open: the card still half
    // way, on its first tab.
    await expect(frontSheet(page)).toHaveAttribute("data-panel", "half");
    await expect(withFoot(card(page)).getByTestId("place-tab-runways")).not.toHaveAttribute("data-active");
    await viewer.getByTestId("airport-sketch-close").click();
    await expect(viewer).toHaveCount(0);
  },
);

test(
  "where the FAA could not give the plates, the Charts tab says so, not that the field has none",
  { tag: "@layout" },
  async ({ page }) => {
    // An outage on the d-TPP's index, the Chart Supplement's kept from the cycle before (the data-cycles audit's 13).
    await page.route(
      (url) => url.pathname.endsWith("/api/planner/airport/KDLH"),
      async (route) => {
        const answer = await route.fetch();
        const publications = { plates: { state: "unavailable", edition: null }, supplement: { state: "kept", edition: "03Sep2026" } };
        await route.fulfill({
          response: answer,
          json: { ...(await answer.json()), airport_diagram_url: null, procedures: [], publications },
        });
      },
    );
    await page.goto("/app/plan?place=KDLH");
    await settle(page);
    await toCharts(page);
    const notes = card(page).getByTestId("place-charts");
    await expect(notes.getByText("Plates couldn't be fetched from the FAA")).toBeVisible();
    await expect(notes.getByText("Chart Supplement from kept cycle 03Sep2026")).toBeVisible();
    await expect(notes.getByText("The FAA publishes no airport diagram for this field")).toHaveCount(0);
  },
);
