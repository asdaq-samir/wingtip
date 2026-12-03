import { existsSync, readdirSync, rmdirSync, rmSync, writeFileSync } from "node:fs";
import { join, relative } from "node:path";
import { test as base, type Page } from "@playwright/test";
import { resetAccount, workerSession } from "./account";
import { DEVELOPER_STATE } from "./emailSignIn";
import { Planner } from "./fixtures/planner";
import { NO_STACK, serveWithoutStack, unrecorded } from "./noStack";
import { closeTheOutside, outsideAsked, unlessLetGo } from "./outside";
import { replayHar } from "./replay";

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

/** What the network record holds and its replay answers: everything but
 *  the page's own files (/app/...), which a replay serves from CI's build
 *  (scripts/dev/repro.sh). */
const NOT_THE_PAGE = /^(?![a-z]+:\/\/[^/]+\/app\/)/;
/** A replay (scripts/dev/repro.sh): the HAR a failed CI test kept, its
 *  bodies embedded, which answers every request but the page's own, with
 *  no stack behind it (e2e/replay.ts). */
const REPLAY = process.env.E2E_REPLAY;
/** On CI, or asked for (E2E_HAR=1), each test's network is recorded, and
 *  kept only when the test fails, beside its trace. */
const RECORD = !REPLAY && !!(process.env.CI || process.env.E2E_HAR);
/** On CI, and in branch-specs.sh (which sets CI), no request leaves the
 *  stack's own host unanswered by a spec's stub or e2e/outside.ts. A replay
 *  answers every host from its HAR already. */
const CLOSED = !REPLAY && !!process.env.CI;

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

export const test = base.extend<Start & { planner: Planner; closed: void; stackless: void }, { workerAccount: string }>({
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
    async ({ context, storageState }, provide) => {
      // Signed in where the test opens the setup's session (a spec's own
      // signed-out storage is not it).
      const asked = NO_STACK ? await serveWithoutStack(context, CYCLE, storageState === DEVELOPER_STATE) : undefined;
      await provide();
      const missing = asked && unrecorded(asked);
      if (missing) throw missing;
    },
    { auto: true },
  ],
  motion: [false, { option: true }],
  clock: ["noon", { option: true }],
  contextOptions: async ({ contextOptions, motion }, provide, testInfo) => {
    const options = motion ? contextOptions : { ...contextOptions, reducedMotion: "reduce" as const };
    const har = join(testInfo.outputDir, "network.har.zip");
    await provide(RECORD ? { ...options, recordHar: { path: har, urlFilter: NOT_THE_PAGE } } : options);
    // Torn down after the context, so the HAR is written by now: a passed
    // test leaves none; a failed one says which test it is, for repro.sh.
    if (!RECORD || !existsSync(har)) return;
    if (testInfo.status === testInfo.expectedStatus) {
      rmSync(har, { force: true });
      if (readdirSync(testInfo.outputDir).length === 0) rmdirSync(testInfo.outputDir);
      return;
    }
    // The file from apps/web, where Playwright runs, as CI's `specs` take it.
    const which = {
      file: relative(process.cwd(), testInfo.file),
      line: testInfo.line,
      project: testInfo.project.name,
      retry: testInfo.retry,
      title: testInfo.title,
    };
    writeFileSync(join(testInfo.outputDir, "network.json"), JSON.stringify(which));
  },
  context: async ({ context }, provide) => {
    if (REPLAY) await replayHar(context, REPLAY, NOT_THE_PAGE);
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
        // A replay's HAR holds the answer as the page had it, pinned; with
        // no stack, e2e/noStack.ts pins the recorded one.
        if (REPLAY || NO_STACK) return route.fallback();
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
  // session (signed out) is left as it is, and a replay has no gateway.
  workerAccount: [
    async ({ playwright }, provide, workerInfo) => {
      const baseURL = workerInfo.project.use.baseURL!;
      // With no stack each test's gateway is its own already (fixtures/gateway.ts).
      await provide(REPLAY || NO_STACK ? DEVELOPER_STATE : await workerSession(playwright.request, workerInfo.parallelIndex, baseURL));
    },
    { scope: "worker" },
  ],
  storageState: async ({ storageState, workerAccount, baseURL, playwright }, provide) => {
    if (storageState !== DEVELOPER_STATE || REPLAY || NO_STACK) return provide(storageState);
    await resetAccount(playwright.request, workerAccount, baseURL!);
    await provide(workerAccount);
  },
});
