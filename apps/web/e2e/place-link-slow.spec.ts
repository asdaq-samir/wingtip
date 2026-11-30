import { test, expect } from "./test";
import { noTips } from "./helpers";
import { slow } from "./sheetHelpers";
import { pickAirplane } from "./startState";
import { heldAnswer } from "./pacing";
import { fields } from "./fixtures/plannerFields";
// The planner's answers from recordings (e2e/recorded), not the stack's: the KRST card.
test.beforeEach(({ planner }) => fields(planner, "KRST"));

/**
 * A shared airport link on a slow phone draws the place's card, never the
 * page's "Part of the app did not load": the re-audit of 2026-11-22 found
 * /app/plan?place=KRST, with an airplane picked and the CPU four times
 * slower, asking the engine's N-number rule (n_number, by tailOf) before
 * its .wasm was there, 2 runs of 2. The airplane's parts now read it once
 * the engine is in (useTailOf), and the search's strips wait behind their
 * gate. The .wasm is held back here until the page is drawn without it,
 * the chart on the map (ChartGl) and the card's place saying it is
 * working out (Waits: the card's figures are the engine's, so it waits
 * for the .wasm in its place), so the planner's answers always come
 * first, as they did on the audit's run, and every error the page throws
 * is kept to be shown.
 */
test.use({ serviceWorkers: "block" });

test("a place link draws its card while the engine is still loading", async ({ page }, info) => {
  test.skip(info.project.name !== "mobile", "a phone's size and speed, as the re-audit found it");
  await pickAirplane(page);
  await page.addInitScript(noTips);
  const thrown: string[] = [];
  page.on("pageerror", (e) => thrown.push(String(e)));
  // The engine held back each run until the page is drawn without it. Only
  // the .wasm itself: on the dev server its `?import&url` module is the
  // entry's own import, and holding it held the whole page.
  let engine = heldAnswer();
  await page.route(
    (url) => url.pathname.endsWith(".wasm") && !url.searchParams.has("import"),
    async (route) => {
      await engine.until;
      await route.continue();
    },
  );
  const cdp = await page.context().newCDPSession(page);
  await cdp.send("Emulation.setCPUThrottlingRate", { rate: 4 });
  for (let run = 0; run < 3; run++) {
    engine = heldAnswer();
    await page.goto("/app/plan?place=KRST");
    await expect(page.getByTestId("gl-map")).toHaveAttribute("data-chart-brightness", /chart/, { timeout: slow(30_000) });
    await expect(page.getByRole("status").filter({ hasText: "Working out" }).first()).toBeVisible();
    engine.release();
    await expect(page.getByTestId("place-card").first()).toBeVisible({ timeout: slow(30_000) });
    await expect(page.getByTestId("fly-here").first()).toBeVisible({ timeout: slow(30_000) });
    await expect(page.getByText(/did not load/i)).toHaveCount(0);
  }
  expect(thrown.filter((e) => /not loaded yet/.test(e))).toEqual([]);
});
