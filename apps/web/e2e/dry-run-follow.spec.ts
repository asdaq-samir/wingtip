import { test, expect, type Page } from "./test";
import { openPanel, openProfile, pressDryRunStart, settle, sideDrawer, slow } from "./helpers";
import { pickAirplane } from "./startState";
import { expectDrawnOnce, installFrameRecorder } from "./drawnOnce";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

// About motion: the page's transitions and animations as a pilot sees them (test.ts).
test.use({ motion: true });
test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

/**
 * The dry run's map follows its airplane as one move, not a start and a
 * stop at every fix (lib/map/gl/camera's follow).
 */

type Move = { t: number; call: string; duration: number | null; linear: boolean; room: boolean };

/** Every move the app asks of the map, as MapLibre is called (the maps on
 *  window.__wingtipMaps in a browser a test drives, useGlProbe): when, which
 *  call, its time, whether its easing is linear, and whether it is the
 *  sheet's room alone (a padding with no centre). */
async function recordMoves(page: Page) {
  await page.addInitScript(() => {
    const w = window as unknown as { __wingtipMaps?: Record<string, (...a: unknown[]) => unknown>[]; __moves: unknown[] };
    w.__moves = [];
    const wrap = (m: Record<string, (...a: unknown[]) => unknown>) => {
      for (const call of ["easeTo", "flyTo", "jumpTo", "fitBounds"]) {
        const orig = m[call]!;
        m[call] = function (this: unknown, ...a: unknown[]) {
          const o = (a[call === "fitBounds" ? 1 : 0] ?? {}) as {
            duration?: number;
            easing?: (t: number) => number;
            padding?: unknown;
            center?: unknown;
          };
          w.__moves.push({
            t: performance.now(),
            call,
            duration: o.duration ?? null,
            linear: !!o.easing && o.easing(0.25) === 0.25 && o.easing(0.75) === 0.75,
            room: "padding" in o && !("center" in o && call !== "jumpTo"),
          });
          return orig.apply(this, a);
        };
      }
    };
    const maps = (w.__wingtipMaps ??= []);
    maps.forEach(wrap);
    const push = maps.push.bind(maps);
    maps.push = (...m) => {
      m.forEach(wrap);
      return push(...m);
    };
  });
}
test(
  "the dry run's map follows its airplane at one steady pace, each fix's ease joined to the last and nothing else moving it",
  { tag: "@layout" },
  async ({ page }) => {
    // The flicker audit's FL-13 (2026-11-14): each fix began a new 500 ms
    // ease-in-out a quarter second after the last, so the map slowed and
    // sped up again at every fix. Now each is one linear ease lasting till
    // the next fix (the camera's follow), read as MapLibre is called.
    await recordMoves(page);
    await installFrameRecorder(page);
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await openPanel(page);
    await openProfile(page);
    const start = sideDrawer(page).getByTestId("dry-run-start");
    await expect(start).toBeVisible({ timeout: slow(60_000) });
    await pressDryRunStart(page, start);
    await expect(page.locator('[data-own-ship="on"]')).toHaveCount(1);
    const log = () => page.evaluate(() => (window as unknown as { __moves: Move[] }).__moves);
    // Followed: past the move in to the airplane, the follow's linear eases begun.
    await expect.poll(async () => (await log()).some((m) => m.call === "easeTo" && m.linear), { timeout: slow(10_000) }).toBe(true);
    const from = await page.evaluate(() => performance.now());
    // Three seconds of the run: moves allowed, none undone.
    await expectDrawnOnce(page, async () => {}, { maxMoves: Infinity, settleMs: 3000 });
    const moves = (await log()).filter((m) => m.t >= from && !m.room);
    expect(moves.length).toBeGreaterThan(4);
    // Every one the run's own, a linear ease.
    expect(moves.filter((m) => m.call !== "easeTo" || !m.linear)).toEqual([]);
    // Each begun as the last was due to end, not part way through it: FL-13's
    // eases began at half their length, every one of them. Taken as the
    // run's middle pace, not its least: each ease is logged on the frame
    // after its fix, and on CI's two cores one late frame put the next
    // ease's log at 217 ms of a 412 ms ease (this spec on the Mac at
    // --cpus=2, 1 run of 3), the run's pace as it should be either side.
    const share = moves
      .slice(1)
      .map((m, i) => (m.t - moves[i]!.t) / moves[i]!.duration!)
      .sort((a, b) => a - b);
    expect(share[Math.floor(share.length / 2)]).toBeGreaterThan(0.8);
  },
);
