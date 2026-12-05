import { defineConfig, devices } from "@playwright/test";
import { DEVELOPER_STATE } from "./e2e/emailSignIn";
import { HAR_PAGE_URL, NO_STACK, NO_STACK_BASE_URL } from "./e2e/noStack";

/**
 * Layout tests, not the jsdom-based vitest suite above -- these exist
 * specifically because jsdom never runs a real layout engine (no box
 * model, no flexbox, no shrink-to-fit, `getBoundingClientRect()` always
 * zero), so a whole class of bug that only shows up once CSS is
 * actually laid out was invisible to `npm test` no matter what got
 * mocked. Every case here is a regression that slipped through in
 * exactly that way: a handle not truly flush against the screen edge,
 * a collapsed panel whose width didn't really go to zero, a table wide
 * enough to push the page itself into horizontal scroll.
 *
 * Needs the real app running and served -- see apps/web/README.md for the
 * `docker compose up -d --build gateway planner` + `npx
 * playwright test` sequence (or docker run against the
 * mcr.microsoft.com/playwright image, no local browser install
 * needed). BASE_URL overrides the default of the local docker-compose
 * gateway port.
 */
// In CI (the e2e job) four cores carry the whole stack, the browsers
// and a planner rendering map tiles for a cold cache at once: the
// waits below are doubled there, a test gets one more go, and two
// workers rather than a share of the cores.
const ci = !!process.env.CI;

// CI's zone and language, wherever the run is (docs/CI.md, "The same test,
// alone and on the Mac"): its runners are UTC and en-US, and a spec's own dates (a day two
// out at 09:00, stops.spec; the calendar's day, plans.spec) are worked out
// in Node's zone and read in the browser's. The browser's are the context's
// (timezoneId, locale, below); Node's is TZ, set here before any Date is
// made, and handed to the workers Playwright starts.
const ZONE = "UTC";
const LOCALE = "en-US";
process.env.TZ = ZONE;

// The iOS audit (e2e/ios): each of its rules a measurement, on iOS's
// own geometries with a touch pointer. isMobile + hasTouch make Chromium
// match (pointer: coarse) and (hover: none) as Safari on an iPhone does
// -- which the "mobile" project below, a viewport alone, never has, so
// none of the touch sizes or hit areas were under test. Sizes in CSS px,
// which are points; heights are whole screens. A run on the Mac, or with
// E2E_FULL, takes four of them: a phone in portrait, a phone on its side
// and the large iPad both ways up, the iPad being the primary device
// (decision 0058) -- about half a minute a shard. IOS_AUDIT=1, which CI's
// full run sets, takes them all. The other projects leave the folder alone.
const iosDevice = (name: string, width: number, height: number, deviceScaleFactor: number) => ({
  name,
  testDir: "./e2e/ios",
  dependencies: ["setup"],
  use: { viewport: { width, height }, deviceScaleFactor, isMobile: true, hasTouch: true, storageState: DEVELOPER_STATE },
});
const iosDevices = [
  iosDevice("iphone-se", 375, 667, 2),
  iosDevice("iphone-16-pro", 402, 874, 3),
  iosDevice("iphone-16-pro-max", 440, 956, 3),
  iosDevice("iphone-landscape", 874, 402, 3),
  iosDevice("ipad-slide-over", 320, 1000, 2),
  iosDevice("ipad-mini", 744, 1133, 2),
  iosDevice("ipad-pro-13", 1032, 1376, 2),
  iosDevice("ipad-pro-13-landscape", 1376, 1032, 2),
  // The iPhone Duo (2026), Apple's foldable: closed, its 5.4-inch cover
  // screen (1398 x 2034 at 3x); open, its 7.6-inch inner one (1878 x
  // 2670 at 3x) upright and on its side -- Apple's specifications.
  iosDevice("iphone-duo-folded", 466, 678, 3),
  iosDevice("iphone-duo-open", 626, 890, 3),
  iosDevice("iphone-duo-open-landscape", 890, 626, 3),
  // The same specs in WebKit, for Safari's engine (not its chrome).
  {
    name: "webkit-iphone",
    testDir: "./e2e/ios",
    dependencies: ["setup"],
    use: { ...devices["iPhone 15 Pro"], storageState: DEVELOPER_STATE },
  },
];
const iosEveryRun = ["iphone-16-pro", "iphone-landscape", "ipad-pro-13", "ipad-pro-13-landscape"];
// On CI only in a full run (the night, or one asked for in full: e2e.yml's
// `full` sets IOS_AUDIT), never a pull request's: the audit
// measures every screen, and main's own findings (#601) are worked through
// at night rather than holding every pull request red.
const iosOn = !ci || !!process.env.E2E_FULL || !!process.env.IOS_AUDIT;
const iosAudit = !iosOn ? [] : process.env.IOS_AUDIT ? iosDevices : iosDevices.filter((d) => iosEveryRun.includes(d.name));

export default defineConfig({
  testDir: "./e2e",
  // Specs only: e2e/har.test.ts is Vitest's (guards:har), which reads the
  // services' OpenAPI documents an e2e runner has no copy of; Playwright's
  // default pattern takes *.test.ts too, and a full run failed every shard
  // loading it (run 47508617591). Projects with a testMatch of their own
  // (setup, the WebKit sheet) keep it.
  testMatch: "**/*.spec.ts",
  // 60s, not Playwright's 30s. The suite runs every test against the real
  // stack, both viewports at once, and a full run's slowest tests take
  // 25-31s there (the departure-time ETAs, the map's popups, the Class B
  // cards) though each takes under 10s alone -- the planner is drawing
  // tiles and nav logs for every worker together. At 30s those failed
  // now and then on nothing but load. A hung test still fails, in a
  // minute.
  timeout: ci ? 120_000 : 60_000,
  // Playwright's own default for an `expect()` wait is 5s, which is a
  // reasonable figure for a page that is already built and a poor one
  // for this app: much of what these tests assert on arrives from the
  // planner, which renders each chart tile from FAA raster on demand
  // and is being asked for several routes at once by the workers
  // below. The flake this fixes was a 5s wait for the map's first tile
  // -- an assertion about the full-screen button, failing on tile
  // latency. It costs nothing when things are fast, and the test
  // timeout above still catches anything genuinely hung.
  expect: { timeout: ci ? 30_000 : 15_000 },
  // One retry, in CI only: a handful of tests wait on the planner's live
  // nav log, and under two workers on a busy runner one has missed a
  // wait once and passed every run since. A test that passes on its
  // retry is "flaky", and fails the run all the same (failOnFlakyTests):
  // a pass that needed a second go is a bug to fix, not a green, and the
  // report still names it flaky with both tries' traces. Locally, none: a
  // test that fails here is looked at.
  retries: ci ? 1 : 0,
  failOnFlakyTests: ci,
  // A test.only left in fails the run in CI rather than quietly running
  // one test of the shard.
  forbidOnly: ci,
  // Three quarters of the machine's cores locally (six of eight ran the
  // suite in 4.0 minutes against 4.6 at the default half, with no more
  // flakes); two in CI, where the four-core runner is the stack's too.
  // Three were tried (#598, 8c3de3a20): the tests share no state, but the
  // planner, Postgres and the gateway on the same four cores answered
  // late -- a route.fetch past its 30 s, a picker and a detent not come,
  // the dry run's pace -- in six specs over three shards, none of them
  // changed there, so the stack keeps its two cores.
  // With no stack (E2E_NO_STACK, e2e/noStack.ts) two as well: the four
  // cores are the browsers' alone, but each draws the map in software
  // (SwiftShader), and four starved the page -- one locator 3.5 s, a
  // card's nesting poll, an Undo toast and terrain's two minutes lost on
  // time alone (runs 47283988713 and 47289194790). Playwright's CI advice
  // is fewer workers, scaled by sharding (https://playwright.dev/docs/ci;
  // docs/CI.md, "No-stack specs").
  workers: ci ? 2 : "75%",
  // A whole run that is not done in 28 minutes is a stack that is not
  // answering, and the report of what did and did not pass is worth more
  // than a limit cutting it off unsaid: under e2e.yml's job limit, so
  // Playwright ends first and still writes its summary and blob report.
  globalTimeout: ci ? 28 * 60_000 : undefined,
  fullyParallel: true,
  // With no stack, the asks a spec's own code makes (route.fetch,
  // page.request) answered from the recordings too (e2e/noStackServer.ts).
  globalSetup: NO_STACK ? "./e2e/noStackServer.ts" : undefined,
  // The built page (apps/web/dist, vite build) for the specs answered from
  // their HARs (e2e/test.ts's `har`), by vite's own preview: with no stack,
  // and while recording them (HAR_UPDATE), its /api/ forwarded to the
  // stack. Never another run's server: one already on the port fails.
  webServer:
    NO_STACK || process.env.HAR_UPDATE
      ? {
          command: `npx vite preview --outDir ${process.env.E2E_PAGE ?? "dist"} --port ${new URL(HAR_PAGE_URL).port} --strictPort`,
          url: `${HAR_PAGE_URL}/app/`,
          reuseExistingServer: false,
        }
      : undefined,
  // In CI, Playwright's sharding recipe: each shard's blob report, which
  // e2e.yml's report job merges into one HTML report (each failure's trace
  // in it) and a JUnit file; and the github reporter, each failure and
  // each flaky test an annotation on the commit's checks.
  reporter: ci ? [["blob"], ["github"], ["list"]] : "list",
  use: {
    // A click on a control that never becomes enabled fails in 30 s with
    // its own words, not at the test's two minutes (the desktop emergency
    // flow spent 1,380 s so).
    // As `expect` waits.
    actionTimeout: ci ? 30_000 : 15_000,
    // On CI a failed test keeps its trace (each step's page, the network,
    // the console and the timings), uploaded with the shard's results, so
    // a failure is read from what happened, not reproduced to be seen:
    // its network tab is the failed test's whole network record.
    trace: ci ? "retain-on-failure" : "off",
    baseURL: process.env.BASE_URL ?? (NO_STACK ? NO_STACK_BASE_URL : "http://localhost:8080"),
    // CI's, on the Mac too (ZONE above).
    timezoneId: ZONE,
    locale: LOCALE,
    // The app registers a service worker that answers API calls itself
    // (vite.config.ts) and takes over an open page as soon as it is
    // active, and a request the worker handles never reaches
    // page.route -- a mock then silently loses to the real answer, and
    // whether it did depends on timing. Blocked for the whole suite, a
    // mock always applies. A spec about the worker itself (keeping a
    // route's charts offline) opts back in with
    // test.use({ serviceWorkers: "allow" }).
    serviceWorkers: "block",
  },
  // Mobile runs the whole suite, desktop its @layout tests -- most of
  // them (corner-flush checks, overflow checks, nav links) compute their
  // assertions off `page.viewportSize()` rather than a hard-coded
  // number, so they hold at either size unmodified. The handful of tests
  // that are genuinely mobile-only (shadcn's Sidebar swaps to a Sheet
  // overlay below its own breakpoint, a real behavior change, not just a
  // resize) skip themselves on "desktop", by the viewport's width, and
  // carry no tag.
  //
  // Both as the developer: the local stack signs in the way a
  // deployment does (docker-compose.yml's inbox), so "setup" signs in
  // once, by email, and every test opens that session unless it says
  // otherwise -- a signed-out one with
  // test.use({ storageState: { cookies: [], origins: [] } }).
  projects: [
    { name: "setup", testMatch: /auth\.setup\.ts/ },
    {
      name: "mobile",
      dependencies: ["setup"],
      testIgnore: ["**/ios/**", "**/sheet-webkit.spec.ts", "**/ipad-*.spec.ts"],
      use: { viewport: { width: 390, height: 844 }, storageState: DEVELOPER_STATE },
    },
    // The desktop's width only for what the width changes: a test tagged
    // @layout measures positions, sizes, overlaps or detents, branches on
    // the viewport, or is a desktop's alone. A journey of data and taps
    // (planning, the nav log, weather, the planner's answers) runs once,
    // in mobile, the size nearest the iPad (decision 0058).
    {
      name: "desktop",
      dependencies: ["setup"],
      testIgnore: ["**/ios/**", "**/sheet-webkit.spec.ts", "**/ipad-*.spec.ts"],
      grep: /@layout/,
      use: { viewport: { width: 1280, height: 800 }, storageState: DEVELOPER_STATE },
    },
    // The phone's sheet in Safari's engine at an iPhone's size and touch
    // (sheet-webkit.spec): its one @smoke beside mobile's, the
    // owner's iPhone having found the sheet's bugs Chromium did not; and
    // the touch styles the iPad's ipad-touch.spec checks, on the iPhone.
    {
      name: "webkit-phone",
      dependencies: ["setup"],
      testMatch: /(sheet-webkit|ipad-touch)\.spec\.ts/,
      use: { ...devices["iPhone 15 Pro"], storageState: DEVELOPER_STATE },
    },
    // The iPad, the device most pilots fly with (decision 0058; the owner,
    // 2026-11-21: "Primary app users are on iPad"), in Safari's engine, its
    // touch and its user agent, on an 11-inch iPad Pro upright (834 x 1194):
    // the smoke and flight-critical journeys, and the ipad-* specs, each
    // setting the window to every iPad size, held either way, and every
    // Split View and Stage Manager width it is measured at. In every
    // browser run beside mobile's (docs/CI.md, "How CI works"). Its own grep keeps the night from
    // running the whole suite a fourth time in WebKit; a grep reads a
    // test's file path too, so the ipad-* specs are named by it.
    {
      name: "webkit-ipad",
      dependencies: ["setup"],
      testIgnore: ["**/ios/**", "**/sheet-webkit.spec.ts"],
      // Only the layout-sensitive journeys (the sheet, the cards, the tabs, the map's
      // framing, the plan's layout) in Safari's engine, and the ipad-* specs: a
      // journey of data and taps behaves the same in Chromium's mobile run.
      grep: /ipad-[a-z-]+\.spec\.ts|(layout|cards|tabs|map|places-card|flight-plan|sheet-[a-z-]+)\.spec\.ts.*(@smoke|@flight-critical)/,
      use: { ...devices["iPad Pro 11"], storageState: DEVELOPER_STATE },
    },
    ...iosAudit,
  ],
});
