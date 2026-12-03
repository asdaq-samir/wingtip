import { expect, type Page } from "@playwright/test";
import { mapStill } from "./helpers";

/* Closer in on the map, for the specs that need a level the page does not
 * open at: by the wheel (places.spec, procedures.spec), or put there at
 * once (zoomTo). */

/** The map's zoom at rest, in the app's levels (GlMapShell's data-zoom). */
export const mapZoom = async (page: Page) => Number(await page.getByTestId("gl-map").getAttribute("data-zoom"));

/** In by the wheel over `at` (asked again at each notch, as the point
 *  moves with the zoom), a notch at a time with the map still between,
 *  until `done`: as many as it takes, sixteen at most. How far a notch
 *  goes is MapLibre's to say (0.09 of a level for a 60 px turn in MapLibre
 *  6), so a count of notches lands at another level as its version changes. */
export async function wheelIn(page: Page, at: () => Promise<{ x: number; y: number }>, done: () => Promise<boolean>) {
  for (let notch = 0; notch < 16 && !(await done()); notch++) {
    const { x, y } = await at();
    await page.mouse.move(x, y);
    await page.mouse.wheel(0, -300);
    await mapStill(page);
  }
  expect(await done()).toBe(true);
}

/** The page's map (useGlProbe's probeLayers puts it on window.__wingtipMaps
 *  for the browser tests): MapLibre's own camera calls. */
interface TestMap {
  jumpTo: (o: object) => void;
  project: (lngLat: unknown) => { x: number; y: number };
  unproject: (p: [number, number]) => unknown;
  getCenter: () => unknown;
  getContainer: () => HTMLElement;
}

/**
 * The map put at an app level, as a pinch leaves it, at once and then at
 * rest: over `lon`/`lat`, or about a point on the screen (`at`, a mark's
 * place), that point kept where it is -- or put in the map's middle with
 * `centre`. The app's level is MapLibre's plus one (glStyle's glZoom).
 *
 * One move to a level asked for, not wheel steps: MapLibre eases a wheel's
 * zoom by the step's size and the time between steps, so how far a number
 * of steps took the map was the runner's pace's, and specs wheeled again
 * until a mark came.
 */
export async function zoomTo(
  page: Page,
  level: number,
  where: { lon: number; lat: number } | { at: { x: number; y: number }; centre?: boolean },
) {
  await page.evaluate(
    ([z, w]) => {
      const map = ((window as unknown as { __wingtipMaps?: TestMap[] }).__wingtipMaps ?? []).at(-1);
      if (!map) throw new Error("no map on the page");
      if ("lon" in w) {
        map.jumpTo({ zoom: z - 1, center: [w.lon, w.lat] });
        return;
      }
      const box = map.getContainer().getBoundingClientRect();
      const point: [number, number] = [w.at.x - box.left, w.at.y - box.top];
      const lngLat = map.unproject(point);
      if (w.centre) {
        map.jumpTo({ zoom: z - 1, center: lngLat });
        return;
      }
      // About the point, as a pinch there: zoomed, then moved by as much as
      // the point went from under itself.
      map.jumpTo({ zoom: z - 1 });
      const went = map.project(lngLat);
      const middle = map.project(map.getCenter());
      map.jumpTo({ center: map.unproject([middle.x + went.x - point[0], middle.y + went.y - point[1]]) });
    },
    [level, where] as const,
  );
  await mapStill(page);
}
