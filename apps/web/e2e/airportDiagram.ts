import type { Page } from "@playwright/test";
import { grabberTo, sideDrawer, withFoot } from "./helpers";
import { harFetch } from "./harFetch";

/** The stubs airport-diagram.spec's tests stand on: the card's place
 *  answer with its diagram drawn or missing, the field's chart pages, no
 *  photos, and the card's Charts tab. */

const PDF = "https://aeronav.faa.gov/d-tpp/2610/00125AD.PDF";
/** A diagram-shaped sheet: a d-TPP page's proportions, drawn in lines. */
const SHEET = `<svg xmlns="http://www.w3.org/2000/svg" width="1937" height="2970" viewBox="0 0 1937 2970">
  <rect width="1937" height="2970" fill="#fff"/><path d="M300 2600 L1600 400 M300 400 L1600 2600" stroke="#000" stroke-width="80"/></svg>`;

export const card = (page: Page) => sideDrawer(page).getByTestId("place-card");

/** No photos of the field, so its runways are the card's one picture
 *  (CardPictures) -- the first page where it has photos (places.spec). */
export async function noPhotos(page: Page) {
  await page.route(
    (url) => /\/api\/planner\/airport\/[^/]+\/photos$/.test(url.pathname),
    (route) => route.fulfill({ status: 404, json: { detail: "No photos" } }),
  );
}

/** The card's Charts tab, which takes the panel all the way up. */
export async function toCharts(page: Page) {
  await withFoot(card(page)).getByTestId("place-tab-diagrams").click();
  // A card stays half way on a tab, as it opened (e7bb15ec8, the card
  // rule's 2): pulled all the way up for the charts, as a pilot would.
  await grabberTo(page, "full");
}

export async function withDiagram(page: Page, picture: "drawn" | "missing", pdf = true) {
  await page.route(
    (url) => url.pathname.endsWith("/api/planner/airport/KDLH"),
    async (route) => {
      const answer = await harFetch(route);
      const place = await answer.json();
      // A report of its own, so the card wears its weather's chip whatever
      // aviationweather.gov says of KDLH today.
      const metar = { raw: "KDLH 102155Z 27008KT 10SM CLR 12/02 A3001", flight_category: "VFR" };
      await route.fulfill({
        response: answer,
        // The crop worth asking for where it is drawn (airport_diagram_runways,
        // e8231075f): the planner's own answer is false once it has kept a
        // miss for the cycle, and the card then draws its sketch unasked.
        json: {
          ...place,
          metar,
          weather_unavailable: false,
          airport_diagram_url: pdf ? PDF : null,
          airport_diagram_cycle: "2610",
          ...(picture === "drawn" && { airport_diagram_runways: true }),
        },
      });
    },
  );
  await page.route(
    (url) => url.pathname.includes("/api/planner/airport-diagram/"),
    (route) =>
      picture === "drawn"
        ? route.fulfill({ status: 200, contentType: "image/svg+xml", body: SHEET })
        : route.fulfill({ status: 404, contentType: "application/json", body: '{"detail":"No airport diagram"}' }),
  );
}

export async function withChartPages(page: Page) {
  const asked: string[] = [];
  await page.route(
    (url) => url.pathname.endsWith("/api/planner/faa-chart"),
    (route) => {
      asked.push(new URL(route.request().url()).searchParams.get("url") ?? "");
      return route.fulfill({
        json: { pages: [1, 2].map((n) => ({ source: "dtpp", edition: "2610", pdf: "EC3TO.PDF", page: n, width: 1937, height: 2970 })) },
      });
    },
  );
  await page.route(
    (url) => url.pathname.includes("/api/planner/faa-chart/page/"),
    (route) => route.fulfill({ status: 200, contentType: "image/svg+xml", body: SHEET }),
  );
  return asked;
}
