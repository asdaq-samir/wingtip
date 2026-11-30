import { readFileSync } from "node:fs";
import { createServer, type IncomingMessage, type Server } from "node:http";
import type { Page, Route } from "@playwright/test";
import { Gateway } from "./fixtures/gateway";
import { answerMapLayer } from "./fixtures/mapLayers";
import { Planner } from "./fixtures/planner";
import { NO_STACK_BASE_URL, pageAnswer } from "./noStack";

/*
 * With no stack (e2e/noStack.ts) the browser's every request is answered by
 * routes, but a spec's own code asks too: route.fetch() to change the
 * recorded answer on its way in (hazard-legs' SIGMET, pass-times' TFR),
 * page.request to read one. Those go from the test's Node process to the
 * page's address, so this answers there, for the whole run (Playwright's
 * globalSetup), from the same recordings: the planner fixture's
 * planner.routes() and the map's layers, the gateway as recorded (a fresh
 * copy for each ask: a write here changes nothing), the page's files. What
 * nothing recorded answers is a 599 naming its path. Only the test's own
 * process asks it; the browser's requests never leave the browser.
 */

type Handler = (route: Route) => unknown;
type Matcher = ((url: URL) => boolean) | RegExp;
type Fulfil = {
  status?: number;
  json?: unknown;
  body?: string | Buffer;
  contentType?: string;
  headers?: Record<string, string>;
  path?: string;
};
type Answer = { status: number; headers: Record<string, string>; body: Buffer };

/** The planner fixture's routes, gathered from planner.routes() rather than
 *  put on a page: the newest first, as Playwright asks a page's routes. */
const handlers: { matcher: Matcher; handler: Handler }[] = [];
const gather = { route: async (matcher: Matcher, handler: Handler) => void handlers.unshift({ matcher, handler }) } as unknown as Page;
const ready = new Planner(gather).routes();

/** A Route for one ask, as much of one as the fixtures use. */
function askOf(incoming: IncomingMessage, data: Buffer, url: URL, done: (answer: Answer | null) => void): Route {
  const headers = Object.fromEntries(Object.entries(incoming.headers).map(([k, v]) => [k, String(v)]));
  const request = {
    url: () => url.toString(),
    method: () => incoming.method ?? "GET",
    headers: () => headers,
    allHeaders: async () => headers,
    postData: () => data.toString(),
    postDataJSON: () => (data.length ? JSON.parse(data.toString()) : null),
  };
  return {
    request: () => request,
    fulfill: async ({ status = 200, json, body, contentType, headers: more = {}, path }: Fulfil) => {
      const bytes = path ? readFileSync(path) : json !== undefined ? Buffer.from(JSON.stringify(json)) : Buffer.from(body ?? "");
      const type = contentType ?? (json !== undefined ? "application/json" : "application/octet-stream");
      done({ status, headers: { "content-type": type, ...more }, body: bytes });
    },
    fallback: async () => done(null),
    abort: async () => done(null),
  } as unknown as Route;
}

/** One handler's answer to the ask, or null where it falls back. */
const tryWith = (incoming: IncomingMessage, data: Buffer, url: URL, run: (route: Route) => unknown) =>
  new Promise<Answer | null>((resolve) => {
    const route = askOf(incoming, data, url, resolve);
    // A handler that fulfilled has resolved first; one that fell back, or
    // answered false, resolves to nothing.
    Promise.resolve(run(route)).then(
      () => resolve(null),
      () => resolve(null),
    );
  });

async function answer(incoming: IncomingMessage, data: Buffer): Promise<Answer> {
  await ready;
  const url = new URL(incoming.url ?? "/", NO_STACK_BASE_URL);
  for (const { matcher, handler } of handlers) {
    if (!(typeof matcher === "function" ? matcher(url) : matcher.test(url.toString()))) continue;
    const answered = await tryWith(incoming, data, url, handler);
    if (answered) return answered;
  }
  const page = pageAnswer(url.pathname);
  if (page) return { status: 200, headers: { "content-type": page.contentType }, body: readFileSync(page.path) };
  const ask = (route: Route) =>
    url.pathname.startsWith("/api/planner/") ? answerMapLayer(route, url, "") : new Gateway(true).answer(route, url);
  const answered = await tryWith(incoming, data, url, ask);
  if (answered) return answered;
  const said = `E2E_NO_STACK: nothing recorded answers ${incoming.method} ${url.pathname}${url.search} (a spec's own route.fetch or request)`;
  return { status: 599, headers: { "content-type": "text/plain" }, body: Buffer.from(said) };
}

/** Playwright's globalSetup with no stack: the server up for the run, down after. */
export default async function serveTheTestsOwnAsks() {
  const server: Server = createServer((incoming, outgoing) => {
    const chunks: Buffer[] = [];
    incoming.on("data", (c: Buffer) => chunks.push(c));
    incoming.on("end", () => {
      void answer(incoming, Buffer.concat(chunks)).then(({ status, headers, body }) => outgoing.writeHead(status, headers).end(body));
    });
  });
  await new Promise<void>((resolve) => server.listen(Number(new URL(NO_STACK_BASE_URL).port), "127.0.0.1", resolve));
  return () => new Promise<void>((resolve) => server.close(() => resolve()));
}
