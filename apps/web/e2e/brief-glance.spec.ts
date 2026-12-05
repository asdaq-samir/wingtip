import { test, expect, NOON, type Page } from "./test";
import { harFetch } from "./harFetch";
import { settle, sideDrawer, openBrief } from "./helpers";
import { pickAirplane } from "./startState";
import { expectDrawnOnce, installFrameRecorder } from "./drawnOnce";
import { hold, steady } from "./pacing";

// The planner's and the gateway's answers from this spec's HARs (e2e/har/brief-glance).
test.use({ har: true });
test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

/** The briefing recorded, changed by `change` on its way to the page. */
const briefingAs = (page: Page, change: (json: Record<string, unknown>, url: URL) => void | Promise<void>) =>
  page.route("**/api/planner/briefing?*", async (route) => {
    const response = await harFetch(route);
    const json = (await response.json()) as Record<string, unknown>;
    await change(json, new URL(route.request().url()));
    await route.fulfill({ response, json });
  });

/**
 * The Brief at a glance (the owner's rule, 2026-11-03: "a pilot doesn't
 * want to spend too much time in studying the briefs so make it simpler
 * for them to just look and go"; his pick of option A, 2026-11-19): the
 * verdict under the Brief's name, then one grouped list whose first rows
 * are at most three one-sentence lines a pilot acts on, the rest folded
 * into one row, and a tap on a line unfolds why it matters with its rule
 * and the report it was read from. The briefing's answer is changed on its way in to put
 * a crosswind past the airplane's demonstrated on the departure.
 */

test(
  "the Brief opens on the verdict and at most three one-sentence lines, each unfolding to why it matters",
  { tag: "@layout" },
  async ({ page }) => {
    await briefingAs(page, (json) => {
      // Every runway at C81 with 18 kt across, gusting 22: past the 15 kt
      // the C172's POH demonstrates (data/aircraft/c172.json).
      const airports = json.airports as Record<string, { runways: { wind: unknown }[] }>;
      for (const r of airports.C81!.runways) r.wind = { end: "27", headwind_kt: 4, crosswind_kt: 18, gust_crosswind_kt: 22, in_use: true };
      // C81 reports no METAR of its own: one given it, the report the line's
      // sources show as sent.
      const metars = json.metars as Record<string, unknown>;
      metars.C81 = {
        raw: "METAR C81 031753Z 36022G26KT 10SM CLR 12/03 A3001",
        observed_at: new Date(NOON).toISOString(),
        flight_category: "VFR",
        wind_dir_true_deg: 360,
        wind_speed_kt: 22,
        wind_gust_kt: 26,
        visibility_sm: 10,
        ceiling_ft: null,
        temp_c: 12,
        dewpoint_c: 3,
        altimeter_in_hg: 30.01,
      };
      // A quiet day otherwise, whatever the weather is as the test runs: the
      // crosswind among at most three lines.
      Object.assign(json, {
        vfr_not_recommended: [],
        fields_below_vfr: [],
        hazards: [],
        gairmets: [],
        pireps: [],
        tfrs: [],
        weather_unavailable: [],
      });
    });
    // A short flight, well within a 172's tanks: C81 to KDLH, 290 nm, is
    // short of fuel and its reserve on a day of headwinds (a no-go, 91.151),
    // and the verdict then names the stops alone, not the runways' caution.
    await page.goto("/app/plan?dep=C81&dest=KMSN&view=full");
    await settle(page);
    await expect(page.getByTestId("navlog-ete")).toBeVisible({ timeout: 120000 });
    await openBrief(page);
    const card = sideDrawer(page).getByTestId("brief-card");
    const glance = card.getByTestId("brief-glance");
    // Runways in the verdict's line (with the day's risk, which may stop it).
    await expect(card.getByTestId("brief-verdict")).toContainText(/runways/i, { timeout: 30_000 });

    // The lines a pilot acts on: at most three, each one sentence of at
    // most 140 characters, the crosswind's with its figures and its action.
    const lines = glance.locator("[data-testid^='brief-line-'][data-finding]");
    await expect(lines.first()).toBeVisible();
    const count = await lines.count();
    expect(count).toBeGreaterThanOrEqual(1);
    expect(count).toBeLessThanOrEqual(3);
    // Verdict first, then its lines (the owner, 2026-11-08: "Verdict first"),
    // the lines the list's first rows.
    const top = async (id: string) => (await card.getByTestId(id).first().boundingBox())!.y;
    expect(await top("brief-verdict")).toBeLessThan(
      await lines
        .last()
        .boundingBox()
        .then((b) => b!.y),
    );
    for (const words of await glance.getByTestId("brief-line-words").allTextContents()) {
      expect(words.length).toBeLessThanOrEqual(140);
      expect(words).not.toMatch(/\. [A-Z]/);
    }
    const runways = glance.getByTestId("brief-line-runways");
    await expect(runways).toHaveAttribute("data-finding", "caution");
    // The gusts' crosswind, the figure held against the demonstrated
    // (features/brief/runwayCheck), on one row; what to do under its tap
    // (the owner, 2026-11-16: the Brief less cluttered).
    // C81's is the stubbed wind; the destination's is the day's own report,
    // which may name its runway too ("…, Runway 27 at KDLH has 18 kt across,
    // …", CI on 2026-11-19), so only C81's figure and the line's end are held.
    const words = runways.getByTestId("brief-line-words");
    await expect(words).toContainText("C81 has 22 kt across");
    await expect(words).toContainText(/, past the POH's demonstrated$/);
    // The rest folded into one row, and none where everything else is fine.
    if (await glance.getByTestId("brief-rest").count())
      await expect(glance.getByTestId("brief-rest-words")).toContainText(/more to look at|Still checking/);
    // Folded until a tap: why it matters, with the rule, and the METAR as sent.
    await expect(runways.getByTestId("brief-line-why")).toBeHidden();
    await runways.getByTestId("brief-line-words").click();
    await expect(runways.getByTestId("brief-line-why")).toBeVisible();
    await expect(runways.getByTestId("brief-line-action")).toHaveText("Ask for another runway, or wait for the wind");
    await expect(runways.getByTestId("brief-line-why")).toContainText(
      "Why it matters: The POH's demonstrated crosswind is what the test pilot showed, not a limit",
    );
    await expect(runways.getByTestId("brief-line-why")).toContainText("14 CFR 91.103(b)");
    await expect(runways.getByTestId("brief-line-raw")).toContainText("METAR C81 031753Z 36022G26KT");
    // The parts of the flight with their figures under the lines, in the same list.
    expect(await top("brief-line-runways")).toBeLessThan(await top("brief-glance-preflight"));
    await expect(glance.getByTestId("brief-list").locator("button[data-testid^='brief-glance-']")).toHaveCount(4);
    await expect(glance.getByTestId("brief-glance-depart")).toContainText(/Runway/);
    // Each figure named for what it is (the Brief audit of 2026-11-21): the
    // lowest ceiling forecast along the route, the route's strongest
    // headwind, and the fuel beyond the reserve, where a C172 is picked.
    const enroute = glance.getByTestId("brief-glance-enroute");
    await expect(enroute).toContainText("Lowest Ceiling");
    await expect(enroute).toContainText("Most Headwind");
    await expect(enroute).not.toContainText("Wind aloft");
    await expect(glance.getByTestId("brief-glance-preflight")).toContainText("Beyond Reserve");
  },
);

test("while the briefing timed to the flight is out, the verdict reads still checking, never clear", async ({ page }) => {
  // The briefing asked with the course alone comes first, a quiet day; the
  // one timed by the nav log's ETE is held. The verdict read "No problems
  // found; not checked: weight & balance" on the first, then "No-go as
  // planned: weather, risk" on the timed one (CI's full run of main,
  // 46391659793): a Go said early, which a pilot in command decides on
  // (14 CFR 91.103(a), 91.3).
  let release!: () => void;
  const released = new Promise<void>((done) => (release = done));
  await briefingAs(page, async (json, url) => {
    const timed = url.searchParams.has("ete_min");
    if (timed) await released;
    if (!timed)
      Object.assign(json, { vfr_not_recommended: [], fields_below_vfr: [], hazards: [], gairmets: [], tfrs: [], weather_unavailable: [] });
  });
  await page.goto("/app/plan?dep=C81&dest=KMSN&view=full");
  await settle(page);
  await expect(page.getByTestId("navlog-ete")).toBeVisible({ timeout: 120000 });
  await openBrief(page);
  const verdict = sideDrawer(page).getByTestId("brief-card").getByTestId("brief-verdict");
  await expect(verdict).toContainText("Still checking: weather", { timeout: 30_000 });
  // Held a while longer, it stays so: nothing reads clear on the untimed one.
  await hold(page, 1500);
  await expect(verdict).toContainText("Still checking: weather");
  await expect(verdict).not.toContainText(/No problems found|Nothing found/);
  release();
  await expect(verdict).not.toContainText("Still checking", { timeout: 30_000 });
});

test(
  "a private destination is a line of the Brief: land only with the owner's permission, with the FAA's phone for it",
  { tag: "@layout" },
  async ({ page }) => {
    // IL11, Donald Alfred Gade, private (NASR FACILITY_USE_CODE PR), its
    // phone NASR APT_CON's; the engine's gonogo_field_permission row, after
    // the tabs' findings.
    await page.goto("/app/plan?dep=C81&dest=IL11&view=full");
    await settle(page);
    await expect(page.getByTestId("navlog-ete")).toBeVisible({ timeout: 120000 });
    await openBrief(page);
    const glance = sideDrawer(page).getByTestId("brief-glance");
    await expect(sideDrawer(page).getByTestId("brief-card").getByTestId("brief-verdict")).toBeVisible({ timeout: 30_000 });
    const fields = glance.getByTestId("brief-line-fields").or(glance.getByTestId("brief-rest-fields"));
    // Behind three weightier findings (a day of IFR and icing, a runway too
    // short in its wind) it is folded under "more to look at", whose rows
    // are drawn only once it is open: opened, it is a row there.
    await expect(glance.getByTestId("brief-line-fields").or(glance.getByTestId("brief-rest")).first()).toBeVisible({ timeout: 15_000 });
    if (!(await glance.getByTestId("brief-line-fields").count())) await glance.getByTestId("brief-rest-words").click();
    await expect(fields).toHaveCount(1, { timeout: 15_000 });
    if (await glance.getByTestId("brief-line-fields").count()) {
      await expect(glance.getByTestId("brief-line-fields")).toHaveAttribute("data-finding", "caution");
      await expect(glance.getByTestId("brief-line-fields").getByTestId("brief-line-words")).toContainText("IL11 is private");
    }
  },
);

test("the Brief opens at its size, and asking its weather again moves nothing", { tag: "@layout" }, async ({ page, context }) => {
  await installFrameRecorder(page);
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  // The route's lines in first: they come in their own chunk once the page
  // has painted (routePanelParts), taller than the room held for them,
  // which moves what is under them in the sheet. The Brief's opening is
  // what is timed here, not the page's load.
  await expect(sideDrawer(page).getByTestId("timeline-line")).toHaveCount(2, { timeout: 30_000 });
  // Opened: the verdict's line from the first frame, the hours' tiles in
  // their own shape, so neither the verdict's "Still checking" going from
  // two lines to one nor the hours coming moves the cards under them (the
  // flicker audit's FL-21).
  await expectDrawnOnce(page, () => openBrief(page), { card: "brief-card", maxMoves: Number.POSITIVE_INFINITY, shiftBudget: 0.01 });
  const glance = sideDrawer(page).getByTestId("brief-glance");
  await expect(sideDrawer(page).getByTestId("brief-card").getByTestId("brief-verdict")).not.toHaveAttribute("data-finding", "pending", {
    timeout: 30_000,
  });
  // Every part in, the last of them Before You Go's count of what is left
  // (Ready to Fly's) and the NOTAMs' count, before the ask again.
  await expect(glance.getByTestId("ready-todo")).toBeVisible({ timeout: 30_000 });
  await expect(glance.getByTestId("brief-notams-row")).not.toContainText("Ranking", { timeout: 30_000 });
  await expect(glance.getByTestId("departure-window-pending")).toHaveCount(0, { timeout: 30_000 });
  // And the card at rest, its size and words the same a second apart:
  // the ask again is what is recorded, not the last answer coming in.
  await steady(async () => [await glance.boundingBox(), await glance.innerText()], { gap: 1000, timeout: 20_000 });
  // The connection lost and back, as the phone does in a hangar: every
  // query asked again (TanStack's reconnect), and each keeps what it shows
  // till its answer is in -- nothing blanks, nothing moves.
  await expectDrawnOnce(
    page,
    async () => {
      await context.setOffline(true);
      await hold(page, 500);
      await context.setOffline(false);
    },
    { maxMoves: 0, shiftBudget: 0, settleMs: 4000 },
  );
});
