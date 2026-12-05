import { test, expect, NOON } from "./test";
import {
  openRoute,
  closeCard,
  closeNavLog,
  controlsInSight,
  expectDrawerOpen,
  grabberTo,
  navLogSheet,
  openNavLog,
  openProfile,
  openSection,
  openTab,
  settle,
  sideDrawer,
  sheetFoot,
  slow,
  openPanel,
  loadingToasts,
  toastSaying,
} from "./helpers";
import { pickAirplane } from "./startState";
import { departTime, fillTime } from "./ariaFields";

test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

/**
 * What the nav log is computed from: the altitude plans and a pilot's own altitude, a departure time's winds and ETAs, and the airplane
 * picked in the drawer's header.
 */

test(
  "plan page: the nav log's altitude opens the planner's own reasoning, and the briefing's Cruise Altitude section carries the same steps",
  { tag: ["@smoke", "@e2e", "@layout"] },
  async ({ page }) => {
    // Three re-plans, each allowed 30 s below, inside the default 30 s for the whole test: 18 s on a quiet machine, and past the limit in a
    // full run, where the other workers are asking the planner too.
    test.slow();
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await openPanel(page);
    // The sections start closed: the altitude is in the nav log's own.
    await openTab(page, "Nav Log");
    // The cruising altitude arrives with the nav log stream, after the
    // checkpoints: beside the airplane, the figure in feet to type over, and
    // the profile's button after it (the owner's pick, 2026-10-20).
    await controlsInSight(page);
    const why = page.getByTestId("altitude-why");
    const input = page.getByTestId("altitude-input");
    await expect(why).toHaveAccessibleName(/\d,\d{3} feet|FL\d{3}/, { timeout: slow(60000) });
    // Hundreds of feet after "FL", at the owner's pick: FL045 for 4,500 ft.
    await expect(input).toHaveValue(/^\d{3}$/);
    await openProfile(page);
    // The Profile card: the side view with its slider, the Altitude Advisor
    // under it (Fastest marked), the flight rules, and how it was chosen, folded.
    const popover = page.getByTestId("profile-card");
    await expect(popover).toBeVisible();
    const wheel = popover.getByRole("slider", { name: "Cruise altitude" }); // the stock Slider, a step each altitude
    await expect(wheel).toHaveAttribute("aria-valuetext", /feet, .*(terrain|clear).*Fastest/);
    await expect(popover.getByTestId("mini-profile")).toBeVisible();
    const advisor = popover.getByTestId("altitude-advisor");
    await expect(advisor.locator("[data-flown]")).toContainText(/\d+[hm]\b/); // its time, fuel and wind
    await expect(popover).toContainText("Floor");
    await expect(popover).toContainText("Ceiling");
    await expect(popover).toContainText("14 CFR 91.159");
    await expect(popover).toContainText("Checked as well");
    // A step down the slider, as VoiceOver steps it: a preview, nothing
    // planned till Set flies it, its plan's or as the pilot's own.
    const feetOf = async () => Number((await wheel.getAttribute("aria-valuetext"))!.replace(/ feet.*$/, "").replace(/,/g, ""));
    const was = await feetOf();
    await wheel.focus();
    await page.keyboard.press("ArrowDown");
    await expect.poll(feetOf).toBeLessThan(was);
    await expect(page).not.toHaveURL(/[?&](altitude_ft|altitude_choice)=/);
    await popover.getByTestId("altitude-set").click();
    await expect(page).toHaveURL(/[?&](altitude_ft|altitude_choice)=/, { timeout: slow(10000) });
    await closeCard(page, "profile-close");
    await expect(popover).toBeHidden(); // kept, closed, between openings (CardLayer's `open`)

    // An altitude typed beside the airplane, three figures of hundreds of
    // feet: the whole log at it. Cleared first, as a pilot types over it: the
    // wheel's step can leave the field showing 035 already (3,000 ft asked,
    // flown at 3,500 at each leg's nearest legal altitude), and a fill of the
    // same figure types nothing.
    await input.fill("");
    await input.fill("035");
    await input.press("Enter");
    await expect(page).toHaveURL(/[?&]altitude_ft=3500/);
    await expect(why).toHaveAccessibleName(/3,500 feet/, { timeout: slow(30000) });
    // The log at it, where the altitude is reached -- a top of climb's level,
    // or the first leg's ("3,500 ft" in a phone's list, under a desk's Alt).
    await openNavLog(page);
    await expect(navLogSheet(page).getByTestId(/^navlog-(list|table)$/)).toContainText(/3,500/, { timeout: slow(30000) });
    await closeNavLog(page);
    // No altitude box over FPL's list: the altitude is beside the airplane.
    await expect(sideDrawer(page).getByTestId("navlog-scroller")).not.toContainText("Cruise altitude");
    // Back to the default plan from the Advisor's Fastest row: no altitude or choice.
    await openProfile(page);
    await expect(popover).toBeVisible();
    await popover.getByTestId("altitude-advisor-row").filter({ hasText: "Fastest" }).click();
    await expect(page).not.toHaveURL(/[?&]altitude_ft=/, { timeout: slow(10000) });
    await expect(page).not.toHaveURL(/[?&]altitude_choice=/);
    await closeCard(page, "profile-close");
    // Planned again as the plan, whatever its altitude: with CI's winds
    // Fastest cruises at the very 3,500 ft typed above, so the figure alone
    // cannot tell the two apart -- the plan's name in the Brief can.
    await expect(why).toHaveAccessibleName(/\d,\d{3} feet|FL\d{3}/, { timeout: slow(30000) });

    // The Brief's Cruise Altitude section carries the same steps, the plan
    // flown first with its time and fuel, and says the floor and the
    // ceiling once each, with their reasons (the owner's pick of the
    // redesign): there is no list over the steps that said them again.
    const drawer = sideDrawer(page);
    await openTab(page, "En Route"); // the Brief pulled up first: half way, its pages' cards are under its foot
    await openSection(page, "Cruise Altitude");
    const cruise = drawer.locator('[data-title="Cruise Altitude"]');
    await expect(cruise).toBeVisible();
    await expect(cruise.getByText("14 CFR 91.159")).toBeVisible();
    const steps = cruise.getByTestId("altitude-steps").getByRole("button");
    await expect(steps.first()).toContainText(/^Fastest plan.+(\d+h( \d+m)?|\d+m) · [\d.]+ gal$/);
    await expect(steps.nth(1)).toContainText(/^FloorTerrain and obstacles, with margin[\d,]+ ft$/);
    await expect(cruise.getByText(/^(Floor|Ceiling)\b/)).toHaveCount(2);
    await expect(cruise).not.toContainText("How it was chosen");
  },
);

test(
  "plan page: a departure time gives every checkpoint its time, and the nav log's line the arrival",
  { tag: "@layout" },
  async ({ page }) => {
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await openPanel(page);
    await openTab(page, "Nav Log");
    const table = page.getByRole("table", { name: /Navigation log from/i });
    const times = table.getByTestId("navlog-row-eta");

    // The day after tomorrow at 15:00 in the browser's own zone: always
    // more than 18 hours out, so the 24-hour winds product, and daytime
    // in Chicago whether the browser keeps UTC (a test container) or
    // Central time, so the day reserve.
    const when = new Date(NOON);
    when.setDate(when.getDate() + 2);
    when.setHours(15, 0, 0, 0);
    const pad = (n: number) => String(n).padStart(2, "0");
    const isoDay = `${when.getFullYear()}-${pad(when.getMonth() + 1)}-${pad(when.getDate())}`;
    // The date picker: the day from React Aria's calendar in its popover (the next month's, when the day
    // after tomorrow falls there), then the time in the box beside it. No native datetime-local control.
    expect(await page.locator('input[type="datetime-local"]').count()).toBe(0);
    await controlsInSight(page);
    await openRoute(page);
    await page.getByTestId("depart-date").click();
    // React Aria's calendar, an application to a reader (its arrow keys).
    const calendar = page.getByRole("application", { includeHidden: true });
    await expect(calendar).toBeVisible();
    const day = calendar.locator(`[data-day="${isoDay}"]:not([data-outside-month])`);
    // The calendar's own Next, by its slot: React Aria keeps a second, hidden
    // "Next" for screen readers, which the role and name alone also find.
    if ((await day.count()) === 0) await calendar.locator('[slot="next"]').click();
    await day.click();
    await expect(page).toHaveURL(/[?&]depart=/);
    // The time under the calendar, and Done.
    await fillTime(await departTime(page), "15:00");
    await page.getByTestId("depart-done").click();
    await expect(calendar).toHaveCount(0);
    await expect(page.getByTestId("depart-date")).toContainText("15:00");
    // The nav log, in its sheet: the departure row's time is the departure
    // itself.
    await openNavLog(page);
    await expect(times.first()).toHaveText("15:00");
    // The route's figures say where it lands, the time en route
    // (the owner's "To, Dist, ETE"; its fuel is the timeline's gauges' and the nav log's).
    await expect(page.getByTestId("navlog-to")).toHaveText("KDLH");
    await expect(page.getByTestId("navlog-ete")).toHaveText(/^(\d+h( \d+m)?|\d+m)$/);
    // Every later row has a time once its leg is in.
    await expect.poll(async () => (await times.last().textContent())?.trim(), { timeout: slow(60000) }).toMatch(/^\d\d:\d\d$/);
    await closeNavLog(page);
    // The time en route tapped, the arrival in its place, and back.
    await page.getByTestId("ete-eta-toggle").click();
    await expect(page.getByTestId("navlog-eta")).toHaveText(/^\d\d:\d\d$/);
    await page.getByTestId("ete-eta-toggle").click();
    await expect(page.getByTestId("navlog-ete")).toHaveText(/^(\d+h( \d+m)?|\d+m)$/);
    // Held, the figure says what it is (its name is plain text, #601), and
    // the release is not a tap: the time en route stays.
    await page.getByTestId("ete-eta-toggle").hover();
    await page.mouse.down();
    const words = page.getByTestId("explain-popover");
    await expect(words).toContainText("Estimated Time En Route");
    await page.mouse.up();
    await expect(words).toContainText("FAA-H-8083-25C");
    await expect(page.getByTestId("navlog-ete")).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(words).toHaveCount(0);
    // And the fuel check, against the stock C172's 40 usable gallons, with
    // the day reserve for a mid-afternoon flight: the figure's alone now,
    // no line under the route (the owner's "Remove fuel required at the
    // bottom of arrival"), and in full in the Brief.
    await expect(page.getByTestId("fuel-check")).toHaveCount(0);
    await openTab(page, "Preflight"); // the Brief pulled up first, as above
    await openSection(page, "Fuel");
    const detail = page.getByTestId("fuel-detail");
    await expect(detail.locator("[data-slot=item]", { hasText: "Usable Fuel" })).toContainText("40 gal");
    await expect(detail).toContainText("30 min day reserve");
  },
);

test("plan page: the nav log is computed for an airplane the pilot picks in its own header", { tag: "@layout" }, async ({ page }) => {
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  // All the way up, which the address keeps (`view`), for the reload below.
  await grabberTo(page, "full");
  await controlsInSight(page);
  // A field as the altitude's is (the owner's "N-number should look
  // similar to altitude"), empty with no airplane picked: no stock profile
  // is a choice (the owner's "Why is it showing C172?").
  const picker = page.getByTestId("aircraft-input");
  await expect(picker).toBeVisible();
  // Empty, the stock field's placeholder: the N and five blanks, the five
  // places an N-number has, the field as wide as five characters (the
  // owner, 2026-10-27 and 2026-11-04); the N kept in the text once a number
  // is typed.
  await expect(picker).toHaveValue("");
  await expect(picker).toHaveAttribute("placeholder", "_____");
  await expect(picker).toHaveAccessibleName("Airplane, N-number: none picked; pick one for times and fuel");
  // An N-number typed is added at once, its type looked up behind it (the
  // owner's "You can do the lookup in the background") -- here a made-up
  // Archer, flown on its type's profile once the registry answers -- and
  // the field's end a button to its card.
  await page.route(
    (url) => url.pathname.endsWith("/traffic/registered"),
    (route) => route.fulfill({ json: { n_number: "N181PA", mode_s_hex: "A1B2C3", manufacturer: "Piper", model: "PA-28-181", year: 1999 } }),
  );
  await picker.fill("N181PA");
  await picker.press("Enter");
  await expect(picker).toHaveValue("181PA");
  // No card button at its end since the owner's "we don't need the info
  // for n number" (2026-10-27).
  await expect(page.getByTestId("aircraft-card-button")).toHaveCount(0);
  // Remembered per browser: the same airplane with the plan opened
  // again from its address -- on which the drawer is already open, since
  // the address kept it all the way up. (A reload forgets the route:
  // features/shell/freshLoad.)
  await grabberTo(page, "full");
  await page.goto(page.url());
  await settle(page);
  await expectDrawerOpen(page);
  await controlsInSight(page);
  await expect(page.getByTestId("aircraft-input")).toHaveValue("181PA");
});

test(
  "plan page: no legal altitude is the route's own problem: its chip says so at rest, and a mark beside the Nav Log opens to why and the two ways on",
  { tag: "@layout" },
  async ({ page }) => {
    // The planner's answer for Chicago to Las Vegas in a 172, without the
    // minutes of terrain and winds it takes to reach it.
    await page.route(
      (url) => url.pathname.startsWith("/api/planner/navlog"),
      (route) =>
        route.fulfill({
          status: 200,
          contentType: "application/x-ndjson",
          body:
            [
              { type: "stage", detail: "Planning cruise altitudes…" },
              {
                type: "error",
                retry: false,
                detail: "No legal VFR cruising altitude 830-858 nm along the route",
                brief: "Aircraft ceiling restricts mountainous flying",
                reasons: [
                  "The terrain and obstacles there need 10,600 ft.",
                  "The first westbound VFR altitude above that is 12,500 ft.",
                  "The aircraft's service ceiling stops at 11,700 ft.",
                ],
                advice: "Route around the high ground, or set a cruise altitude of your own to plan it anyway.",
              },
            ]
              .map((m) => JSON.stringify(m))
              .join("\n") + "\n",
        }),
    );
    await page.goto("/app/plan?dep=C81&dest=KDLH");

    // The route says so in its own altitude (no tab to mark since the one
    // search, 2026-11-09): nothing over the map.
    await controlsInSight(page);
    await expect(page.getByTestId("altitude-why")).toHaveAccessibleName(/no legal altitude/, { timeout: slow(30000) });
    await expect(page.locator("[data-problem-banner]")).toHaveCount(0);
    await expect(toastSaying(page, "No legal")).toHaveCount(0);
    // The figures at half, under its profile (on a phone the pill is the
    // one row since the fixed snap points): the book's time, marked "≈".
    await grabberTo(page, "half");
    await expect(sheetFoot(page).getByTestId("navlog-ete")).toHaveText(/^≈/);

    // All the way up: the cruising altitude's chip red, and no line under
    // the route.
    await grabberTo(page, "full");
    // The figures stay, the book's marked "≈", where why stood in their
    // place in red; why is the Brief's, its Go / No-Go's altitude red.
    await expect(sheetFoot(page).getByTestId("navlog-ete")).toHaveText(/^≈/);
    await openTab(page, "Brief");
    const altitude = sideDrawer(page).getByTestId("verdict-altitude");
    await expect(altitude).toHaveAttribute("data-finding", "stop");
    await expect(altitude).toContainText("Aircraft ceiling restricts mountainous flying");
    await openTab(page, "Nav Log");
    await controlsInSight(page);
    const mark = page.getByTestId("altitude-why");
    await expect(mark).toHaveAccessibleName(/no legal altitude/);
    await expect(page.getByTestId("altitude-input")).toHaveValue("");
    const problem = page.getByTestId("route-problem");
    await expect(problem).toHaveCount(0);
    // By its slot: on a phone the chip's sheet hides the page from the
    // accessibility tree, and a role lookup with it.
    const navLog = sideDrawer(page).getByTestId("navlog-scroller");

    // A tap on the mark: where, why as a list -- with no Try again, which
    // would only say the same -- and the section left as it was.
    await openProfile(page);
    await expect(problem).toContainText("No legal VFR cruising altitude 830-858 nm along the route");
    await expect(problem.getByRole("listitem")).toHaveText([
      "The terrain and obstacles there need 10,600 ft.",
      "The first westbound VFR altitude above that is 12,500 ft.",
      "The aircraft's service ceiling stops at 11,700 ft.",
    ]);
    await expect(problem.getByRole("button", { name: "Try Again" })).toHaveCount(0);
    await expect(navLog).toBeAttached();
    await expect(sideDrawer(page).getByTestId("brief-card")).toHaveCount(0);

    // An altitude of the pilot's own, typed beside the airplane: planned
    // anyway, at it.
    await closeCard(page, "profile-close");
    // The plan at that altitude, whole: its nav log's stream read to its end.
    const planned = page.waitForResponse(
      (r) => new URL(r.url()).pathname.endsWith("/navlog") && new URL(r.url()).searchParams.get("altitude_ft") === "12500",
    );
    await page.getByTestId("altitude-input").fill("125");
    await page.getByTestId("altitude-input").press("Enter");
    await expect(page).toHaveURL(/[?&]altitude_ft=12500/);

    // Or a stop: the one search asked for it, as the timeline's Add a Stop
    // asks (decision 0047, useRouteListEdit's typeStopAt). Once planned again
    // at that altitude, whole: the problem goes and comes back as the plan's
    // stages come in, and a tap while it was gone found nothing.
    await (await planned).finished();
    await expect(loadingToasts(page)).toHaveCount(0, { timeout: slow(30000) });
    await openProfile(page);
    await problem.getByTestId("unflyable-add-stop").click();
    const search = page.getByTestId("search-airports");
    await expect(search).toBeFocused();
    await expect(search).toHaveAccessibleName("Search airports and waypoints");
  },
);
