import { existsSync, statSync } from "node:fs";
import { extname, join, normalize, resolve } from "node:path";
import type { BrowserContext } from "@playwright/test";
import { Gateway } from "./fixtures/gateway";
import { answerMapLayer, isRecordedFile } from "./fixtures/mapLayers";
import { unlessLetGo } from "./outside";

/*
 * No stack at all (E2E_NO_STACK=1; docs/CI.md, "No-stack specs"): a spec on
 * the planner's recordings runs with nothing behind the page, in seconds,
 * no Docker, no warm-up, and no request leaves the browser. Every request
 * to the page's own host is answered here, after the spec's own routes and
 * the planner fixture's (a page's routes are asked before its context's):
 *
 *  - the page's files from a build (E2E_PAGE, else apps/web/dist: CI's page
 *    or a local `vite build`), as the gateway serves them;
 *  - the gateway from recorded answers, held per test (fixtures/gateway.ts);
 *  - the map's tiles and layers from fixtures (fixtures/mapLayers.ts);
 *  - the routes, from the planner fixture (planner.routes()), before this.
 *
 * What none of them answers is refused and fails the test with its method
 * and path, so a new ask is seen the first time (record it:
 * scripts/dev/record-route.py, scripts/dev/record-stackless.py). The
 * outside hosts are e2e/outside.ts's, as on the stack. A spec's own asks
 * (route.fetch, page.request) go to e2e/noStackServer.ts, on the base URL.
 */

export const NO_STACK = !!process.env.E2E_NO_STACK;
/** The page's address with no stack: not the live stack's, and answered
 *  only by e2e/noStackServer.ts, for the test's own process. */
export const NO_STACK_BASE_URL = `http://localhost:${process.env.E2E_NO_STACK_PORT ?? 4199}`;
/** Where a `har` spec's HARs were recorded (e2e/test.ts's `har`): the
 *  page's address, which keys every entry. */
export const HAR_RECORDED_URL = "http://localhost:4198";
/** Where Playwright's webServer serves the built page with no stack, for a
 *  `har` spec: recording, there; replaying, at E2E_HAR_PORT when set, a
 *  run's own (scripts/dev/branch-specs.sh), so runs of two worktrees on the
 *  host's network never meet, the asks put back on the recorded address
 *  (e2e/har.ts, asRecorded). */
export const HAR_PAGE_URL =
  process.env.E2E_HAR_PORT && !process.env.HAR_UPDATE ? `http://localhost:${process.env.E2E_HAR_PORT}` : HAR_RECORDED_URL;

const PAGE = resolve(process.env.E2E_PAGE ?? "dist");
const LOCAL = new Set(["localhost", "127.0.0.1", "[::1]"]);
const TYPES: Record<string, string> = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript",
  ".mjs": "text/javascript",
  ".css": "text/css",
  ".json": "application/json",
  ".webmanifest": "application/manifest+json",
  ".wasm": "application/wasm",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".webp": "image/webp",
  ".ico": "image/x-icon",
  ".woff2": "font/woff2",
  ".txt": "text/plain",
};

const isFile = (path: string) => existsSync(path) && statSync(path).isFile();

/** A file of the build for a path under /app/, else the index (the page's
 *  own routes); null for a path not the page's. */
export function pageAnswer(path: string): { path: string; contentType: string } | null {
  if (!path.startsWith("/app/")) return null;
  const asked = join(PAGE, normalize(path.slice("/app/".length)).replace(/^(\.\.[/\\])+/, ""));
  const file = isFile(asked) ? asked : join(PAGE, "index.html");
  return { path: file, contentType: TYPES[extname(file)] ?? "application/octet-stream" };
}

/** Every ask of the page's host answered from files; what none answered,
 *  "METHOD path?query", for the test to fail with. */
export async function serveWithoutStack(context: BrowserContext, cycle: string, signedIn: boolean): Promise<string[]> {
  if (!isFile(join(PAGE, "index.html"))) throw new Error(`E2E_NO_STACK: no built page at ${PAGE} (vite build, or E2E_PAGE)`);
  const unanswered: string[] = [];
  const gateway = new Gateway(signedIn);
  await context.route(
    (url) => LOCAL.has(url.hostname),
    (route) =>
      unlessLetGo(async () => {
        const url = new URL(route.request().url());
        const path = url.pathname;
        if (path === "/app" || path === "/app/") return route.fulfill({ status: 302, headers: { location: "/app/plan" } });
        // A file the page downloads (a ForeFlight pack) from e2e/noStackServer.ts
        // on this address: Chromium cancels a download answered by a route.
        if (path.startsWith("/api/planner/") && isRecordedFile(path.slice("/api/planner".length))) return route.continue();
        const page = pageAnswer(path);
        if (page) return route.fulfill(page);
        if (path.startsWith("/api/planner/") ? await answerMapLayer(route, url, cycle) : await gateway.answer(route, url)) return;
        unanswered.push(`${route.request().method()} ${path}${url.search}`);
        return route.abort("connectionrefused");
      }),
  );
  // Online, as a device on the stack's network is: in a container with no
  // way out WebKit says it is offline (navigator.onLine false), and the
  // page's queries then hold their retries 30 s at a time (places-card.spec's
  // Try again on the iPad, run 46505801812).
  await context.addInitScript(() => Object.defineProperty(Navigator.prototype, "onLine", { get: () => true, configurable: true }));
  // An airplane's photos (planespotters.net): none, as on CI's stack, where
  // the recorded registry's airplanes have no picture to look up either.
  await context.route(
    (url) => url.hostname === "api.planespotters.net",
    (route) => route.fulfill({ json: { photos: [] } }),
  );
  return unanswered;
}

/** The test's failure when the page asked what nothing recorded answers. */
export function unrecorded(asked: string[]): Error | undefined {
  if (asked.length === 0) return undefined;
  return new Error(
    `E2E_NO_STACK: the page asked what no recording answers: ${[...new Set(asked)].join(", ")}. ` +
      "Record it (scripts/dev/record-route.py for a route's asks, scripts/dev/record-stackless.py for the gateway and the map), " +
      "or answer it in the spec (planner.answer, page.route).",
  );
}
