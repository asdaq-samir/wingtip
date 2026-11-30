import { test, expect } from "./test";
import { library, openConsole, showTabs } from "./helpers";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

/**
 * The Logbook to and from a file (features/pilot/logbookCsv): ForeFlight's export
 * read on the device and its flights sent together, what was already
 * there and what could not be read said under the rows; and the logbook
 * out as a CSV in ForeFlight's column names. The gateway's answers are
 * stubbed: what it leaves out as already logged is LogbookServiceTest's.
 */
const LOGGED = [
  {
    id: 3,
    flownOn: "2026-09-20",
    aircraft: "N12345",
    aircraftType: "C172",
    route: "C81 KDLH",
    totalHours: 3.4,
    nightHours: 0,
    crossCountryHours: 3.4,
    dayLandings: 1,
    nightLandings: 0,
    remarks: null,
    dualHours: 0,
    soloHours: 3.4,
    instrumentHours: 0,
    toweredLandings: 1,
    distanceNm: 230,
    longestLegNm: 230,
    approaches: 0,
    holding: false,
    tracking: false,
    // The gateway's LogbookEntryDto since the automatic logbook (V34): the
    // engine writes AirTime and TouchAndGoes from these (2a1b0671b).
    airHours: 3.2,
    touchAndGoes: 0,
    fromTrack: false,
    flightId: null,
  },
];

const FOREFLIGHT = [
  "ForeFlight Logbook Import,This row is required for importing into ForeFlight. Do not delete or modify.",
  "Aircraft Table",
  "Text,Text,Text,YYYY,Text,Text",
  "AircraftID,EquipmentType,TypeCode,Year,Make,Model",
  "N201TH,Aircraft,C172,2019,Cessna,172",
  "Flights Table",
  "Date,Text,Text,Text,Text,Decimal,Decimal,Number,Number,Text",
  "Date,AircraftID,From,To,Route,TotalTime,Night,AllLandings,NightLandingsFullStop,PilotComments",
  "2026-09-12,N201TH,KBVU,KVGT,,3.6,1.2,4,1,Night cross-country",
  "2026-09-13,N201TH,KVGT,KBVU,,1.0,,1,,",
  "2026-09-14,N201TH,KBVU,KBVU,,1200,,,,Catch-up",
].join("\n");

test("a ForeFlight logbook is imported, and the logbook exported as CSV", async ({ page }) => {
  const sent: { entries: Record<string, unknown>[] }[] = [];
  await page.route(
    (url) => url.pathname === "/api/logbook",
    (route) => route.fulfill({ json: LOGGED }),
  );
  await page.route(
    (url) => url.pathname === "/api/logbook/import",
    async (route) => {
      sent.push(route.request().postDataJSON() as { entries: Record<string, unknown>[] });
      await route.fulfill({ json: { added: 1, duplicates: 1 } });
    },
  );
  await page.goto("/app/plan");
  await showTabs(page);
  await openConsole(page);
  const console = page.getByTestId("console-sheet");
  await library(console, "Logbook");

  await console
    .getByTestId("logbook-import-file")
    .setInputFiles({ name: "logbook.csv", mimeType: "text/csv", buffer: Buffer.from(FOREFLIGHT) });
  // Shown before it goes in: how many, the first flights, the row left out.
  await expect(console.getByTestId("logbook-preview-note")).toHaveText("logbook.csv: 2 flights read, 1 row left out.");
  await expect(console.getByTestId("logbook-preview-entry")).toHaveCount(2);
  await expect(console.getByTestId("logbook-preview-skipped")).toContainText("Line 11: 1200 hours is more than a day");
  expect(sent).toHaveLength(0);
  await console.getByTestId("logbook-preview-import").click();
  await expect.poll(() => sent.length).toBe(1);
  expect(sent[0]!.entries).toHaveLength(2);
  expect(sent[0]!.entries[0]).toMatchObject({
    flownOn: "2026-09-12",
    aircraftType: "C172",
    dayLandings: 3,
    nightLandings: 1,
    remarks: "Night cross-country",
  });
  await expect(console.getByTestId("logbook-imported")).toHaveText("1 flight added, 1 already in your logbook, 1 row left out.");

  const download = page.waitForEvent("download");
  await console.getByTestId("logbook-export").click();
  const file = await download;
  expect(file.suggestedFilename()).toMatch(/^logbook-\d{4}-\d{2}-\d{2}\.csv$/);
  const text = await (await file.createReadStream()).toArray().then((chunks) => Buffer.concat(chunks).toString());
  expect(text.split("\r\n")[1]).toBe("2026-09-20,N12345,C172,C81 KDLH,3.4,3.2,0,3.4,3.4,0,0,1,0,0,1,230,230,0,0,,");
});

/** A MyFlightbook export: its columns not ForeFlight's, guessed from their
 *  names -- the tail from "Tail Number", not its own "Aircraft ID" -- shown
 *  to the pilot, then the flights read with them and previewed. */
const MYFLIGHTBOOK = [
  "Date,Aircraft ID,Tail Number,Model,Route,Landings,FS Night Landings,Night,Total Flight Time,Comments",
  "2026-10-04,48213,N12345,C172,KMIC KANE,3,0,0,1.2,Pattern work",
].join("\r\n");

test("a logbook in other columns is read by the columns the pilot says", async ({ page }) => {
  const sent: { entries: Record<string, unknown>[] }[] = [];
  await page.route(
    (url) => url.pathname === "/api/logbook",
    (route) => route.fulfill({ json: LOGGED }),
  );
  await page.route(
    (url) => url.pathname === "/api/logbook/import",
    async (route) => {
      sent.push(route.request().postDataJSON() as { entries: Record<string, unknown>[] });
      await route.fulfill({ json: { added: 1, duplicates: 0 } });
    },
  );
  await page.goto("/app/plan");
  await showTabs(page);
  await openConsole(page);
  const console = page.getByTestId("console-sheet");
  await library(console, "Logbook");

  await console
    .getByTestId("logbook-import-file")
    .setInputFiles({ name: "mfb.csv", mimeType: "text/csv", buffer: Buffer.from(MYFLIGHTBOOK) });
  await expect(console.getByTestId("logbook-columns-note")).toHaveText("mfb.csv: say which column is which.");
  await expect(console.getByTestId("logbook-column-AircraftID")).toContainText("Tail Number");
  await console.getByTestId("logbook-columns-read").click();
  await expect(console.getByTestId("logbook-preview-note")).toHaveText("mfb.csv: 1 flight read.");
  await console.getByTestId("logbook-preview-import").click();
  await expect
    .poll(() => sent[0]?.entries[0])
    .toMatchObject({ flownOn: "2026-10-04", aircraft: "N12345", aircraftType: "C172", totalHours: 1.2, dayLandings: 3 });
});
