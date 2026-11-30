import { test, expect, NOON } from "./test";
import { drawn, frontSheet, grabberTo, inSheet, openSection, openTab, settle, sideDrawer, slow } from "./helpers";
import { openSettingsPage } from "./mapCard";

// The planner's answers for C81 to KDLH from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.briefed());

/**
 * Each hazard in the Brief says which legs of the route it is on and when
 * the airplane is there against the hazard's own valid time -- the
 * planner's `on_route` (app.exposure) -- and a tap shows those legs on
 * the map, a second puts them away. And the map's settings say how old
 * its weather layers' data is.
 */
test("a SIGMET says its legs and times, and a tap shows the legs on the map", { tag: "@layout" }, async ({ page }) => {
  const now = NOON.getTime();
  const iso = (minutes: number) => new Date(now + minutes * 60_000).toISOString();
  await page.route("**/api/planner/briefing?*", async (route) => {
    const response = await route.fetch();
    const json = await response.json();
    // The legs' fixes given here, C81 by Madison to Duluth, not read off
    // the answer: a planner from before them gives none.
    Object.assign(json, {
      leg_fixes: [
        { lat: 42.32, lon: -88.07 },
        { lat: 43.14, lon: -89.34 },
        { lat: 46.84, lon: -92.19 },
      ],
      gairmets: [],
      vfr_not_recommended: [],
      fields_below_vfr: [],
      hazards: [
        {
          hazard: "CONVECTIVE",
          type: "SIGMET",
          altitude_low_ft: null,
          altitude_high_ft: 43000,
          raw: "CONVECTIVE SIGMET 45C",
          on_route: {
            legs: [0, 1],
            from_nm: 20,
            to_nm: 60,
            enter: iso(20),
            leave: iso(45),
            valid_from: iso(-10),
            valid_to: iso(60),
            when: "during",
            source: "Convective SIGMET",
            issued: iso(-15),
          },
        },
      ],
    });
    await route.fulfill({ response, json });
  });

  // The panel open on the briefing, on a phone as on a desktop.
  await page.goto("/app/plan?dep=C81&dest=KDLH&view=full");
  await settle(page);
  // All the way up on a phone, where the section's rows are in reach.
  await grabberTo(page, "full");
  await openTab(page, "Weather");
  await openSection(page, "Adverse Conditions");
  const row = sideDrawer(page).getByTestId("on-route").first();
  await expect(row).toHaveText(/^Legs 1–2 · \d\d:\d\d–\d\d:\d\d, valid till \d\d:\d\d [A-Z+0-9:-]+ \(\d{4}Z\)\s*Show on Map$/, {
    timeout: slow(90000),
  });

  // The legs in the orange band on the map's canvas (LegHighlightGl's probe).
  const highlighted = async () => (await drawn(page, "leg-highlight")).length;
  await expect.poll(highlighted).toBe(0);
  await row.click();
  await expect.poll(highlighted).toBeGreaterThan(0);
  await expect(row).toHaveAttribute("data-shown", "true");
  await expect(row).toContainText("Hide");
  // Shown from the Brief all the way up, the Brief comes down to half so
  // the map is in sight (OnRouteRow; the owner, 2026-11-26): the row is
  // brought back into sight for the second tap, as a finger would.
  await expect(frontSheet(page)).toHaveAttribute("data-panel", "half");
  await inSheet(page, row);
  await row.click();
  await expect.poll(highlighted).toBe(0);
  await page.unrouteAll({ behavior: "ignoreErrors" });
});

test("the map's settings say when the METARs and TFRs were fetched", async ({ page }) => {
  // Fetched some minutes before it is asked, worked out as it is asked.
  await page.route(
    (url) => url.pathname.endsWith("/api/planner/map/ages"),
    (route) => route.fulfill({ json: { metars_at: new Date(NOON.getTime() - 4.5 * 60_000).toISOString(), tfrs_at: null } }),
  );
  await page.goto("/app/plan");
  await settle(page);
  await openSettingsPage(page, "sources");
  await expect(page.getByTestId("metars-age")).toHaveText(/^METARs\s*aviationweather\.gov · \d+m ago$/);
  // Not fetched yet: the source alone, no age made up.
  await expect(page.getByTestId("tfrs-age")).toHaveText(/TFRs\s*tfr\.faa\.gov$/);
  await page.unrouteAll({ behavior: "ignoreErrors" });
});
