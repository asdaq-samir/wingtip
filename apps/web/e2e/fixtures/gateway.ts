import { readFileSync } from "node:fs";
import type { Route } from "@playwright/test";
import type { paths } from "../../src/lib/api/gateway-schema";
import type { Recorded } from "./planner";

/*
 * The gateway with no stack (E2E_NO_STACK, e2e/noStack.ts): who is signed in
 * and what they keep, from the developer's answers recorded off the live
 * stack (e2e/recorded/gateway.json, scripts/dev/record-stackless.py), held
 * per test: a write a spec makes (a flight saved, an airplane added, the
 * home base set) changes this test's copy alone, so the next GET of it
 * reads it back, and no other test, worker or run ever sees it. Signed in
 * is a test that opens the setup's session; a spec that opens signed out
 * is answered as the gateway answers no one. What this cannot answer goes back unanswered and fails
 * the test with its path (noStack.ts).
 */

type Ok<Op> = Op extends { responses: { 200: { content: { "*/*": infer Body } } } } ? Body : never;
type Get<P extends keyof paths> = paths[P] extends { get: infer Op } ? Ok<Op> : never;
type JsonOf<Module> = Omit<Module, "default">;
/** Each recording the gateway's answer to its path, as its document says,
 *  or tsc names the field (tsconfig.e2e.json). */
type Fit<T extends { [P in keyof T]: P extends keyof paths ? { status: number; body: Recorded<Get<P>> } : never }> = T;
/** @public A compile-time check: unused by design, it fails tsc when a recording no longer fits. */
export type GatewayRecordings = Fit<JsonOf<typeof import("../recorded/gateway.json")>>;

/** The session no-stack mode signs in with (auth.setup.ts). */
export const NO_STACK_SESSION = { name: "SESSION", value: "no-stack" };

type Answer = { status: number; body: unknown };
const recorded: Record<string, Answer> = JSON.parse(readFileSync(new URL("../recorded/gateway.json", import.meta.url), "utf8"));

/** A path's collection and the id in it: /api/aircraft/7 is /api/aircraft's 7. */
const itemOf = (path: string) => /^(.*)\/([^/]+)$/.exec(path);
type Item = { id?: unknown };
/** A part of one record by its id: /api/flights/3/watch. */
const PART = /^\/api\/[a-z-]+\/\d+\/[a-z-]+$/;

export class Gateway {
  /** This test's copy: each GET's answer as this test has changed it. */
  private readonly kept = new Map<string, Answer>();
  private nextId = 1000;

  /** Signed in or not for the whole test: whether it opened the setup's
   *  session (e2e/test.ts). Not read off a cookie, which WebKit's routes
   *  never show (ipad-touch.spec's /api/me answered 204, run 46510861772). */
  constructor(private readonly signedIn: boolean) {}

  private read(path: string): Answer | undefined {
    return this.kept.get(path) ?? (recorded[path] && structuredClone(recorded[path]));
  }

  /** Answers the route, or false where nothing recorded answers it. */
  async answer(route: Route, url: URL): Promise<boolean> {
    const request = route.request();
    const method = request.method();
    const path = url.pathname;
    if (!this.signedIn && path !== "/api/auth/capabilities") {
      // As the gateway answers no one: /api/me has no pilot, the rest are refused.
      await (path === "/api/me" && method === "GET" ? route.fulfill({ status: 204 }) : route.fulfill({ status: 401, json: {} }));
      return true;
    }
    const json = method === "GET" || method === "DELETE" ? undefined : (request.postDataJSON() as Record<string, unknown>);
    const answer = this.change(method, path, json);
    if (!answer) return false;
    await route.fulfill(answer.status === 204 ? { status: 204 } : { status: answer.status, json: answer.body });
    return true;
  }

  /** What a GET reads, a PUT or PATCH changes, a POST adds and a DELETE takes away. */
  private change(method: string, path: string, json: Record<string, unknown> | undefined): Answer | undefined {
    // A part of one record (a saved flight's watch or track): none until this
    // test puts one, a 404 as the gateway answers none; a POST or PUT keeps it.
    if (PART.test(path) && !recorded[path]) {
      if (method === "GET") return this.kept.get(path) ?? { status: 404, body: { detail: "None" } };
      if (method === "DELETE") {
        this.kept.delete(path);
        return { status: 204, body: null };
      }
      if (method === "POST" || method === "PUT") return this.put(path, { ...json });
    }
    if (method === "GET") return this.read(path);
    // The page's error and slow-task reports: taken, as the gateway takes them.
    if (path === "/api/diagnostics" && method === "POST") return { status: 204, body: null };
    // The pilot's contact goes into who they are (PUT /api/me/contact answers the pilot).
    if (path === "/api/me/contact" && method === "PUT") return this.put("/api/me", { ...(this.read("/api/me")!.body as object), ...json });
    const whole = this.read(path);
    if (whole && (method === "PUT" || method === "PATCH")) return this.put(path, { ...(whole.body as object), ...json });
    if (whole && method === "DELETE") return this.put(path, Array.isArray(whole.body) ? [] : null) && { status: 204, body: null };
    if (whole && method === "POST" && Array.isArray(whole.body)) {
      const item = { id: this.nextId++, ...json };
      this.put(path, [...whole.body, item]);
      return { status: 200, body: item };
    }
    // One of a collection's, by its id: /api/flights/3.
    const [, list, id] = itemOf(path) ?? [];
    const of = list ? this.read(list) : undefined;
    if (!of || !Array.isArray(of.body)) return undefined;
    const items = of.body as Item[];
    const at = items.findIndex((it) => String(it.id) === id);
    if (at < 0) return undefined;
    if (method === "DELETE") return this.put(list!, items.filter((_, i) => i !== at)) && { status: 204, body: null };
    if (method !== "PUT" && method !== "PATCH") return undefined;
    const item = { ...items[at], ...json };
    this.put(list!, items.map((it, i) => (i === at ? item : it)));
    return { status: 200, body: item };
  }

  private put(path: string, body: unknown): Answer {
    const answer = { status: 200, body };
    this.kept.set(path, answer);
    return answer;
  }
}
