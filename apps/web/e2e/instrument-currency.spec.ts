import { test, expect } from "./test";
import { frontSheet, inSheet, library, openConsole, settled, showTabs } from "./helpers";
import { fillDate } from "./ariaFields";
import { NO_OWN_FIGURES } from "./airplaneMocks";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

/**
 * Instrument currency in the Logbook (14 CFR 61.57(c), (d)): what the
 * gateway reckons from the approaches, holding and tracking logged, said
 * with the window's count, and the last proficiency check given beside
 * it; a flight logged with its approaches sends them. The gateway's
 * answers are stubbed: the rule's arithmetic is CurrencyServiceTest's.
 */

const CURRENCY = {
  dayPassengersUntil: null,
  nightPassengersUntil: null,
  flightReviewOn: null,
  flightReviewUntil: null,
  medicalExpiresOn: null,
  totalHours: 12,
  nightHours: 0,
  crossCountryHours: 4,
  landings: 6,
  flights: 3,
  instrumentCurrentUntil: "2099-07-31",
  instrumentCurrentFrom: null,
  ipcOn: null,
  ipcNeededAfter: "2100-01-31",
  approachesInWindow: 4,
  holdingInWindow: true,
  trackingInWindow: false,
};

test(
  "the Logbook says how far instrument currency runs, logs approaches with a flight, and keeps the IPC's date",
  { tag: "@layout" },
  async ({ page }) => {
    let currency = CURRENCY;
    const logged: Record<string, unknown>[] = [];
    const datesSent: Record<string, unknown>[] = [];
    await page.route(
      (url) => url.pathname === "/api/logbook/currency",
      async (route) => {
        if (route.request().method() === "PUT") {
          const body = route.request().postDataJSON() as Record<string, unknown>;
          datesSent.push(body);
          currency = { ...currency, ipcOn: body.ipcOn as null };
        }
        await route.fulfill({ json: currency });
      },
    );
    await page.route(
      (url) => url.pathname === "/api/logbook",
      async (route) => {
        if (route.request().method() === "POST") {
          logged.push(route.request().postDataJSON() as Record<string, unknown>);
          await route.fulfill({ status: 201, json: { id: 9, ...logged.at(-1) } });
        } else {
          await route.fulfill({ json: [] });
        }
      },
    );
    await page.route(
      (url) => url.pathname === "/api/training",
      (route) => route.fulfill({ json: { experience: [], knowledgeTestCodes: [], endorsements: [], lessons: [] } }),
    );

    await page.goto("/app/plan");
    await showTabs(page);
    await openConsole(page);
    const console = page.getByTestId("console-sheet");
    await library(console, "Logbook");
    await expect(console.getByTestId("currency-instrument")).toHaveText("To 31 Jul 2099");
    await expect(console).toContainText("4 of 6 approaches, holding in the window");

    // The proficiency check's date, sent with the other two: React Aria's
    // date field now (components/ui/date-field), typed a segment at a time.
    await fillDate(console.getByTestId("ipc-date"), "2026-09-18");
    await expect.poll(() => datesSent.at(-1)?.ipcOn).toBe("2026-09-18");

    // A flight with its approaches, holding and tracking.
    await console.getByTestId("logbook-add").click();
    await page.getByTestId("logbook-totalHours").waitFor();
    // At rest before inSheet measures: a card opened over the You card at
    // full is drawn at the top and eases down to half for about 450 ms, so
    // measured on the way its foot looked in sight, it was not pulled up, and
    // the click waited on a button under the screen's foot to the timeout.
    await settled(frontSheet(page));
    await page.getByTestId("logbook-totalHours").fill("1.5");
    await page.getByTestId("logbook-approaches").fill("3");
    // Add Entry is a card opened half way on a phone (docs/design/rules.md,
    // the cards and detents), its foot under the edge: pulled up to it.
    await inSheet(page, page.getByTestId("logbook-holding"));
    await page.getByTestId("logbook-holding").click();
    await page.getByTestId("logbook-tracking").click();
    await inSheet(page, page.getByTestId("logbook-save"));
    await page.getByTestId("logbook-save").click();
    await expect.poll(() => logged.at(-1)).toMatchObject({ approaches: 3, holding: true, tracking: true });
  },
);

test(
  "an airplane's VOR check is recorded with its kind and error, and says how long it is good for",
  { tag: "@layout" },
  async ({ page }) => {
    const plane = {
      id: 5,
      tailNumber: "N12345",
      typeDesignator: "C172",
      figures: NO_OWN_FIGURES,
      cruiseTasKt: 110,
      fuelBurnGph: 8.5,
      cruisePowerPct: null,
      climbTasKt: null,
      climbFuelBurnGph: null,
      usableFuelGal: 40,
      createdAt: "2026-01-01T00:00:00Z",
      vorCheck: {
        checkedOn: "2099-10-01",
        kind: "VOT",
        place: "KDLH VOT",
        errorDeg: 2,
        limitDeg: 4,
        withinLimit: true,
        goodThrough: "2099-10-31",
      },
    };
    const recorded: Record<string, unknown>[] = [];
    await page.route(
      (url) => url.pathname === "/api/aircraft",
      (route) => route.fulfill({ json: [plane] }),
    );
    await page.route(
      (url) => url.pathname === "/api/aircraft/5/vor-check",
      async (route) => {
        recorded.push(route.request().postDataJSON() as Record<string, unknown>);
        await route.fulfill({ json: plane });
      },
    );
    await page.goto("/app/plan");
    await showTabs(page);
    await openConsole(page);
    const console = page.getByTestId("console-sheet");
    await library(console, "Airplanes");
    await console.getByRole("button", { name: "Edit N12345" }).click();
    await page.getByTestId("vor-check-error").waitFor();
    // At rest before inSheet measures, as Add Entry is above.
    await settled(frontSheet(page));
    await expect(page.getByTestId("vor-check-standing")).toHaveText("To 2099-10-31");
    await page.getByTestId("vor-check-error").fill("-3");
    // The airplane's form is a card opened half way on a phone, its VOR
    // check at the foot, under the edge: pulled up to it.
    await inSheet(page, page.getByTestId("vor-check-record"));
    await page.getByTestId("vor-check-record").click();
    await expect.poll(() => recorded.at(-1)).toMatchObject({ kind: "VOT", errorDeg: -3 });
  },
);

test("the Logbook's reminders are turned on, and kept", async ({ page }) => {
  let on = false;
  const sent: boolean[] = [];
  await page.route(
    (url) => url.pathname === "/api/logbook/reminders",
    async (route) => {
      if (route.request().method() === "PUT") {
        on = (route.request().postDataJSON() as { on: boolean }).on;
        sent.push(on);
      }
      await route.fulfill({ json: { on } });
    },
  );
  await page.route(
    (url) => url.pathname === "/api/logbook/currency",
    (route) => route.fulfill({ json: CURRENCY }),
  );
  await page.route(
    (url) => url.pathname === "/api/logbook",
    (route) => route.fulfill({ json: [] }),
  );
  await page.route(
    (url) => url.pathname === "/api/training",
    (route) => route.fulfill({ json: { experience: [], knowledgeTestCodes: [], endorsements: [], lessons: [] } }),
  );
  await page.goto("/app/plan");
  await showTabs(page);
  await openConsole(page);
  const console = page.getByTestId("console-sheet");
  await library(console, "Logbook");
  const toggle = console.getByTestId("reminders-toggle");
  // The stock switch, its row's title its name (LogbookPanel).
  await expect(toggle).toHaveAccessibleName("Reminders");
  await expect(toggle).toHaveAttribute("aria-checked", "false");
  await toggle.click();
  await expect(toggle).toHaveAttribute("aria-checked", "true");
  expect(sent).toEqual([true]);
});
