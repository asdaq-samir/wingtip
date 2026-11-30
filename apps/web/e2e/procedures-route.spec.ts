import { test, expect } from "./test";
import { cardClose, grabberTo, openTab, settle, settled, sideDrawer, slow, openRoute, typeRoute } from "./helpers";
import { tapMarkApart } from "./marks";
import { pickAirplane } from "./startState";
import { LIST, DRAWN, toggleFixes, unfoldProcedure } from "./procedureStubs";
import { hold } from "./pacing";
// The planner's answers from recordings (e2e/recorded), not the stack's: every recorded route, field and search.
// Not for the time a procedure adds: the recorded nav log is the route's
// without one, whatever procedure the page asks it with.
test.beforeEach(async ({ planner }, info) => {
  if (info.title.startsWith("a procedure picked lengthens the plan")) return;
  await planner.routes();
});

test.beforeEach(({ page }) => pickAirplane(page)); // its figures read (the setup picks none)

test.describe("on the owner's phone's width, to a finger", () => {
  // A finger's 17-point words (pointer: coarse), on 393 points.
  test.use({ hasTouch: true, isMobile: true, viewport: { width: 393, height: 695 } });

  test("a pull-down opens on a finger's lift, not its touch, so a scroll begun on it opens nothing", async ({ page }) => {
    test.skip(test.info().project.name !== "mobile", "a phone's finger");
    await page.goto("/app/plan?dep=C81&dest=ORD");
    await settle(page);
    await openTab(page, "Nav Log");
    await openRoute(page);
    const trigger = page.locator("[data-testid=procedure-kind][data-kind=approach]");
    await expect(trigger).toBeVisible({ timeout: slow(20000) });
    // Once it has stopped moving: the route's rows coming in, the runway
    // picked into the wind and its line folding move it down the list, and
    // a touch's lift where it no longer is was no tap (a flake on
    // 48a36f99 as well, one run in two).
    let last = "";
    await expect
      .poll(
        async () => {
          const at = JSON.stringify(await trigger.boundingBox());
          const still = at === last;
          last = at;
          return still;
        },
        { timeout: slow(30000), intervals: [700] },
      )
      .toBe(true);
    const box = (await trigger.boundingBox())!;
    const x = box.x + box.width / 2,
      y = box.y + box.height / 2;
    // Touched and held, no lift: closed.
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [{ x, y }] });
    await hold(page, 400);
    await expect(page.getByTestId("procedure-menu")).toHaveCount(0);
    // Lifted where it was touched: a tap, open.
    await cdp.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
    await expect(page.getByTestId("procedure-menu")).toBeVisible();
  });

  test("a route with a procedure's chip and three fields stays one line in the route's box, the field past its end taking no line of its own", async ({
    page,
  }) => {
    test.skip(test.info().project.name !== "mobile", "a phone's box");
    // The owner's recording: C81 → its ILS 09 via DLH → KDLH → KRFD, where
    // the empty field after KRFD wrapped onto a second line.
    await page.route(
      (url) => /\/airport\/KDLH\/procedures\/I09/.test(url.pathname),
      (route) => route.fulfill({ json: { ...DRAWN, transition: "DLH" } }),
    );
    await page.goto("/app/plan?dep=C81&stops=KDLH&dest=KRFD&procs=KDLH:I09:DLH");
    await settle(page);
    // Half way, then opened to edit, which raises the sheet all the way up
    // (the one layout: at half the route is folded, its box not drawn).
    await grabberTo(page, "half");
    await typeRoute(page);
    const box = sideDrawer(page).getByTestId("route-box");
    await expect(box.getByTestId("route-procedure")).toBeVisible({ timeout: slow(10000) });
    // Turned from the grouped box, the route wraps over its lines (the
    // owner, 2026-11-22; as tall as its lines since canvas A, 2026-11-23):
    // the field past KRFD ends on KRFD's own line, not one
    // of its own under it.
    const end = (await box.getByTestId("route-type").boundingBox())!;
    const last = (await box.getByRole("button", { name: "Destination KRFD" }).boundingBox())!;
    expect(end.y + end.height).toBeLessThanOrEqual(last.y + last.height + 4);
  });
});

test("a procedure picked lengthens the plan by its path: the time to the field is the flight flown", async ({ page }) => {
  // The owner's word ("Yes"), after the plan said 909 nm to Jacksonville
  // where the dry run flew 1053 by BENKY6 into O'Hare: the planner flies
  // the leg in by the approach picked, its miles more in the figures.
  const figures = async () => {
    await expect(page.getByTestId("navlog-ete")).toHaveText(/^(\d+h( \d+m)?|\d+m)$/, { timeout: slow(120_000) });
    return { ete: (await page.getByTestId("navlog-ete").textContent())! };
  };
  const minutes = (ete: string) => {
    const [, h, m] = /^(?:(\d+)h)? ?(?:(\d+)m)?$/.exec(ete.trim())!;
    return Number(h ?? 0) * 60 + Number(m ?? 0);
  };
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  const straight = await figures();
  // Out to PLANE, south-east of the field, and round onto the final.
  await page.goto("/app/plan?dep=C81&dest=KDLH&procs=KDLH:R27:PLANE");
  await settle(page);
  await expect.poll(async () => minutes((await figures()).ete), { timeout: slow(120_000) }).toBeGreaterThan(minutes(straight.ete));
});

test("an approach can be flown direct to one of its fixes, as ATC sends an airplane, and back as charted", async ({ page }) => {
  // The owner's ask: "the procedures should give the ability to go direct
  // to a fix as told by ATC".
  await page.route(
    (url) => /\/airport\/[^/]+\/procedures/.test(url.pathname),
    (route) => {
      const url = new URL(route.request().url());
      if (url.pathname.endsWith("/KDLH/procedures")) return route.fulfill({ json: LIST });
      if (url.pathname.endsWith("/plate")) return route.fulfill({ status: 404, json: { detail: "none" } });
      if (url.pathname.endsWith("/KDLH/procedures/I09"))
        return route.fulfill({ json: { ...DRAWN, transition: url.searchParams.get("transition") } });
      return route.fulfill({ json: { airport: "C81", cycle: "261001", procedures: [] } });
    },
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH&procs=KDLH:I09:DLH");
  await settle(page);
  await openTab(page, "Nav Log");
  await openRoute(page);
  const kdlh = page.getByTestId("procedures").getByRole("region", { name: "KDLH · Arrive" });
  // A procedure picked, its fixes on the route's line before the field's, its head row folds them, its round button picks another.
  // Folded to its pill on the field's line, unfolded by a tap (the owner, 2026-11-23).
  await unfoldProcedure(kdlh, "approach");
  const approach = kdlh.locator("[data-testid=procedure-rows][data-kind=approach]");
  await expect(approach.getByTestId("procedure-name").locator(":scope > span").first()).toHaveText(/\bILS\b/, { timeout: slow(20000) });
  await expect(kdlh.getByTestId("procedure-rows").getByTestId("fix-branch-row").first()).toBeVisible();
  // Its menu folds its fixes away and back (the owner, 2026-11-25: "do we
  // need the chevrons?"), its pill with none.
  await toggleFixes(approach);
  await expect(approach.getByTestId("fix-branch-row")).toHaveCount(0);
  await toggleFixes(approach);
  await expect(approach.getByTestId("fix-branch-row").first()).toBeVisible();
  await kdlh.locator("[data-testid=procedure-kind][data-kind=approach]").click();
  const menu = page.getByTestId("procedure-menu");
  await expect(menu.getByTestId("procedure-menu-direct")).toContainText("As Charted");
  await menu.getByTestId("procedure-menu-direct").click();
  // The procedure's own fixes, the missed approach's and the runway's not.
  await expect(page.getByTestId("procedure-menu-direct-fix")).toHaveText(["As Charted", "DLH", "OFOFO", "FAKER"]);
  await page.getByTestId("procedure-menu-direct-fix").filter({ hasText: "FAKER" }).click();
  await expect(page).toHaveURL(/[?&]procs=KDLH(%3A|:)I09(%3A|:)DLH(%3A|:)FAKER(&|$)/);
  await settled(sideDrawer(page));
  await openTab(page, "Nav Log");
  await openRoute(page);
  await unfoldProcedure(kdlh, "approach");
  await expect(approach.getByTestId("fix-branch-row").filter({ hasText: "FAKER" })).toContainText("direct to");
  // Back as charted, from its pill.
  await kdlh.locator("[data-testid=procedure-kind][data-kind=approach]").click();
  await menu.getByTestId("procedure-menu-direct").click();
  await page.getByTestId("procedure-menu-direct-fix").filter({ hasText: "As Charted" }).click();
  await expect(page).toHaveURL(/[?&]procs=KDLH(%3A|:)I09(%3A|:)DLH(&|$)/);
});

test("a procedure picked has its fixes on the route's line before its field's, and its fixes are sent direct to or given an altitude from the map", async ({
  page,
}) => {
  // The owner's timeline (2026-11-17, boxed 2026-11-21): a picked procedure
  // is a head row and its fixes on the route's line (option D, 2026-11-21), its menu ProcedureMenu's; its
  // fixes (the git-graph branch of option 4) are the list's read in flight,
  // and on the ground each fix's card from the map.
  await page.route(
    (url) => /\/airport\/[^/]+\/procedures/.test(url.pathname),
    (route) => {
      const url = new URL(route.request().url());
      if (url.pathname.endsWith("/KDLH/procedures")) return route.fulfill({ json: LIST });
      if (url.pathname.endsWith("/plate")) return route.fulfill({ status: 404, json: { detail: "none" } });
      if (url.pathname.endsWith("/KDLH/procedures/I09"))
        return route.fulfill({ json: { ...DRAWN, transition: url.searchParams.get("transition") } });
      return route.fulfill({ json: { airport: "C81", cycle: "261001", procedures: [] } });
    },
  );
  // auth.setup starts every test with the fields open (wingtip.fieldsOpen);
  // here the field's line starts folded, as a pilot's does.
  await page.addInitScript(() => localStorage.removeItem("wingtip.fieldsOpen"));
  await page.goto("/app/plan?dep=C81&dest=KDLH&procs=KDLH:I09:DLH");
  await settle(page);
  await openTab(page, "Nav Log");
  const kdlh = page.getByTestId("procedures").getByRole("region", { name: "KDLH · Arrive" });
  // Out of sight with the field's runways till its line is opened (the
  // owner, 2026-11-23: "Keep the pill hidden like runway").
  await expect(kdlh.locator("[data-testid=procedure-rows]")).toHaveCount(0);
  await unfoldProcedure(kdlh, "approach");
  const box = kdlh.locator("[data-testid=procedure-rows][data-kind=approach]");
  await expect(box.getByTestId("procedure-name").locator(":scope > span").first()).toHaveText("ILS");
  // Unfolded: its name, its kind's chip at the pill's end, a section of KDLH's group under
  // the field's line (the owner, 2026-11-24: "that airport should be the
  // heading"), then a row a fix; no branch of FixBranch's on the timeline.
  await expect(box.locator("[data-testid=procedure-kind][data-kind=approach]")).toHaveText("APCH");
  const head = (await kdlh.getByTestId("timeline-line").boundingBox())!;
  expect((await box.boundingBox())!.y).toBeGreaterThan(head.y);
  await expect(box.getByTestId("fix-branch-row").first()).toBeVisible();
  await expect(kdlh.getByTestId("fix-branch")).toHaveCount(0);
  // FAKER's card from the map: direct to it, then as charted again.
  await grabberTo(page, "peek");
  await tapMarkApart(page, "procedure-fixes", "FAKER", "OFOFO");
  const card = page.getByTestId("fix-card");
  await expect(card).toBeVisible();
  await card.getByTestId("fix-card-direct").click();
  await expect(page).toHaveURL(/[?&]procs=KDLH(%3A|:)I09(%3A|:)DLH(%3A|:)FAKER(&|$)/);
  await expect(card.getByTestId("fix-card-direct")).toContainText("as Charted");
  // And 3,000 to cross it at.
  await card.getByTestId("fix-card-altitude").fill("3000");
  await card.getByTestId("fix-card-set").click();
  await expect(page).toHaveURL(/[?&]cross=FAKER(%3A|:)3000(&|$)/);
  await card.getByTestId("fix-card-charted").click();
  await expect(page).not.toHaveURL(/[?&]cross=/);
  await cardClose(page, "fix-card-close").click();
  await expect(card).toHaveCount(0);
});

test("the destination's hold is added from its menu, no \"+ HOLD\" chip, and its chip then says the hold set, last after the procedures'", async ({
  page,
}) => {
  // The owner, 2026-11-18: a hold chip on the destination's line, after
  // its procedures' ("+ ARR", "+ APCH"); 2026-11-19: "No need for +HOLD",
  // so the chip shows once a hold is set, added from the point's menu's
  // Hold. A leg by distance has no default (AIM 5-3-8: the controller or
  // the chart gives it), so Add Hold waits for it.
  await page.route(
    (url) => /\/airport\/[^/]+\/procedures/.test(url.pathname),
    (route) =>
      route.request().url().includes("/KDLH/procedures")
        ? route.fulfill({ json: LIST })
        : route.fulfill({ json: { airport: "C81", cycle: "261001", procedures: [] } }),
  );
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  await openTab(page, "Nav Log");
  const kdlh = page.getByTestId("procedures").getByRole("region", { name: "KDLH · Arrive" });
  const hold = kdlh.getByTestId("hold-chip");
  await expect(kdlh.getByTestId("procedure-kind").first()).toBeVisible({ timeout: slow(20000) });
  await expect(hold).toHaveCount(0);
  await kdlh.getByTestId("point-menu").click();
  await page.getByTestId("point-menu-hold").click();
  const sheet = page.getByTestId("hold-sheet");
  await expect(sheet).toContainText("Hold at KDLH");
  await sheet.getByTestId("hold-course").fill("270");
  await sheet.getByRole("button", { name: "Distance" }).click();
  await expect(sheet.getByTestId("hold-set")).toBeDisabled();
  await sheet.getByTestId("hold-leg-nm").click();
  await page.getByRole("option", { name: "5 nm" }).click();
  await sheet.getByTestId("hold-set").click();
  await expect(page).toHaveURL(/[?&]holds=KDLH(%3A|:)270(%3A|:)R(%3A|:)5N(%3A|:)2T(&|$)/);
  await expect(hold).toHaveText("Hold 270° R");
  await expect(hold).toHaveAttribute("data-look", "chip");
  // Last, after the procedures' chips, on the Landing card's runway row (the
  // redesign of 2026-11-25, its runway first).
  const order = await kdlh
    .getByTestId("timeline-chips")
    .locator("[data-testid=procedure-kind], [data-testid=hold-chip]")
    .evaluateAll((chips) => chips.map((c) => c.getAttribute("data-testid")));
  expect(order.at(-1)).toBe("hold-chip");
  expect(order.length).toBeGreaterThan(1);
});
