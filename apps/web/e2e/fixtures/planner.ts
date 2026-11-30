import { readFileSync } from "node:fs";
import type { Page, Route } from "@playwright/test";
import type { paths } from "../../src/lib/api/schema";
import { NO_STACK } from "../noStack";
import { answerRoutes, answerSent, briefingAs, recordedAt } from "./routes";

/*
 * The planner's answers from recordings (e2e/recorded), for the specs of
 * taps and data: each answer typed from the planner's own document
 * (services/planner/openapi.json, generated into src/lib/api/schema.d.ts
 * by `npm run types`), so a field renamed there is a compile error here
 * (tsconfig.e2e.json) rather than a page that quietly draws nothing. What
 * a spec does not answer goes to the stack as before. How to record them
 * again: docs/CI.md, "Recorded planner answers".
 */

type Method = "get" | "post" | "delete";
type Ok<Op> = Op extends { responses: { 200: { content: { "application/json": infer Body } } } } ? Body : never;

/** A path of the planner's document with a JSON answer to `M`. */
export type PlannerPath<M extends Method = "get"> = { [P in keyof paths]: [Ok<paths[P][M]>] extends [never] ? never : P }[keyof paths];

/** The planner's answer to `M` on `P`, as its document says. */
export type Answer<P extends keyof paths, M extends Method = "get"> = Ok<paths[P][M]>;

/** An answer as JSON read from a file has it: a string where the
 *  document has one of its words, a number where one of its figures. */
export type Recorded<T> = T extends string
  ? string
  : T extends number
    ? number
    : T extends boolean | null | undefined
      ? T
      : T extends readonly (infer U)[]
        ? Recorded<U>[]
        : T extends object
          ? { [K in keyof T]: Recorded<T[K]> }
          : T;

/** The gateway's address for a planner path: /api/planner and the
 *  document's path past /api, each {name} one segment. */
const gatewayPath = (path: string) => new RegExp(`^/api/planner${path.slice(4).replace(/\{[^}]+\}/g, "[^/]+")}$`);

/** `File` as the answer it records, or a compile error where it no
 *  longer is one (a field renamed or gone in the planner's document). */
type Is<File extends Answer, Answer> = File;
type JsonOf<Module> = Omit<Module, "default">;

/** Each recording under e2e/recorded and the answer it is. */
type Recordings = {
  "c81-kdlh/course.json": Is<JsonOf<typeof import("../recorded/c81-kdlh/course.json")>, Recorded<Answer<"/api/course">>>;
  "c81-kdlh/checkpoints.json": Is<JsonOf<typeof import("../recorded/c81-kdlh/checkpoints.json")>, Recorded<Answer<"/api/checkpoints">>>;
  "c81-kdlh/airport-c81.json": Is<JsonOf<typeof import("../recorded/c81-kdlh/airport-c81.json")>, Recorded<Answer<"/api/airport/{ident}">>>;
  "c81-kdlh/airport-kdlh.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/airport-kdlh.json")>,
    Recorded<Answer<"/api/airport/{ident}">>
  >;
  "c81-kdlh/briefing.json": Is<JsonOf<typeof import("../recorded/c81-kdlh/briefing.json")>, Recorded<Answer<"/api/briefing">>>;
  "c81-kdlh/route-options.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/route-options.json")>,
    Recorded<Answer<"/api/route-options">>
  >;
  "c81-kdlh/stops-along.json": Is<JsonOf<typeof import("../recorded/c81-kdlh/stops-along.json")>, Recorded<Answer<"/api/stops/along">>>;
  "c81-kdlh/itws.json": Is<JsonOf<typeof import("../recorded/c81-kdlh/itws.json")>, Recorded<Answer<"/api/live/itws">>>;
  "c81-kdlh/saa.json": Is<JsonOf<typeof import("../recorded/c81-kdlh/saa.json")>, Recorded<Answer<"/api/live/saa">>>;
  "c81-kdlh/checkpoint-notes.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/checkpoint-notes.json")>,
    Recorded<Answer<"/api/checkpoint-notes/route", "post">>
  >;
  "c81-kdlh/notams-ranked.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/notams-ranked.json")>,
    Recorded<Answer<"/api/notams/ranked", "post">>
  >;
  "c81-kdlh/departure-window.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/departure-window.json")>,
    Recorded<Answer<"/api/departure-window", "post">>
  >;
  "c81-kdlh/route-profile.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/route-profile.json")>,
    Recorded<Answer<"/api/route-profile">>
  >;
  "c81-kdlh/route-profile-weather.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/route-profile-weather.json")>,
    Recorded<Answer<"/api/route-profile/weather">>
  >;
  "c81-kdlh/copilot-around.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/copilot-around.json")>,
    Recorded<Answer<"/api/copilot/around">>
  >;
  "c81-kdlh/airspace-ahead.json": Is<
    JsonOf<typeof import("../recorded/c81-kdlh/airspace-ahead.json")>,
    Recorded<Answer<"/api/airspace/ahead">>
  >;
  "c81-kisw-kdlh/course.json": Is<JsonOf<typeof import("../recorded/c81-kisw-kdlh/course.json")>, Recorded<Answer<"/api/course">>>;
  "c81-kisw-kdlh/checkpoints.json": Is<
    JsonOf<typeof import("../recorded/c81-kisw-kdlh/checkpoints.json")>,
    Recorded<Answer<"/api/checkpoints">>
  >;
  "c81-kisw-kdlh/airport-kisw.json": Is<
    JsonOf<typeof import("../recorded/c81-kisw-kdlh/airport-kisw.json")>,
    Recorded<Answer<"/api/airport/{ident}">>
  >;
  "c81-kmsn-kdlh/course.json": Is<JsonOf<typeof import("../recorded/c81-kmsn-kdlh/course.json")>, Recorded<Answer<"/api/course">>>;
  "c81-kmsn-kdlh/checkpoints.json": Is<
    JsonOf<typeof import("../recorded/c81-kmsn-kdlh/checkpoints.json")>,
    Recorded<Answer<"/api/checkpoints">>
  >;
  "tfrs.json": Is<JsonOf<typeof import("../recorded/tfrs.json")>, Recorded<Answer<"/api/tfrs">>>;
  "nearest/c81.json": Is<JsonOf<typeof import("../recorded/nearest/c81.json")>, Recorded<Answer<"/api/airports/nearest">>>;
};

const text = (name: string) => readFileSync(new URL(`../recorded/${name}`, import.meta.url), "utf8");

/** A recording, by its path under e2e/recorded, as the answer it is. */
export const recording = <Name extends keyof Recordings>(name: Name): Recordings[Name] => JSON.parse(text(name));

type Answers<P extends keyof paths, M extends Method> = Answer<P, M> | Recorded<Answer<P, M>>;
type Made<P extends keyof paths, M extends Method> = (url: URL, route: Route) => Answers<P, M> | Promise<Answers<P, M>>;

export class Planner {
  constructor(private readonly page: Page) {}

  /** `path` answered with `body` (or what `body` makes of the ask), for
   *  the asks `when` picks out (all of them by default). */
  async answer<P extends PlannerPath<M>, M extends Method = "get">(
    path: P,
    body: Answers<P, M> | Made<P, M>,
    { method = "get" as M, when = () => true, status = 200 }: { method?: M; when?: (url: URL) => boolean; status?: number } = {},
  ) {
    const address = gatewayPath(path);
    await this.page.route(
      (url) => address.test(url.pathname) && when(url),
      async (route) => {
        if (route.request().method().toLowerCase() !== method) return route.fallback();
        const url = new URL(route.request().url());
        const json = typeof body === "function" ? await (body as Made<P, M>)(url, route) : body;
        await route.fulfill({ status, json });
      },
    );
  }

  /** A route's course, checkpoints and nav log from its recording
   *  (e2e/recorded/<name>/), for the asks `mine` picks out; the course's
   *  chart is the live planner's, so the tiles still draw. */
  private async flight(name: "c81-kdlh" | "c81-kmsn-kdlh" | "c81-kisw-kdlh", mine: (url: URL) => boolean) {
    const course = recording(`${name}/course.json`);
    await this.answer(
      "/api/course",
      async (url, route) => {
        url.searchParams.delete("stops");
        // With no stack (e2e/noStack.ts) the recording is the chart too.
        const chart = NO_STACK ? course : ((await (await route.fetch({ url: url.toString() })).json()) as Answer<"/api/course">);
        const { departure, destination, stops, distance_nm, bearing_deg, course_line } = course;
        return { ...chart, departure, destination, stops, distance_nm, bearing_deg, course_line };
      },
      { when: mine },
    );
    await this.answer("/api/checkpoints", recording(`${name}/checkpoints.json`), { when: mine });
    // The nav log is a stream of lines (application/x-ndjson), not one answer.
    await this.page.route(
      (url) => url.pathname === "/api/planner/navlog" && mine(url),
      (route) => route.fulfill({ contentType: "application/x-ndjson", body: text(`${name}/navlog.ndjson`) }),
    );
  }

  /** C81 to KDLH direct in a C172 with its checkpoints (the 10-29-2026
   *  cycle): planned cold on CI's runner its cruise altitudes took over a
   *  minute ("Planning Altitudes…" at route-line.spec's minute, run
   *  45127491141), and the suggested routes, which wait for the plan
   *  (useRouteWays), never came in time. */
  direct() {
    return this.flight(
      "c81-kdlh",
      (url) => url.searchParams.get("dep") === "C81" && url.searchParams.get("dest") === "KDLH" && !url.searchParams.get("stops"),
    );
  }

  /** C81 to KDLH's Brief and what the plan panel asks beside it: both
   *  fields, the weather briefing, the route options, the stops along,
   *  the live feeds' quiet answers, the NOTAMs, the checkpoint notes and
   *  the departure window (e2e/recorded/c81-kdlh), for the asks of that
   *  route. The weather is of the day it was recorded, not NOON's. */
  async brief() {
    const ask = (url: URL) => url.searchParams.get("dep") === "C81" && url.searchParams.get("dest") === "KDLH";
    const field = (ident: string) => (url: URL) => url.pathname.endsWith(`/airport/${ident}`);
    await this.answer("/api/airport/{ident}", recording("c81-kdlh/airport-c81.json"), { when: field("C81") });
    await this.answer("/api/airport/{ident}", recording("c81-kdlh/airport-kdlh.json"), { when: field("KDLH") });
    await this.answer("/api/briefing", recording("c81-kdlh/briefing.json"), { when: ask });
    await this.answer("/api/route-options", recording("c81-kdlh/route-options.json"), { when: ask });
    await this.answer("/api/stops/along", recording("c81-kdlh/stops-along.json"), { when: ask });
    await this.answer("/api/live/itws", recording("c81-kdlh/itws.json"));
    await this.answer("/api/live/saa", recording("c81-kdlh/saa.json"));
    await this.answer("/api/checkpoint-notes/route", recording("c81-kdlh/checkpoint-notes.json"), { method: "post" });
    await this.answer("/api/notams/ranked", recording("c81-kdlh/notams-ranked.json"), { method: "post" });
    await this.answer("/api/departure-window", recording("c81-kdlh/departure-window.json"), { method: "post" });
  }

  /** C81 to KDLH with the fuel stop KISW, which the direct plan's nav log
   *  asks for (it is 2.1 gal short in a C172, see recorded/c81-kdlh): the
   *  page plans that route next, and KISW's field with it. */
  async fuelStop() {
    await this.flight("c81-kisw-kdlh", (url) => url.searchParams.get("stops") === "KISW");
    await this.answer("/api/airport/{ident}", recording("c81-kisw-kdlh/airport-kisw.json"), {
      when: (url) => url.pathname.endsWith("/airport/KISW"),
    });
    await this.answer("/api/airport/{ident}/forecast-wind", null, { when: (url) => url.pathname.includes("/airport/KDLH/") });
  }

  /** Everything the plan panel asks for C81 to KDLH, as a pilot's first
   *  look at its Brief: the direct plan, the fuel stop its nav log asks
   *  for, and the Brief's own asks. */
  async briefed() {
    await this.direct();
    await this.fuelStop();
    await this.brief();
  }

  /** The dry run's own asks along C81 to KDLH: the route's profile and
   *  its weather, the airspace ahead and the copilot's look around. */
  async dryRun() {
    const ask = (url: URL) => url.searchParams.get("dep") === "C81" && url.searchParams.get("dest") === "KDLH";
    await this.answer("/api/route-profile", recording("c81-kdlh/route-profile.json"), { when: ask });
    await this.answer("/api/route-profile/weather", recording("c81-kdlh/route-profile-weather.json"), { when: ask });
    await this.answer("/api/copilot/around", recording("c81-kdlh/copilot-around.json"));
    await this.answer("/api/airspace/ahead", recording("c81-kdlh/airspace-ahead.json"));
  }

  /** The airports nearest the page's own position, from the recording
   *  for C81 (the stack's start), whatever position is asked. */
  nearest() {
    return this.answer("/api/airports/nearest", recording("nearest/c81.json"));
  }

  /** C81 to KDLH through KMSN (stops.spec): its two hops' chart has never
   *  been read on CI's runner. */
  throughMadison() {
    return this.flight("c81-kmsn-kdlh", (url) => url.searchParams.get("stops") === "KMSN");
  }

  /** Any recorded route (e2e/recorded/routes, scripts/dev/record-route.py):
   *  its course, checkpoints, nav log, briefing, route options, stops along
   *  and notes, and the fields of its points, for the asks that name it,
   *  the live feeds quiet, the TFRs of the day it was recorded and the
   *  airports nearest. */
  async routes() {
    await answerRoutes(this, this.page);
    await answerSent(this.page);
    await this.answer("/api/live/itws", recording("c81-kdlh/itws.json"));
    await this.answer("/api/live/saa", recording("c81-kdlh/saa.json"));
    await this.answer("/api/tfrs", recording("tfrs.json"));
    await this.nearest();
  }

  /** The recorded briefing of a recorded route, changed by `change`. */
  briefingAs(change: (json: Record<string, unknown>, url: URL) => void | Promise<void>) {
    return briefingAs(this, change);
  }

  /** The recording of an ask by its path and query (recorded/asks.json), for a spec that changes it. */
  recordedAt(url: URL) {
    return recordedAt(url);
  }
}
