import { test, expect, type Page } from "./test";
import { settle, sideDrawer, sheetFoot, frontSheet, grabberTo } from "./helpers";
import { steady } from "./pacing";
// The planner's answers from recordings (e2e/recorded), not the stack's: C81 to KDLH's plan and Brief, the nearest airports.
test.beforeEach(async ({ planner }) => {
  await planner.briefed();
  await planner.nearest();
});

// About motion: the page's transitions and animations as a pilot sees them (test.ts).
test.use({ motion: true });

/**
 * A phone's sheet going from the pill to half way and back keeps what it
 * shows where it was, frame by frame: the tabs in their one place under
 * the grabber (the sheet is one shape at every size since the rewrite of
 * 2026-11-04); and with a route, from half all the way up and back (on a
 * phone the pill is one row, the figures shown from half: the fixed snap
 * points, 2026-11-11), the figures at the sheet's visible foot the whole
 * way, where they were once out of sight under it from the turn until the
 * sheet was most of the way up (2026-10-15).
 */

type Frame = { height: number; bar: { top: number } | null; figures: { top: number; bottom: number } | null };

/** Each frame of the sheet's move after `move`: its height, and where its
 *  tabs' row and the route's figures are from its top. Recorded from
 *  before the move until the sheet is at rest at `to`, however long the
 *  move takes to start: a fixed 1.2 s window, under a loaded runner's
 *  slow key press, could close before the sheet moved, its first and last
 *  frames one height. */
async function frames(page: Page, move: () => Promise<void>, to: string): Promise<Frame[]> {
  await page.evaluate(() => {
    const w = window as unknown as { __frames: Frame[]; __stop: boolean };
    w.__frames = [];
    w.__stop = false;
    const tick = () => {
      // The sheet as it shows on the screen: on a phone it is laid out as
      // tall as the larger end and moved by a translate (MapPanel), what
      // is past the screen's edge out of sight.
      const sheet = document.querySelector<HTMLElement>("[data-slot=map-panel]")!;
      const box = sheet.getBoundingClientRect();
      const foot = Math.min(box.bottom, window.innerHeight);
      const panel = { top: box.top, height: foot - box.top };
      const at = (selector: string) => {
        // On a phone the figures are in the foot bar drawn beside the sheet's popup.
        const r = document.querySelector(`[data-slot=map-panel] ${selector}, [data-foot-bar] ${selector}`)?.getBoundingClientRect();
        return r && r.height > 0 ? { top: r.top - panel.top, bottom: r.bottom - panel.top } : null;
      };
      w.__frames.push({ height: panel.height, bar: at("[role=search]"), figures: at("[data-testid=flight-line]") });
      if (!w.__stop) requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  });
  await move();
  await expect(frontSheet(page)).toHaveAttribute("data-panel", to);
  // At rest: its height the same over two reads.
  await steady(() => page.evaluate(() => document.querySelector("[data-slot=map-panel]")!.getBoundingClientRect().top));
  return page.evaluate(() => {
    const w = window as unknown as { __frames: Frame[]; __stop: boolean };
    w.__stop = true;
    return w.__frames;
  });
}

async function step(page: Page, key: "ArrowUp" | "ArrowDown") {
  await page.getByTestId("sidebar-trigger-button").focus();
  await page.keyboard.press(key);
}

test("on a phone the tabs move with the sheet from the pill to half way and back, not at the turn", async ({ page }) => {
  test.skip((page.viewportSize()?.width ?? 0) >= 660, "a phone's sheet");
  await page.goto("/app/plan");
  await settle(page);
  await expect(frontSheet(page)).toHaveAttribute("data-panel", "peek");
  for (const key of ["ArrowUp", "ArrowDown"] as const) {
    const seen = await frames(page, () => step(page, key), key === "ArrowUp" ? "half" : "peek");
    const first = seen[0]!,
      last = seen[seen.length - 1]!;
    expect(first.bar).not.toBeNull();
    expect(last.bar).not.toBeNull();
    // Part of the way between the two sizes, part of the way between the
    // tabs' two places: they come down under the grabber as the sheet
    // comes up, and go back up as it comes down.
    for (const f of seen) {
      if (!f.bar) continue;
      const way = Math.min(1, Math.max(0, (f.height - first.height) / (last.height - first.height)));
      const expected = first.bar!.top + (last.bar!.top - first.bar!.top) * way;
      expect(Math.abs(f.bar.top - expected), `the tabs at ${f.bar.top} in a sheet ${f.height} tall`).toBeLessThan(3);
    }
  }
});

test("on a phone a route's figures stay in sight at the sheet's foot from half all the way up and back", async ({ page }) => {
  test.skip((page.viewportSize()?.width ?? 0) >= 660, "a phone's sheet");
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await expect(frontSheet(page)).toHaveAttribute("data-panel", "peek");
  // At the pill the figures are the pill, in the route's row's place (the
  // owner, 2026-11-11, the canvas's b; sheet-page-toggle.spec), and from half on.
  await expect(sheetFoot(page).getByTestId("flight-line")).toBeVisible();
  await expect(sideDrawer(page).getByTestId("route-summary").or(sideDrawer(page).getByTestId("route-box")).first()).toBeHidden();
  await grabberTo(page, "half");
  await expect(sheetFoot(page).getByTestId("flight-line")).toBeVisible();
  for (const key of ["ArrowUp", "ArrowDown"] as const) {
    const seen = await frames(page, () => step(page, key), key === "ArrowUp" ? "full" : "half");
    for (const f of seen) {
      expect(f.figures, `the figures in a sheet ${f.height} tall`).not.toBeNull();
      expect(f.figures!.top, `the figures in a sheet ${f.height} tall`).toBeGreaterThanOrEqual(-1);
      expect(f.figures!.bottom, `the figures in a sheet ${f.height} tall`).toBeLessThanOrEqual(f.height + 1);
    }
  }
});
