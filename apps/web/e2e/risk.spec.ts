import { test, expect, NOON } from "./test";
import { settle, sideDrawer, slow, openTab, openSection, controlsInSight, openBriefMenu } from "./helpers";
import { pickAirplane } from "./startState";
// The planner's answers from recordings (e2e/recorded), not the stack's: every recorded route, field and search.
test.beforeEach(({ planner }) => planner.routes());
test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

/**
 * The briefing's Risk Assessment (lib/frat): what the briefing raises
 * and what the pilot ticks, the level they make, and the assessment
 * filed with the flight. The briefing's weather and the nav log's night
 * are pinned so the points have one answer; the flight is not filed for
 * real.
 */
test("a quiet day is low, what the pilot ticks raises it, and Save files it with the flight", { tag: "@layout" }, async ({ page }) => {
  await page.route("**/api/planner/briefing?*", async (route) => {
    const response = await route.fetch();
    const json = await response.json();
    Object.assign(json, { hazards: [], gairmets: [], tfrs: [], vfr_not_recommended: [] });
    await route.fulfill({ response, json });
  });
  await page.route("**/api/planner/navlog?*", async (route) => {
    const response = await route.fetch();
    const body = (await response.text())
      .split("\n")
      .map((line) => {
        if (!line.trim()) return line;
        const message = JSON.parse(line);
        if (message.type === "done") message.totals.night = false;
        return JSON.stringify(message);
      })
      .join("\n");
    await route.fulfill({ response, body });
  });
  let filed: { risk?: { score: number; level: string; factors: string[] } } | null = null;
  await page.route("**/api/flights", async (route) => {
    if (route.request().method() !== "POST") return route.fallback();
    filed = route.request().postDataJSON();
    await route.fulfill({
      status: 200,
      contentType: "application/json",
      body: JSON.stringify({
        id: 1,
        departureIdent: "C81",
        destinationIdent: "KMSN",
        stops: [],
        aircraftTailNumber: null,
        cruiseAltitudeFt: null,
        totalDistanceNm: null,
        totalEteMin: null,
        totalFuelGal: null,
        plannedFor: null,
        createdAt: new Date(NOON).toISOString(),
        risk: null,
        checkpoints: [],
      }),
    });
  });

  // A short flight, well within a 172's tanks: C81 to KDLH, 290 nm, is
  // short of fuel and its reserve on a day of headwinds (the tanks'
  // shortfall a no-go, 91.151), which is not the quiet day this means.
  await page.goto("/app/plan?dep=C81&dest=KMSN&view=full");
  await settle(page);
  await expect(page.getByTestId("navlog-ete")).toBeVisible({ timeout: slow(120000) });
  const drawer = sideDrawer(page);
  await openTab(page, "Brief");
  await openSection(page, "Risk Assessment");
  await expect(drawer.getByTestId("risk-level")).toContainText(/^Low · \d+ points?/);
  const base = Number((await drawer.getByTestId("risk-level").innerText()).match(/· (\d+) point/)![1]);

  await drawer.getByTestId("risk-check-pressure").click();
  await drawer.getByTestId("risk-check-fatigue").click();
  await expect(drawer.getByTestId("risk-level")).toContainText(`· ${base + 7} points`);
  await expect(drawer.getByTestId("risk-check-fatigue")).toHaveAttribute("aria-checked", "true");
  await drawer.getByTestId("risk-check-alcohol").click();
  await expect(drawer.getByTestId("risk-level")).toContainText("High");
  await expect(drawer.getByTestId("risk-flag")).toContainText("High Risk");

  await controlsInSight(page);
  await openBriefMenu(page);
  await page.getByTestId("save-flight-button").click();
  await expect.poll(() => filed?.risk?.level).toBe("high");
  expect(filed!.risk!.factors).toEqual(
    expect.arrayContaining(["Somewhere to be by a time, or people counting on it", "Alcohol in the last 8 hours, or still feeling it"]),
  );
  // About the pilot today, not the route: put back for the next test,
  // in the Brief's Preflight where the risk is.
  await openSection(page, "Risk Assessment");
  await drawer.getByTestId("risk-check-alcohol").click();
  await page.unrouteAll({ behavior: "ignoreErrors" });
});
