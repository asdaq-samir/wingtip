import { test, expect, type Page } from "./test";
import { FILING_OFFERED } from "./filing";
import {
  closeCard,
  closeNavLog,
  controlsInSight,
  emptyPlan,
  openNavLog,
  openProfile,
  openSection,
  openTab,
  settle,
  slow,
  openPanel,
} from "./helpers";
import { pickAirplane } from "./startState";

// The planner's and the gateway's answers from this spec's HARs (e2e/har/ifr), but for the journey that walks the real stack (@e2e).
test.use({ har: true });
test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

/**
 * Planning under IFR (the planner's wingtip.ifr): the flight rules are the
 * altitude popover's first choice; under IFR the nav log is asked for
 * with them, its altitude is chosen from 14 CFR 91.177's minimum IFR
 * altitude and 91.179's thousands -- said so in its reasoning -- and the
 * fuel keeps 91.167's 45-minute reserve. Kept for the next flight.
 */

test(
  "under IFR the altitude is chosen from the minimum IFR altitude by direction of flight, with the IFR reserve",
  { tag: "@layout" },
  async ({ page }) => {
    test.slow();
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await openPanel(page);
    await openTab(page, "Nav Log");
    await controlsInSight(page);
    const why = page.getByTestId("altitude-why");
    await expect(why).toHaveAccessibleName(/\d,\d{3} feet|FL\d{3}/, { timeout: slow(60000) });
    await openProfile(page);
    const popover = page.getByTestId("profile-card");
    await expect(popover).toContainText("14 CFR 91.159");
    // The rules are the Profile card's again, at its top (the owner,
    // 2026-11-17: "No need for vfr/ifr [in the first row] ... maybe in the
    // profile?"), and FPL's first row has none.
    await expect(page.getByTestId("route-strip").getByTestId("flight-rules")).toHaveCount(0);
    const rules = popover.getByTestId("flight-rules");
    await expect(rules.getByRole("button", { name: "VFR" })).toHaveAttribute("aria-pressed", "true");
    const ifrAsked = page.waitForRequest((r) => new URL(r.url()).pathname.endsWith("/api/planner/navlog"));
    await rules.getByRole("button", { name: "IFR" }).click();
    expect(new URL((await ifrAsked).url()).searchParams.get("rules")).toBe("ifr");
    // Put away to read the altitude, which the card covers.
    await closeCard(page, "profile-close");
    await expect(popover).toBeHidden();
    // No IFR word beside the altitude, at the owner's ask: the rules are the
    // Profile card's switch, and the altitude's name says them.
    await expect(page.getByTestId("ifr-flag")).toHaveCount(0);
    // The re-plan's altitude: whole thousands, west of north out of C81
    // (even thousands, 91.179(b)(1)(ii)).
    await expect(why).toHaveAccessibleName(/under IFR, (\d*[02468],000 feet|FL\d[02468]0)/, { timeout: slow(90000) });
    await openProfile(page);
    await expect(popover).toContainText("Minimum IFR Altitude", { timeout: slow(30000) });
    await expect(popover).toContainText("14 CFR 91.179");
    await expect(popover).not.toContainText("14 CFR 91.159");
    // How the floor was found, under its step.
    // How it was chosen, folded under the altitude's figures.
    await popover.getByText("How the Altitude Was Chosen").click();
    await popover.getByRole("button", { name: /Minimum IFR Altitude/ }).click();
    await expect(popover).toContainText("14 CFR 91.177");
    await closeCard(page, "profile-close");
    await expect(page.getByTestId("navlog-ete")).toBeVisible({ timeout: slow(60000) });
    await openSection(page, "Fuel");
    await expect(page.getByTestId("fuel-detail")).toContainText("45 min IFR reserve (14 CFR 91.167)", { timeout: slow(60000) });

    // Kept: the next visit plans under IFR from the start.
    const first = page.waitForRequest((r) => new URL(r.url()).pathname.endsWith("/api/planner/navlog"), { timeout: slow(30000) });
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    expect(new URL((await first).url()).searchParams.get("rules")).toBe("ifr");
  },
);

test(
  "under IFR an airway in the route is flown fix by fix, its published MEA the floor, and filed between its fixes",
  { tag: "@layout" },
  async ({ page, context }) => {
    test.slow();
    await context.grantPermissions(["clipboard-read", "clipboard-write"]);
    // A departure and an arrival picked at the ends, made up: neither field
    // publishes one. Drawn as the planner would answer, with no lines.
    await page.route(
      (url) => /\/api\/planner\/airport\/[^/]+\/procedures\/[^/]+$/.test(url.pathname),
      (route) => {
        const [, , , , airport, , id] = new URL(route.request().url()).pathname.split("/");
        const departure = id === "BAEE1";
        return route.fulfill({
          json: {
            airport,
            kind: departure ? "departure" : "arrival",
            id,
            name: departure ? "BAEE ONE" : "OSHH TWO",
            transition: departure ? "BAE" : "OSH",
            cycle: "261001",
            stale: false,
            lines: [],
            holds: [],
            fixes: [],
          },
        });
      },
    );
    // IFR, and the legs point to point: no chart read for checkpoints.
    await page.addInitScript(() => {
      const kept = JSON.parse(localStorage.getItem("wingtip.preferences") ?? '{"state":{},"version":0}');
      localStorage.setItem(
        "wingtip.preferences",
        JSON.stringify({ ...kept, state: { ...kept.state, flightRules: "ifr", waypoints: false } }),
      );
    });
    // Milwaukee's VOR to Oshkosh's along V191, by its fix CORIR, then
    // Appleton.
    await page.goto("/app/plan?dep=C81&dest=KATW&stops=BAE,V191,OSH&procs=C81:BAEE1:BAE,KATW:OSHH2:OSH");
    await settle(page);
    await openPanel(page);
    await openNavLog(page);
    const log = page.getByRole("table", { name: /Navigation log from/i });
    await expect(log).toContainText("CORIR");
    await expect(log).toContainText("OSH");
    // The airway and its published altitudes on the rail where it is
    // joined, as a paper IFR log's route column has them. They come with
    // the planner's IFR nav log, which the 90 s are for: the rows' idents
    // are the route's, drawn from the course while each leg still says
    // "Working out" (FigureWait), so waiting on CORIR left the nav log the
    // default 30 s (the night's run 47386957178, mobile: CORIR in, the
    // navlog request still open when the airway's wait ran out).
    await expect(log.getByTestId("navlog-airway").first()).toContainText(/^V191 · (GNSS )?MEA [\d,]+/, { timeout: slow(90000) });
    await closeNavLog(page);
    await controlsInSight(page);
    const why = page.getByTestId("altitude-why");
    // Whole thousands, but either parity: the group names the highest leg,
    // and the route turns east of north on its last leg (OSH to KATW, about
    // 009 magnetic), where 91.179(b)(1)(i) wants odd thousands -- the
    // fastest plan climbs to 5,000 there when the live winds favour it, so
    // the name is 4,000 or 5,000 by the day's winds. The even thousands of
    // the legs west of north are checked on the filed level below, which is
    // the first leg's.
    await expect(why).toHaveAccessibleName(/under IFR, (\d+,000 feet|FL\d\d0)/, { timeout: slow(90000) });
    await openProfile(page);
    const popover = page.getByTestId("profile-card");
    // How it was chosen, folded under the altitude's figures.
    await popover.getByText("How the Altitude Was Chosen").click();
    await popover.getByRole("button", { name: /Minimum IFR Altitude/ }).click();
    await expect(popover).toContainText(/Along V191 from BAE the published MEA, [\d,]+ ft/);
    await closeCard(page, "profile-close");

    // Not while filing is not offered (FILING_OFFERED).
    if (!FILING_OFFERED) return;
    // The flight plan's form (FAA Form 7233-4): the airway between the
    // fixes it is joined and left at, the departure and the arrival picked
    // at its ends, the level in hundreds of feet.
    await openTab(page, "Brief");
    await openSection(page, "Flight Plan");
    const form = page.getByTestId("flight-plan");
    await expect(form.getByTestId("flight-plan-route")).toContainText("BAEE1 BAE V191 OSH OSHH2", { timeout: slow(30000) });
    await expect(form.getByTestId("flight-plan-rules")).toContainText("IFR");
    await expect(form.getByTestId("flight-plan-level")).toContainText(/A\d[02468]0/);
    await expect(form.getByTestId("flight-plan-speed")).toContainText(/N0\d{3}/);
    await expect(form.getByTestId("flight-plan-destination")).toContainText("KATW");
    // C81 has no four-letter indicator.
    await expect(form.getByTestId("flight-plan-departure")).toContainText("DEP/C81");
    await form.getByTestId("flight-plan-copy-route").click();
    await expect(page.locator('[data-slot="toast"]').filter({ hasText: "Copied" })).toBeVisible();
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe("BAEE1 BAE V191 OSH OSHH2");
  },
);

// The journey that walks the real stack (@e2e), not the HARs.
test.describe(() => {
  test.use({ har: false });
  test(
    "a SID and a STAR typed among the route's points are picked as its departure and arrival, by their transitions",
    { tag: ["@smoke", "@e2e"] },
    async ({ page }) => {
      // The planner's own procedures, unstubbed (the test-quality audit,
      // round 2): a pair whose CIFP publishes both -- Minneapolis's ZMBRO1
      // departure by its BRIBE transition and O'Hare's MADII7 arrival by its
      // KOHLL transition (FAA CIFP, FAACIFP18's KMSP SID and KORD STAR
      // records; MADII7's read from the CI stack's cycle 261029). Not JVL1,
      // O'Hare's arrival named for the Janesville VOR: a typed route's
      // procedure is four or five letters and its number (the engine's
      // route_procedures), so a three-letter one is read as a point.
      await page.goto("/app/plan");
      await settle(page);
      await emptyPlan(page);
      const field = page.getByTestId("route-type");
      await field.fill("KMSP ZMBRO1 BRIBE KOHLL MADII7 KORD");
      await field.press("Enter");
      // The points without the two, the two the fields' procedures.
      await expect(page).toHaveURL(/[?&]dep=KMSP(&|$)/);
      await expect(page).toHaveURL(/[?&]dest=KORD(&|$)/);
      await expect(page).toHaveURL(/[?&]stops=BRIBE(%2C|,)KOHLL(&|$)/);
      await expect
        .poll(() => new URL(page.url()).searchParams.get("procs")?.split(",").sort().join(","), { timeout: slow(30_000) })
        .toBe("KMSP:ZMBRO1:BRIBE,KORD:MADII7:KOHLL");
    },
  );
});

/** Under IFR, with the planner's alternate answer stubbed (the TAFs are the
 *  day's; its fuel is not): the nav logs asked, by the alternate each
 *  carried. Each alternate test below sets up its own. */
async function ifrAlternateStubbed(page: Page) {
  await page.addInitScript(() => {
    const kept = JSON.parse(localStorage.getItem("wingtip.preferences") ?? '{"state":{},"version":0}');
    localStorage.setItem(
      "wingtip.preferences",
      JSON.stringify({ ...kept, state: { ...kept.state, flightRules: "ifr", waypoints: false } }),
    );
  });
  const madison = {
    ident: "KMSN",
    approach: true,
    precision: true,
    minimums: { ceiling_ft: 600, visibility_sm: 2 },
    alternate_minimums_url: null,
    ceiling_ft: 2500,
    visibility_sm: 6,
    taf: "TAF KMSN ...",
    good: true,
    meets_standard: true,
    reasons: [],
    distance_nm: 230.4,
  };
  await page.route(
    (url) => url.pathname.endsWith("/api/planner/alternate"),
    (route) => {
      const filed = new URL(route.request().url()).searchParams.get("alternate");
      return route.fulfill({
        json: {
          destination: {
            ident: "KDLH",
            approach: true,
            ceiling_ft: 1500,
            visibility_sm: 4,
            taf: "TAF KDLH ...",
            required: true,
            reasons: ["The TAF has a 1,500 ft ceiling within an hour of the ETA: under 2,000 ft."],
          },
          alternate: filed === "KMSN" ? madison : null,
          suggestions: [madison],
        },
      });
    },
  );
}

test("under IFR the Weather tab says whether an alternate is needed and files one with a tap", async ({ page }) => {
  await ifrAlternateStubbed(page);
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openPanel(page);
  await openTab(page, "Weather");
  await openSection(page, "Alternate");
  const section = page.getByTestId("alternate");
  await expect(section.getByTestId("alternate-destination")).toContainText("An alternate is required", { timeout: slow(90000) });
  // Its row folds open what is known of it; its File chip files it.
  const refiled = page.waitForRequest((r) => new URL(r.url()).pathname.endsWith("/api/planner/navlog"), { timeout: slow(30000) });
  await section.getByTestId("alternate-file-KMSN").click();
  await expect(page).toHaveURL(/[?&]alternate=KMSN/);
  await expect(section.getByTestId("alternate-filed")).toContainText("Meets 600-2");
  expect(new URL((await refiled).url()).searchParams.get("alternate")).toBe("KMSN");
});

test("under IFR an alternate filed has the fuel fly on to it, and the flight plan carry it", async ({ page }) => {
  await ifrAlternateStubbed(page);
  await page.goto("/app/plan?dep=C81&dest=KDLH&alternate=KMSN");
  await settle(page);
  await openPanel(page);
  await openTab(page, "Weather");
  await openSection(page, "Fuel");
  await expect(page.getByTestId("fuel-detail")).toContainText("on to KMSN", { timeout: slow(90000) });
  // And the flight plan's alternate (item 16), where filing is offered.
  if (!FILING_OFFERED) return;
  await openTab(page, "Brief");
  await openSection(page, "Flight Plan");
  await expect(page.getByTestId("flight-plan-alternate")).toContainText("KMSN");
});
