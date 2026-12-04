import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { test as base, type Page, type TestInfo } from "@playwright/test";
import { resetAccount, workerSession } from "./account";
import { DEVELOPER_STATE } from "./emailSignIn";
import { Planner } from "./fixtures/planner";
import { HAR_PAGE_URL, NO_STACK, serveWithoutStack, unrecorded } from "./noStack";
import { BLANK, closeTheOutside, outsideAsked, unlessLetGo } from "./outside";

export { expect, type Locator, type Page, type Route } from "@playwright/test";

/*
 * The one start every spec makes (the calm wave, 2026-11-29): every spec
 * imports `test` from here, not from Playwright, so each opens the same
 * day, the same FAA cycle and a page that does not move unless the spec
 * is about the moving.
 */

/** The day every spec opens on: noon UTC, today in every zone from UTC-11
 *  to UTC+11, inside CYCLE. A time ten minutes back read at 00:06 UTC was
 *  yesterday's (#598's run of 29 Nov 2026); a fixed day is the same day in
 *  every run, and the recordings (e2e/recorded) are of it. */
export const NOON = new Date("2026-11-27T12:00:00Z");

/** The FAA's 28-day chart cycle the page draws (the planner's chart_cycle,
 *  MM-DD-YYYY): in the course's and the tiles' address only, never read by
 *  the planner ("unread here", /api/course's `c`), so pinned here the
 *  page's keys and its Settings edition are the same in every run. Bumped
 *  with NOON when the recordings are made again (docs/CI.md, "Recorded
 *  planner answers"). */
const CYCLE = "11-26-2026";

/** Every transition and animation over at once: with reducedMotion, the
 *  app's own still mode, and this for what CSS moves regardless (Base UI's
 *  drawers, the stock components' fades). 0s rather than none, so a
 *  keyframe's end still fires. */
const STILL =
  "*,*::before,*::after{transition-duration:0s!important;transition-delay:0s!important;animation-duration:0s!important;animation-delay:0s!important;scroll-behavior:auto!important}";

type Start = {
  /** On for a spec about motion (the sheet's, the dry run's pace, the
   *  gestures): the page's transitions and animations as a pilot sees
   *  them. Off, the default, they end at once. */
  motion: boolean;
  /** "noon": the day starts at NOON and time goes on from it, the page's
   *  timers running (the default). Not held there: a clock that never
   *  moves put every change inside the plan history's SETTLE_MS, so no
   *  Undo ever came (undo.spec, the full run of 2026-11-30).
   *  "own": the spec drives page.clock itself (install, runFor), from NOON.
   *  "real": the world's day, for a spec about records the gateway stamps
   *  and checks against its own day (an endorsement is signed only on the
   *  server's today), which no page clock can move. */
  clock: "noon" | "own" | "real";
};

/**
 * The page's day moved to NOON and nothing else: Date and Intl's formats
 * of "now" read NOON plus the time since the spec began, while timers,
 * animation frames and the performance timeline stay the browser's own.
 * Not page.clock: installing it fakes every timer and hands the page a
 * performance whose getEntriesByType is always empty, so a reload never
 * read as one (features/shell/freshLoad kept the route, layout.spec) and
 * Web Vitals had no navigation to measure (speed.spec), and no page of the
 * app runs that way; and a frame ran on the fake clock's timer, so drags
 * let go off the map ran on as one and the map never came to rest
 * (route-fit.spec's location arrow). The start is passed in, not read in the page, so a
 * reload goes on from where the day had got to, as page.clock's did.
 */
function dayFrom({ noon, startedAt }: { noon: number; startedAt: number }) {
  const Real = Date;
  const shift = noon - startedAt;
  const now = () => Real.now() + shift;
  function Day(this: unknown, ...args: ConstructorParameters<DateConstructor>) {
    if (!new.target) return new Real(now()).toString();
    return args.length ? new Real(...args) : new Real(now());
  }
  Object.setPrototypeOf(Day, Real);
  Day.prototype = Real.prototype;
  Object.defineProperty(Day, "now", { value: now });
  Real.prototype.constructor = Day as unknown as DateConstructor;
  globalThis.Date = Day as unknown as DateConstructor;
  const formats = Intl.DateTimeFormat.prototype;
  const format = Object.getOwnPropertyDescriptor(formats, "format")!.get!;
  const toParts = formats.formatToParts;
  Object.defineProperty(formats, "format", {
    get() {
      const f = format.call(this) as (d?: Date | number) => string;
      return (d?: Date | number) => f(d ?? now());
    },
  });
  formats.formatToParts = function (d?: Date | number) {
    return toParts.call(this, d ?? now());
  };
}

/** On CI, and in branch-specs.sh (which sets CI), no request leaves the
 *  stack's own host unanswered by a spec's stub or e2e/outside.ts. */
const CLOSED = !!process.env.CI;

/** HAR_UPDATE=1, against the live stack: each `har` spec's asks recorded
 *  again into its HARs, Playwright's own recording (routeFromHAR's update). */
const HAR_UPDATE = !!process.env.HAR_UPDATE;
/** Where a `har` spec's page is: Playwright's webServer, vite's preview
 *  of the built page, the same address recording (its /api/ forwarded to
 *  the stack, vite-plugins/devServer.ts) and replaying, as a HAR entry is
 *  found by its whole URL. */
const HAR_PAGE = NO_STACK || HAR_UPDATE ? HAR_PAGE_URL : undefined;

/** One HAR a test and project (a spec's tests run at once, and each
 *  context writes its HAR whole), under e2e/har/<spec>/, their bodies
 *  beside them, kept once by their hash for every test of the spec. */
function harOf(testInfo: TestInfo) {
  const slug = testInfo.title
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 60);
  return `e2e/har/${basename(testInfo.file, ".spec.ts")}/${testInfo.project.name}-${slug}.har`;
}

/** The planner's pictures (the chart's tiles, a field's aerial, diagram and
 *  photo, a plate's page, an airplane's photo), a blank pixel in a HAR
 *  spec, as e2e/outside.ts answers the basemap's: the suite asserts on the
 *  map's structure, never a picture's pixels, and a HAR of every tile was
 *  most of its megabytes. */
const PICTURE =
  /^\/api\/planner\/(chart-tile|airport-aerial|airport-diagram|airport-photo|approach-plate(-page)?|faa-chart\/page)\/|^\/api\/planner\/airplanes\/[^/]+\/photo$/;

/** The ground's tiles one flat terrarium tile (fixtures/flat-terrain.png,
 *  240 m, about C81's 788 ft, NASR): the relief and the 3D view have a
 *  surface, and which tiles a camera asks varies from run to run, which a
 *  HAR, keyed by the whole URL, cannot answer. */
const FLAT = readFileSync(new URL("./fixtures/flat-terrain.png", import.meta.url));

/** An instant in a query (a forecast "at" a leg's arrival): the page's day
 *  is pinned at NOON but runs on with the test's seconds, so it is put on
 *  its hour, recording and replaying alike. */
const INSTANT = /^\d{4}-\d\d-\d\dT[\d:.]+Z$/;

/** An ask as its HAR keys it: what moves from run to run put the same
 *  each time. The map's boxes need nothing: the page asks them on a
 *  half-degree grid (airportsInView, obstacleBox, airspaceVolumes). */
function asRecorded(asked: string) {
  const url = new URL(asked);
  for (const [key, value] of url.searchParams) if (INSTANT.test(value)) url.searchParams.set(key, `${value.slice(0, 13)}:00:00.000Z`);
  return url.toString();
}

/**
 * The Mac's CPU slowed to a CI runner's, when E2E_CPU_THROTTLE names the
 * rate (2 = twice as slow; scripts/dev/branch-specs.sh sets it, and
 * docs/LOCAL-DEV.md, "Browser specs like CI's", says why 1.5). A spec that
 * is red only on CI is a race the runner's slower page loses, which the
 * Mac's fast one never does. Chromium only (the throttle is a DevTools
 * command) and the page's own tab; CI's runs set nothing.
 */
async function slowToCi(page: Page, browserName: string) {
  const rate = Number(process.env.E2E_CPU_THROTTLE ?? 0);
  if (!(rate > 1) || browserName !== "chromium") return;
  const cdp = await page.context().newCDPSession(page);
  await cdp.send("Emulation.setCPUThrottlingRate", { rate });
}

export const test = base.extend<Start & { har: boolean; planner: Planner; closed: void; stackless: void }, { workerAccount: string }>({
  // No live internet (e2e/outside.ts): the outside answered or refused, and
  // a test that asked for a host it did not stub fails with it named.
  closed: [
    async ({ context }, provide) => {
      const refused = CLOSED ? await closeTheOutside(context) : undefined;
      await provide();
      const asked = refused && outsideAsked(refused);
      if (asked) throw asked;
    },
    { auto: true },
  ],
  // No stack (E2E_NO_STACK, e2e/noStack.ts): the page, the gateway and the
  // map's layers answered from files, and a test whose page asked what no
  // recording answers fails with each such ask named.
  stackless: [
    async ({ context, storageState, har }, provide) => {
      // Signed in where the test opens the setup's session (a spec's own
      // signed-out storage is not it). A HAR spec's asks are its HAR's.
      const asked = NO_STACK && !har ? await serveWithoutStack(context, CYCLE, storageState === DEVELOPER_STATE) : undefined;
      await provide();
      const missing = asked && unrecorded(asked);
      if (missing) throw missing;
    },
    { auto: true },
  ],
  /** On for a spec answered from its own HARs (e2e/har; docs/CI.md,
   *  "HAR specs"): every /api/ ask the page makes is the HAR's, recorded
   *  on the stack with HAR_UPDATE=1, and one it does not hold is aborted.
   *  The spec's own page.route answers still come first. */
  har: [false, { option: true }],
  baseURL: async ({ baseURL, har }, provide) => {
    await provide(har && HAR_PAGE ? HAR_PAGE : baseURL);
  },
  motion: [false, { option: true }],
  clock: ["noon", { option: true }],
  contextOptions: async ({ contextOptions, motion }, provide) => {
    await provide(motion ? contextOptions : { ...contextOptions, reducedMotion: "reduce" as const });
  },
  context: async ({ context, har }, provide, testInfo) => {
    if (har) {
      await context.routeFromHAR(harOf(testInfo), {
        url: /\/api\//,
        update: HAR_UPDATE,
        updateMode: "minimal",
        updateContent: "attach",
        notFound: "abort",
      });
      // After the HAR, so asked first: the ask as the HAR keys it, which
      // the HAR's lookup (and its recording) then reads.
      await context.route(/\/api\//, (route) => route.fallback({ url: asRecorded(route.request().url()) }));
      await context.route(
        (url) => PICTURE.test(url.pathname),
        (route) => route.fulfill({ body: BLANK, contentType: "image/png" }),
      );
      // The page's own fault and speed reports (lib/diagnostics), different
      // in every run and answered with nothing the page reads.
      await context.route("**/api/diagnostics", (route) => route.fulfill({ status: 204 }));
      await context.route(
        (url) => url.pathname.startsWith("/api/planner/terrain-tile/"),
        (route) => route.fulfill({ body: FLAT, contentType: "image/png" }),
      );
    }
    // What the HAR does not hold it aborts, as Playwright's notFound
    // "abort" does, and the page lives with it as with any failed ask: a
    // box the camera passed through on its way to the route (asked or not,
    // as the frames fell) is superseded by the next. Each such ask is in
    // the test's annotations, so one the test needed is named in its report.
    if (har && !HAR_UPDATE)
      context.on("requestfailed", (request) => {
        if (/\/api\//.test(request.url()) && request.failure()?.errorText === "net::ERR_FAILED")
          testInfo.annotations.push({ type: "not in the HAR", description: `${request.method()} ${request.url()}` });
      });
    await provide(context);
  },
  page: async ({ page, browserName, motion, clock }, provide) => {
    await slowToCi(page, browserName);
    if (clock === "noon") await page.addInitScript(dayFrom, { noon: NOON.getTime(), startedAt: Date.now() });
    if (!motion)
      await page.addInitScript((css) => {
        const put = () => {
          const still = document.createElement("style");
          still.textContent = css;
          document.documentElement.append(still);
        };
        if (document.documentElement) put();
        else document.addEventListener("readystatechange", put, { once: true });
      }, STILL);
    // The chart's cycle pinned; its layers and tiles are the stack's own.
    await page.route(
      (url) => url.pathname === "/api/planner/chart",
      async (route) => {
        // With no stack, e2e/noStack.ts or the spec's HAR pins the
        // recorded one.
        if (NO_STACK) return route.fallback();
        // Let go where the test ends while the stack is still answering
        // (e2e/outside.ts, unlessLetGo).
        return unlessLetGo(async () => {
          const live = await route.fetch();
          if (!live.ok()) return route.fulfill({ response: live });
          await route.fulfill({ response: live, json: { ...(await live.json()), chart_cycle: CYCLE } });
        });
      },
    );
    await provide(page);
    // The test's routes let go as it ends, once for every spec: a handler
    // still on its way to the live stack (a route.fetch: the Recents and
    // Saved planned ahead at idle, a card's real answer, a stream asked
    // again) found the page closed and failed a test that had passed, or
    // the job with no red test ("1 error was not a part of any test",
    // navlog-fit.spec, CI, 2026-10-28). With no stack there is no live
    // half, and the recordings answer until the page closes: taken off,
    // what the page asked after was refused as unrecorded though recorded
    // (stops-box.spec, the night's stress run, job 144607674643; behavior
    // "wait" waits only for a handler already running, not an ask after).
    if (!NO_STACK) await page.unrouteAll({ behavior: "ignoreErrors" });
  },
  planner: async ({ page }, provide) => {
    await provide(new Planner(page));
  },
  // One account a worker, put back to the setup's start before each test
  // (e2e/account.ts): a test opening the setup's session opens its
  // worker's instead, so no test's writes reach another's. A spec's own
  // session (signed out) is left as it is.
  workerAccount: [
    async ({ playwright }, provide, workerInfo) => {
      const baseURL = workerInfo.project.use.baseURL!;
      // With no stack each test's gateway is its own already (fixtures/gateway.ts).
      await provide(NO_STACK ? DEVELOPER_STATE : await workerSession(playwright.request, workerInfo.parallelIndex, baseURL));
    },
    { scope: "worker" },
  ],
  storageState: async ({ storageState, workerAccount, baseURL, playwright }, provide) => {
    if (storageState !== DEVELOPER_STATE || NO_STACK) return provide(storageState);
    await resetAccount(playwright.request, workerAccount, baseURL!);
    await provide(workerAccount);
  },
});
