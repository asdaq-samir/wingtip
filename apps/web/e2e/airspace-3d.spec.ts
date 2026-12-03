import { test, expect, type Page } from "./test";
import { settle, slow } from "./helpers";
import { tapMap3d } from "./mapCard";
import { extrasOn } from "./extras";
import { watchFor } from "./pacing";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());
// The parked features it exercises, on (Settings' Extras, src/lib/extras).
test.beforeEach(({ page }) => extrasOn(page, "threeD"));

/**
 * The airspace stood up in 3D (features/plan-map/terrain/AirspaceVolumesGl):
 * from the map's round 3D button (ThreeDButton), the Class B, C and D, the special use
 * areas and the TFRs drawn whole with deck.gl between their floors and
 * ceilings (the planner's /api/airspace/volumes), each area named once at
 * its top and each Class B, C and D shelf's altitudes written there. The container has no GPU to look at, so the map's own element
 * says what is drawn: its data-layers (the names' layer) and
 * data-airspace3d, the volumes standing (AirspaceVolumesGl's
 * dataset.airspace3d: a digit takes no dash, so not data-airspace-3d).
 */
const map = (page: Page) => page.getByTestId("gl-map");

/** A square ring of `d` degrees from its south-west corner. */
const square = (w: number, s: number, d: number) => [
  [
    [w, s],
    [w + d, s],
    [w + d, s + d],
    [w, s + d],
    [w, s],
  ],
];

/** The planner's volumes, answered here: it reads them from the cycle pack
 *  in the shared store (wingtip.airspace_volumes), which the suite's stack
 *  has none of (infra/docker-compose.ci.yml, no cycle pack), so it says
 *  none. O'Hare's Class B core and Midway's Class C, as the NASR file has
 *  them: surface to 10,000 MSL, and surface to 4,800 MSL. */
const VOLUMES = {
  type: "FeatureCollection",
  cycle: "2026-10-29",
  features: [
    {
      type: "Feature",
      geometry: { type: "Polygon", coordinates: square(-88.0, 41.92, 0.12) },
      properties: { layer: "airspace", class: "B", name: "CHICAGO CLASS B", floor_ft: 0, floor_ref: "SFC", ceiling_ft: 10000 },
    },
    {
      type: "Feature",
      geometry: { type: "Polygon", coordinates: square(-87.8, 41.74, 0.1) },
      properties: { layer: "airspace", class: "C", name: "CHICAGO MIDWAY CLASS C", floor_ft: 0, floor_ref: "SFC", ceiling_ft: 4800 },
    },
  ],
};

test(
  "in 3D the airspace stands between its floors and ceilings, and flat again it lies on the chart",
  { tag: "@layout" },
  async ({ page }) => {
    await page.route(
      (url) => url.pathname.endsWith("/airspace/volumes"),
      (route) => route.fulfill({ json: VOLUMES }),
    );
    // Over Chicago: O'Hare's Class B and Midway's Class C, the route
    // loaded flat and then stood up in 3D, as a pilot taps it: one 3D scene
    // drawn, where a bare planner put in 3D first, and opened again to put
    // it flat, drew three, each tens of seconds on CI's software WebGL
    // (four of them at once at night ran out the two minutes).
    await page.goto("/app/plan?dep=KDPA&dest=KPWK");
    await settle(page);
    await tapMap3d(page, true);
    await expect(map(page)).toHaveAttribute("data-terrain", "3d", { timeout: slow(20_000) });
    await expect.poll(() => map(page).getAttribute("data-layers"), { timeout: slow(20_000) }).toContain("airspace-3d-labels");
    // Each shelf's altitudes at its top, as the sectional writes them ("100" over "SFC").
    await expect.poll(() => map(page).getAttribute("data-layers")).toContain("airspace-3d-shelves");
    await expect
      .poll(async () => Number((await map(page).getAttribute("data-airspace3d")) ?? 0), { timeout: slow(60_000) })
      .toBeGreaterThan(0);

    // Panned, the volumes stand on through the terrain's tiles coming in:
    // none dropped while the ground under them loads (airspaceHeights'
    // keptGround, the owner's flicker of 2026-11-14).
    // TODO(claude/stack-root): count the deck.gl overlay's rebuilds and the
    // volumes' layer changes per pan with e2e/drawnOnce.ts once it lands.
    const standing = Number(await map(page).getAttribute("data-airspace3d"));
    const box = (await map(page).boundingBox())!;
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
    await page.mouse.down();
    // The same pan in two moves, not ten: each move waits on a whole 3D
    // frame, some 3 s on CI's software WebGL with four browsers at once
    // (34 s of the night's two minutes in ten), and the frames between
    // say nothing the pan's end does not.
    await page.mouse.move(box.x + box.width / 2 - 60, box.y + box.height / 2 + 30, { steps: 2 });
    await page.mouse.up();
    for (let i = 0; i < 10; i++) {
      expect(Number(await map(page).getAttribute("data-airspace3d"))).toBe(standing);
      await watchFor(page, 200);
    }

    // Flat again by the same button, on the same page.
    await tapMap3d(page, false);
    await expect.poll(() => map(page).getAttribute("data-layers")).not.toContain("airspace-3d-labels");
    await expect(map(page)).not.toHaveAttribute("data-airspace3d");
  },
);
