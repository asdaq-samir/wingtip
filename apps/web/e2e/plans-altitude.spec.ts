import { test, expect } from "./test";
import { controlsInSight, openProfile, settle, slow, openPanel } from "./helpers";
import { pickAirplane } from "./startState";
import { heldAnswer } from "./pacing";
// The planner's answers from recordings (e2e/recorded), not the stack's: every recorded route, field and search, and the dry run's asks.
// Not for the tests of an altitude the pilot sets: the recorded nav log is
// the planned cruise's, whatever altitude the page asks it for. Those take
// each ask as it was recorded at that altitude, 5,500 and 7,500 ft
// (recorded/asks.json and streams.json, e2e/noStack.ts), but the briefing
// from the route's own recording: its ask depends on the page's pace, not the altitude. It is
// asked with the ETE alone when the nav log's legs come more than
// useRouteBriefing's 250 ms after its totals, as on run 47046279861's
// four-browser runner, and with the legs too when they come sooner; only
// the second was recorded, so the first failed the test as unrecorded.
const OWN_ALTITUDE = ["plan page: an altitude of the pilot's own", "an altitude typed is the field's at once"];
test.beforeEach(async ({ planner }, info) => {
  if (OWN_ALTITUDE.some((title) => info.title.startsWith(title))) return planner.briefingAs(() => {});
  await planner.routes();
  await planner.dryRun();
});

test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

test("plan page: Class B is always planned through, said with its clearance, with no switch", { tag: "@layout" }, async ({ page }) => {
  // The owner (2026-11-17): no Class B setting, planned through it with the
  // clearance (14 CFR 91.131); the planner has no switch to send, and the
  // way round it is one of the Routes (route-line.spec). The planner's own
  // plan, with a Class B on the side view at its altitude.
  let asked: string | null = "unasked";
  await page.route(
    (url) => url.pathname.endsWith("/planner/navlog"),
    async (route) => {
      asked = new URL(route.request().url()).searchParams.get("class_b_clearance");
      await route.continue();
    },
  );
  await page.route(
    // The side view's own answer, not its weather's (/route-profile/weather,
    // which has no airspace to add to).
    (url) => url.pathname.endsWith("/planner/route-profile"),
    async (route) => {
      const response = await route.fetch();
      const profile = await response.json();
      profile.airspace = [
        ...profile.airspace,
        { name: "CHICAGO CLASS B", class: "B", from_nm: 0, to_nm: 20, floor_ft: 0, ceiling_ft: 18000 },
      ];
      await route.fulfill({ response, json: profile });
    },
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await controlsInSight(page);
  await expect(page.getByTestId("altitude-why")).toHaveAccessibleName(/feet|FL/, { timeout: slow(60000) });
  expect(asked).toBeNull();
  await openProfile(page);
  await expect(page.getByTestId("class-b-accepted")).toContainText("Through Chicago Class B: clearance needed");
  await expect(page.getByTestId("avoid-class-b")).toHaveCount(0);
  await expect(page.getByRole("button", { name: /Class B/ })).toHaveCount(0);
});

test("plan page: no legal altitude's own altitude field takes a tap", { tag: "@layout" }, async ({ page }) => {
  // Beside the airplane: a tap on the field is the field's, its keyboard
  // coming up.
  await page.route(
    (url) => url.pathname.startsWith("/api/planner/navlog"),
    (route) =>
      route.fulfill({
        status: 200,
        contentType: "application/x-ndjson",
        body:
          JSON.stringify({
            type: "error",
            retry: false,
            detail: "No legal VFR cruising altitude 830-858 nm along the route",
            reasons: ["The terrain and obstacles there need 10,600 ft."],
            advice: "Route around the high ground.",
          }) + "\n",
      }),
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await controlsInSight(page);
  await expect(page.getByTestId("altitude-why")).toHaveAccessibleName(/no legal altitude/, { timeout: slow(30000) });
  const field = page.getByTestId("altitude-input");
  await expect(field).toBeVisible();
  await expect
    .poll(
      async () => {
        const box = (await field.boundingBox())!;
        return page.evaluate(([x, y]) => (document.elementFromPoint(x, y) as HTMLElement | null)?.dataset.testid ?? null, [
          box.x + box.width / 2,
          box.y + box.height / 2,
        ] as [number, number]);
      },
      { timeout: 5000 },
    )
    .toBe("altitude-input");
  await field.click();
  await expect(field).toBeFocused();
});

test(
  "plan page: an altitude of the pilot's own that breaks a rule is flown as set and warned, with the rule, beside the airplane",
  { tag: "@layout" },
  async ({ page }) => {
    // C81 to KDLH is westbound: 5,500 ft, well over 3,000 ft above the
    // ground, is an eastbound altitude (14 CFR 91.159).
    await page.goto("/app/plan?dep=C81&dest=KDLH&altitude_ft=5500");
    await settle(page);
    await controlsInSight(page);
    const chip = page.getByTestId("altitude-why");
    await expect(chip).toHaveAccessibleName(/5,500 feet.*caution/, { timeout: slow(60000) });
    await expect(page.getByTestId("route-profile-count")).toBeVisible(); // on the Profile's button, the altitude pill's end (ProfilePillButton)
    await openProfile(page);
    const cautions = page.getByTestId("own-altitude-cautions");
    await expect(cautions).toContainText("5,500 ft C81 → KDLH");
    await expect(cautions).toContainText("flies even thousands plus 500: fly 4,500 or 6,500 ft"); // one line (b4693a549)
    await expect(cautions).toContainText("(14 CFR 91.159)");
  },
);

test(
  "an altitude typed is the field's at once: with no route, kept for the route to come; with one, before its log is planned again",
  { tag: "@layout" },
  async ({ page }) => {
    // The owner's asks ("it's not letting me enter altitude if no route is
    // there"; "as soon as I enter a new altitude, it should not let me
    // wait"): the figure went blank with no route, and back to the one
    // before, "Planning altitudes…" over it, while the log was planned anew.
    test.slow();
    await page.goto("/app/plan");
    await settle(page);
    await controlsInSight(page);
    const field = page.getByTestId("altitude-input");
    await field.fill("55");
    await field.press("Enter");
    await expect(page).toHaveURL(/[?&]altitude_ft=5500/);
    await expect(field).toHaveValue("055");

    // A route planned, then another altitude: the planner's answer held
    // back, the field at it all the while, and nothing said to wait on.
    // Planned means its 5,500 ft log in whole, not the field's figure,
    // which is the pilot's own from the address before any log is: what is
    // kept on screen through a re-plan is the log there was (usePlan's
    // `held`), and with none in yet "Planning…" is still true. On CI's
    // mobile run 46518095031 the log took over 8 s, the altitude was typed
    // before it was in, and the toast stayed for the held answer.
    const logged = page.waitForEvent("requestfinished", {
      predicate: (request) => {
        const url = new URL(request.url());
        return (
          url.pathname.endsWith("/navlog") &&
          url.searchParams.get("altitude_ft") === "5500" &&
          url.searchParams.get("checkpoints") === "true"
        );
      },
      timeout: slow(60000),
    });
    await page.goto("/app/plan?dep=C81&dest=KDLH&altitude_ft=5500");
    await settle(page);
    await controlsInSight(page);
    await expect(page.getByTestId("altitude-why")).toHaveAccessibleName(/5,500 feet/, { timeout: slow(60000) });
    await logged;
    await expect(page.locator("[data-slot=toast][data-type=loading]")).toHaveCount(0);
    const planned = heldAnswer();
    // Let go to the next handler (fallback), not to the network (continue):
    // with no stack, continue() skips the context's recordings and reaches
    // e2e/noStackServer.ts, which answers any C81 to KDLH nav log with the
    // route's own recording, its cruise the planner's pick, 3,500 ft, whatever
    // altitude was asked (stress run 47257580384: the 7,500 ft ask answered
    // "fastest", the chip at 3,500 ft once it was in). Its 7,500 ft
    // recording is the planner's own answer to it (recorded/streams.json).
    await page.route(
      (url) => url.pathname.endsWith("/navlog") && url.searchParams.get("altitude_ft") === "7500",
      async (route) => {
        await planned.until;
        await route.fallback().catch(() => {});
      },
    );
    await field.fill("75");
    await field.press("Enter");
    await expect(field).toHaveValue("075", { timeout: 1000 });
    await expect(page.locator("[data-slot=toast][data-type=loading]")).toHaveCount(0);
    planned.release();
    await expect(page.getByTestId("altitude-why")).toHaveAccessibleName(/7,500 feet/);
  },
);

test(
  "the altitude's figures are taken whole as it is tapped, typed after the pill's own FL-, and flown as the field is left",
  { tag: "@layout" },
  async ({ page }) => {
    // The FPL audit's A6 (2026-11-08): the caret fell between "FL" and "-",
    // and iOS's number pad has no Return, so a new altitude was a tap, three
    // deletes, three figures and a tap elsewhere.
    await page.goto("/app/plan?dep=C81&dest=KDLH");
    await settle(page);
    await openPanel(page);
    await controlsInSight(page);
    const input = page.getByTestId("altitude-input");
    await expect(input).toHaveValue(/^\d{3}$/, { timeout: slow(60000) });
    // "FL-" the pill's own black letters before the field (the owner, 2026-11-19).
    await expect(page.getByTestId("altitude-group")).toContainText("FL-");
    await input.click();
    await expect
      .poll(() => input.evaluate((el: HTMLInputElement) => [el.selectionStart, el.selectionEnd, el.value.length]))
      .toEqual([0, 3, 3]);
    await page.keyboard.type("075");
    await expect(input).toHaveValue("075");
    // Left by the keyboard's own ✓ (no Done of ours since 2026-11-19).
    await input.blur();
    await expect(page).toHaveURL(/[?&]altitude_ft=7500(&|$)/, { timeout: slow(10000) });
    await expect(input).not.toBeFocused();
  },
);
