import type { Route } from "@playwright/test";
import { test, expect, type Page, NOON } from "./test";
import { closeCard, grabberTo, openMapSettings, settle } from "./helpers";
import { unlessLetGo } from "./outside";

// The nearest airports from a recording (e2e/recorded), not the stack's.
// The planner's and the gateway's answers from this spec's HARs (e2e/har/overlay).
test.use({ har: true });

/**
 * The base map under the chart, at the pilot's ask (the Map card's "Base
 * map" row, "Overlay" until 2026-11-14; the preference is still overlay):
 * the USGS's aerial imagery, or Google's map or satellite imagery where
 * the deployment has a key -- faint, half or full -- each credited in the
 * map's corner. The USGS's and Google's servers are stubbed: a tile is a
 * pixel, a session and the view's copyright Google's own shapes.
 */

const PIXEL = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==", "base64");

/** The tile servers stubbed; the requests made to each, by host. Kept
 *  until the page closes, never taken off after the test: the map goes on
 *  asking once the body's last check has passed -- the satellite's
 *  viewport, asked 10 ms after an afterEach took these off, went to
 *  e2e/outside.ts, which refuses Google's host and failed the test that
 *  had passed (run 47039327654). One asked as the test ends is let go
 *  (unlessLetGo). */
async function servers(page: Page, key: string | null) {
  const asked: string[] = [];
  await page.route(
    (url) => url.pathname.endsWith("/api/planner/map/google"),
    (route) =>
      unlessLetGo(() =>
        key
          ? route.fulfill({ json: { key } })
          : route.fulfill({ status: 404, json: { detail: "No Google Maps key is set for this deployment." } }),
      ),
  );
  await page.route(
    (url) => url.hostname === "basemap.nationalmap.gov",
    (route) => {
      asked.push(route.request().url());
      return unlessLetGo(() => route.fulfill({ body: PIXEL, contentType: "image/png" }));
    },
  );
  await page.route(
    (url) => url.hostname === "tile.googleapis.com",
    (route) => unlessLetGo(() => google(route, asked)),
  );
  return asked;
}

/** Google's Map Tiles API as the page asks it: a session, the view's
 *  copyright, and a pixel for each tile. */
function google(route: Route, asked: string[]) {
  const url = new URL(route.request().url());
  asked.push(url.toString());
  if (url.pathname === "/v1/createSession") {
    return route.fulfill({
      json: {
        session: "test-session",
        expiry: String(Math.round(NOON.getTime() / 1000) + 14 * 86400),
        tileWidth: 256,
        tileHeight: 256,
        imageFormat: "png",
      },
    });
  }
  if (url.pathname === "/tile/v1/viewport") return route.fulfill({ json: { copyright: "Map data ©2026 Google", maxZoomRects: [] } });
  return route.fulfill({ body: PIXEL, contentType: "image/png" });
}

test(
  "the USGS's imagery over the chart, credited, at the strength picked; no Google where there is no key",
  { tag: "@layout" },
  async ({ page }) => {
    await servers(page, null);
    await page.goto("/app/plan");
    await settle(page);
    await openMapSettings(page);
    // The Map card opens half way, as every card does (e7bb15ec8): pulled all the way up, its rows in reach.
    await grabberTo(page, "full");
    const overlay = page.getByTestId("overlay-select");
    await expect(page.getByTestId("map-settings").getByRole("heading", { name: "Base Map" })).toBeVisible();
    await expect(overlay.getByRole("button")).toHaveText(["None", "USGS"]);
    await overlay.getByRole("button", { name: "USGS" }).click();
    // The map's own layer, not the choice's picture of it.
    const imagery = () => page.getByTestId("gl-map").getAttribute("data-imagery");
    await expect.poll(imagery, { timeout: 15000 }).toMatch(/^usgs /);
    // Its source in Status and About, not in small print on the map (the owner, 2026-11-11).
    await expect(page.locator(".maplibregl-ctrl-attrib")).toHaveCount(0);
    // Half to begin with, then full; over the base chart and the terminal
    // sheet, on purpose (its slot, BaseGl).
    await expect.poll(imagery).toBe("usgs 0.6");
    // Its strength under the pictures while one is picked (the owner, 2026-11-13).
    await page.getByTestId("overlay-strength").getByRole("button", { name: "Full" }).click();
    await expect.poll(imagery).toBe("usgs 1");
    // Off: gone, its credit too, and no strength to set.
    await overlay.getByRole("button", { name: "None" }).click();
    await expect.poll(imagery).toBeNull();
    await expect(page.getByTestId("overlay-strength")).toHaveCount(0);
  },
);

test(
  "Google's map or its satellite over the chart where the deployment has a key, with Google Maps and its data's copyright",
  { tag: "@layout" },
  async ({ page }) => {
    const asked = await servers(page, "AIza-test");
    await page.goto("/app/plan");
    await settle(page);
    await openMapSettings(page);
    await grabberTo(page, "full");
    await expect(page.getByTestId("overlay-select").getByRole("button")).toHaveText(["None", "USGS", "Google Map", "Google Satellite"]);
    await page.getByTestId("overlay-select").getByRole("button", { name: "Google Map" }).click();
    await expect.poll(() => asked.some((u) => u.includes("/v1/createSession?key=AIza-test")), { timeout: 15000 }).toBe(true);
    await expect.poll(() => asked.some((u) => /\/v1\/2dtiles\/\d+\/\d+\/\d+\?session=test-session&key=AIza-test/.test(u))).toBe(true);
    // Google's own logo (its Map Tiles API policies), then the copyright.
    const credit = page.locator(".maplibregl-ctrl-attrib", { hasText: "Map data ©2026 Google" });
    await expect(credit.getByRole("img", { name: "Google Maps" }).filter({ visible: true })).toHaveCount(1);
    // Its satellite, its own picture beside it (the owner, 2026-11-13): a session of its own, with Google's roads over it.
    await page.getByTestId("overlay-select").getByRole("button", { name: "Google Satellite" }).click();
    await expect.poll(() => asked.filter((u) => u.includes("/v1/createSession")).length).toBe(2);
  },
);

test("a saved Google overlay where there is no key is off, with no Strength row left", { tag: "@layout" }, async ({ page }) => {
  await servers(page, null);
  await page.addInitScript(() => {
    const kept = localStorage.getItem("wingtip.preferences");
    const saved = kept ? JSON.parse(kept) : { state: {}, version: 0 };
    saved.state.overlay = "google-satellite";
    localStorage.setItem("wingtip.preferences", JSON.stringify(saved));
  });
  await page.goto("/app/plan");
  await settle(page);
  await openMapSettings(page);
  await grabberTo(page, "full");
  await expect(page.getByTestId("overlay-select").getByRole("button", { name: "None" })).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByTestId("overlay-strength")).toHaveCount(0);
  await expect(page.getByTestId("overlay-select").getByRole("button", { name: /^Google/ })).toHaveCount(0);
});

test(
  "Google's session refused says so in the settings; a kept session of another key is not reused",
  { tag: "@layout" },
  async ({ page }) => {
    const asked = await servers(page, "AIza-new");
    await page.addInitScript(() => {
      localStorage.setItem(
        "wingtip.googleSession.map",
        JSON.stringify({ session: "old-session", expiry: Math.round(Date.now() / 1000) + 14 * 86400, key: "AIza-old" }),
      );
    });
    await page.goto("/app/plan");
    await settle(page);
    await openMapSettings(page);
    await grabberTo(page, "full");
    await page.getByTestId("overlay-select").getByRole("button", { name: "Google Map" }).click();
    await expect.poll(() => asked.some((u) => u.includes("/v1/createSession?key=AIza-new")), { timeout: 15000 }).toBe(true);
    expect(asked.some((u) => u.includes("session=old-session"))).toBe(false);
    // The key refused for the satellite: the settings say so, beside the choice.
    await page.route(
      (url) => url.hostname === "tile.googleapis.com",
      (route) => unlessLetGo(() => route.fulfill({ status: 403, json: {} })),
    );
    await page.getByTestId("overlay-select").getByRole("button", { name: "Google Satellite" }).click();
    await expect(page.getByTestId("google-problem")).toBeVisible({ timeout: 30000 });
  },
);

test("on a phone the map's settings card has the app's close, the way out besides a tap on the map", async ({ page }) => {
  // The commonality audit's C-4: the sheet was put away only by a tap on
  // the map under it. A card in the map's sheet now (SheetCard).
  test.skip((page.viewportSize()?.width ?? 0) >= 660, "a phone's card");
  await page.goto("/app/plan");
  await settle(page);
  await openMapSettings(page);
  await grabberTo(page, "full");
  // The close in the tabs' place on top, the card's name beside it.
  await closeCard(page, "sheet-card-close");
  await expect(page.getByTestId("map-settings")).toBeHidden();
});
