import { existsSync, readFileSync } from "node:fs";
import type { Page } from "@playwright/test";
import { NO_STACK } from "../noStack";
import type { Answer, Planner, Recorded } from "./planner";
import type { RouteRecordings } from "./routeRecordings";

/*
 * Any route's planner answers from recordings (e2e/recorded/routes, made by
 * scripts/dev/record-route.py): the course, checkpoints and nav log the plan
 * is made of, and the briefing, route options, stops along and checkpoint
 * notes the panel asks beside it, each the recording of the route the ask
 * names (its departure, stops and destination). A route nobody recorded is
 * not answered: it goes to the stack, and the spec's log of asks shows it.
 */

type Note = Recorded<Answer<"/api/checkpoint-notes/route", "post">>;
export type RouteBundle = {
  course: Recorded<Answer<"/api/course">>;
  // What follows the course is left out where a spec asks for nothing past it.
  checkpoints?: Recorded<Answer<"/api/checkpoints">>;
  /** The nav log as it was sent: a stream of lines, not one answer. */
  navlog?: string;
  briefing?: Recorded<Answer<"/api/briefing">>;
  routeOptions?: Recorded<Answer<"/api/route-options">>;
  stopsAlong?: Recorded<Answer<"/api/stops/along">>;
  notes?: Note;
  notams?: Recorded<Answer<"/api/notams/ranked", "post">>;
  window?: Recorded<Answer<"/api/departure-window", "post">>;
};
type JsonOf<Module> = Omit<Module, "default">;
/** What a field's card asks of the planner: the field, its NOTAMs, photos and services. */
type Field = {
  /** A place with no airport (a waypoint, a pilot's own point): the planner's 404, its detail. */
  missing?: string;
  field?: Recorded<Answer<"/api/airport/{ident}">>;
  notams?: Recorded<Answer<"/api/airport/{ident}/notams">>;
  photos?: Recorded<Answer<"/api/airport/{ident}/photos">>;
  services?: Recorded<Answer<"/api/airport/{ident}/services">>;
};
type Search = Recorded<Answer<"/api/airports/search">>;

/** Each recorded route is the bundle it must be, or this fails naming the field. */
type Fit<T extends { [K in keyof RouteRecordings]: RouteBundle }> = T;
/** @public A compile-time check: unused by design, it fails tsc when a recording no longer fits. */
export type Bundles = Fit<{ [K in keyof RouteRecordings]: JsonOf<RouteRecordings[K]> }>;

const recorded = (name: string) => new URL(`../recorded/${name}`, import.meta.url);
const read = (name: string) => readFileSync(recorded(name), "utf8");

/** A recorded route's name: its points joined by "_", anything but a
 *  letter, figure, dot or dash (an "@" place's comma) a dash. */
const keyOf = (points: string[]) => points.map((point) => point.replace(/[^A-Za-z0-9.-]/g, "-")).join("_");

const cache = new Map<string, RouteBundle | undefined>();
const bundle = (key: string): RouteBundle | undefined => {
  if (!cache.has(key)) cache.set(key, existsSync(recorded(`routes/${key}.json`)) ? JSON.parse(read(`routes/${key}.json`)) : undefined);
  return cache.get(key);
};

/** The route an ask names, as a recording's key. */
const routeOf = (dep?: string | null, stops?: string | null, dest?: string | null) =>
  dep && dest ? keyOf([dep, ...(stops ? stops.split(",") : []), dest]) : "";
const asked = (url: URL) => bundle(routeOf(url.searchParams.get("dep"), url.searchParams.get("stops"), url.searchParams.get("dest")));
/** Whether the route an ask names has that part recorded. */
const has = (part: keyof RouteBundle) => (url: URL) => asked(url)?.[part] !== undefined;

type FitFields<T extends Record<string, Field>> = T;
/** @public A compile-time check: unused by design, it fails tsc when a recording no longer fits. */
export type Fields = FitFields<JsonOf<typeof import("../recorded/airports.json")>>;
type FitSearches<T extends Record<string, Search>> = T;
/** @public A compile-time check: unused by design, it fails tsc when a recording no longer fits. */
export type Searches = FitSearches<JsonOf<typeof import("../recorded/searches.json")>>;

type Ask = unknown;
const tables = new Map<string, Record<string, unknown>>();
const table = <T>(name: string) => {
  if (!tables.has(name)) tables.set(name, existsSync(recorded(name)) ? JSON.parse(read(name)) : {});
  return tables.get(name) as Record<string, T>;
};
const fields = () => table<Field>("airports.json");

/** Whether a field's card is recorded whole: the field and what its card asks beside it. */
export const cardRecorded = (ident: string) => {
  const field = fields()[ident];
  return !!field?.field && (["notams", "photos", "services"] as const).every((part) => field[part] !== undefined);
};

/** What a card of a recorded field asks beside the field: the part of it the path ends with. */
const cardPart = (url: URL) => /\/airport\/([^/]+)\/(notams|photos|services)$/.exec(url.pathname);

/** A recorded field's answer for an ask of it or a part of its card, and the
 *  recorded search for a search, whatever spec asks (e2e/noStack.ts's
 *  fallback): undefined where none is recorded. */
export function recordedPlace(url: URL): { status: number; json: unknown } | undefined {
  const path = url.pathname.slice("/api/planner".length);
  if (path === "/airports/search") {
    const found = table<Search>("searches.json")[url.search.slice(1)];
    return found === undefined ? undefined : { status: 200, json: found };
  }
  const asked = /^\/airport\/([^/]+)(?:\/(notams|photos|services))?$/.exec(path);
  const field = asked ? fields()[decodeURIComponent(asked[1]!)] : undefined;
  if (!field) return undefined;
  if (field.missing) return { status: 404, json: { detail: field.missing } };
  const part = asked![2] as "notams" | "photos" | "services" | undefined;
  const json = part ? field[part] : field.field;
  return json === undefined ? undefined : { status: 200, json };
}

/** The parts of a recorded route asked by GET, by the path asked (answerRoutes's). */
const PLAN_PARTS: Record<string, "course" | "checkpoints" | "navlog" | "briefing" | "routeOptions" | "stopsAlong"> = {
  "/course": "course",
  "/checkpoints": "checkpoints",
  "/navlog": "navlog",
  "/briefing": "briefing",
  "/route-options": "routeOptions",
  "/stops/along": "stopsAlong",
};

/** A recorded route's answer for a GET of its plan or its panel, whatever
 *  spec asks (e2e/noStack.ts's fallback, as recordedPlace is a field's):
 *  undefined where none is recorded. */
export function recordedRoute(url: URL): { contentType: string; body: string } | undefined {
  const part = PLAN_PARTS[url.pathname.slice("/api/planner".length)];
  const answer = part ? asked(url)?.[part] : undefined;
  if (answer === undefined) return undefined;
  if (typeof answer === "string") return { contentType: "application/x-ndjson", body: answer };
  return { contentType: "application/json", body: JSON.stringify(answer) };
}

/** Any other answer, by its path and query as the page sends them (e2e/recorded/asks.json): its type is the planner's, the file holds no check. */
export const recordedAt = (url: URL) => table<Ask>("asks.json")[url.pathname.slice("/api/planner".length) + url.search];

export async function answerRoutes(planner: Planner, page: Page) {
  await planner.answer(
    "/api/course",
    async (url, route) => {
      const recorded = asked(url)!.course;
      const { departure, destination, stops, distance_nm, bearing_deg, course_line } = recorded;
      // The chart is the live planner's, for the course without its stops, so the tiles still draw;
      // with no stack (e2e/noStack.ts), the recording's own.
      url.searchParams.delete("stops");
      // A test that ends while the live chart is still asked closes the page
      // under the fetch; its failure then belonged to no test and failed the
      // shard ("1 error was not a part of any test", e2e 15/16 of run
      // 46518095031). Once the page is closed the answer is no one's, so the
      // recording stands in; a failure while the page is open still fails.
      const live = async () => (await (await route.fetch({ url: url.toString() })).json()) as Answer<"/api/course">;
      const chart = NO_STACK
        ? recorded
        : await live().catch((error: unknown) => {
            if (page.isClosed()) return recorded;
            throw error;
          });
      return { ...chart, departure, destination, stops, distance_nm, bearing_deg, course_line };
    },
    { when: has("course") },
  );
  await planner.answer("/api/checkpoints", (url) => asked(url)!.checkpoints!, { when: has("checkpoints") });
  // The nav log is a stream of lines (application/x-ndjson), not one answer.
  await page.route(
    (url) => url.pathname === "/api/planner/navlog" && has("navlog")(url),
    (route) => route.fulfill({ contentType: "application/x-ndjson", body: asked(new URL(route.request().url()))!.navlog }),
  );
  await planner.answer("/api/briefing", (url) => asked(url)!.briefing!, { when: has("briefing") });
  await planner.answer("/api/route-options", (url) => asked(url)!.routeOptions!, { when: has("routeOptions") });
  await planner.answer("/api/stops/along", (url) => asked(url)!.stopsAlong!, { when: has("stopsAlong") });
  // The asks that post the route: the recording of the route the body names.
  await page.route(
    (url) => /\/(checkpoint-notes\/route|notams\/ranked|departure-window)$/.test(url.pathname),
    async (route) => {
      if (route.request().method() !== "POST") return route.fallback();
      const ask = route.request().postDataJSON();
      const stops = Array.isArray(ask.stops) ? ask.stops.join(",") : ask.stops;
      const mine = bundle(routeOf(ask.departure_ident ?? ask.dep, stops, ask.destination_ident ?? ask.dest));
      const which = new URL(route.request().url()).pathname;
      const json = which.endsWith("notams/ranked") ? mine?.notams : which.endsWith("departure-window") ? mine?.window : mine?.notes;
      return json ? route.fulfill({ json }) : route.fallback();
    },
  );
  const ident = (url: URL) => decodeURIComponent(url.pathname.split("/").at(-1)!);
  const lone = (url: URL) => /\/airport\/[^/]+$/.test(url.pathname);
  await planner.answer("/api/airport/{ident}", (url) => fields()[ident(url)]!.field!, {
    when: (url) => lone(url) && !!fields()[ident(url)]?.field,
  });
  await page.route(
    (url) => lone(url) && !!fields()[ident(url)]?.missing,
    (route) => route.fulfill({ status: 404, json: { detail: fields()[ident(new URL(route.request().url()))]!.missing } }),
  );
  const card = (part: "notams" | "photos" | "services") => (url: URL) => {
    const found = cardPart(url);
    return found?.[2] === part && fields()[found[1]!]?.[part] !== undefined;
  };
  await planner.answer("/api/airport/{ident}/notams", (url) => fields()[cardPart(url)![1]!]!.notams!, { when: card("notams") });
  await planner.answer("/api/airport/{ident}/photos", (url) => fields()[cardPart(url)![1]!]!.photos!, { when: card("photos") });
  await planner.answer("/api/airport/{ident}/services", (url) => fields()[cardPart(url)![1]!]!.services!, { when: card("services") });
  const searched = (url: URL) => table<Search>("searches.json")[url.search.slice(1)];
  await page.route(
    (url) => url.pathname.startsWith("/api/planner/") && recordedAt(url) !== undefined,
    (route) => route.fulfill({ json: recordedAt(new URL(route.request().url())) }),
  );
  await planner.answer("/api/airports/search", (url) => searched(url)!, { when: (url) => !!searched(url) });
  await planner.answer("/api/airport/{ident}/forecast-wind", null, { when: (url) => url.pathname.endsWith("/forecast-wind") });
}

/** The recorded briefing of the route asked, changed by `change` on its way
 *  in (a spec that puts a crosswind or a quiet day into the weather). It
 *  answers after `answerRoutes`, so it takes the asks of a recorded route. */
export const briefingAs = (planner: Planner, change: (json: Record<string, unknown>, url: URL) => void | Promise<void>) =>
  planner.answer(
    "/api/briefing",
    async (url) => {
      const json = structuredClone(asked(url)!.briefing!);
      await change(json as Record<string, unknown>, url);
      return json;
    },
    { when: has("briefing") },
  );

/** An answer as the planner sent it (e2e/recorded/sent.json, record-route.py
 *  --sent): its status, type and body, for an error the other tables cannot
 *  hold or a nav log asked with more than its route. Keyed by the ask as the
 *  page sends it, "GET /path?query" or "POST /path {body}"; answered ahead of
 *  the routes' bundles, so the exact ask wins. */
type Sent = { status: number; type: string; body: string };
export async function answerSent(page: Page) {
  const sentFor = (method: string, url: URL, body: string | null) =>
    table<Sent>("sent.json")[`${method} ${url.pathname.slice("/api/planner".length)}${url.search}${body ? ` ${body}` : ""}`];
  await page.route(
    (url) => url.pathname.startsWith("/api/planner/"),
    (route) => {
      const ask = route.request();
      const sent = sentFor(ask.method(), new URL(ask.url()), ask.postData());
      return sent ? route.fulfill({ status: sent.status, contentType: sent.type, body: sent.body }) : route.fallback();
    },
  );
}
