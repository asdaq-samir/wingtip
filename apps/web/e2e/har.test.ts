import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { Ajv2020 } from "ajv/dist/2020.js";
import { describe, expect, test } from "vitest";
import { asRecorded, BODIES, HAR_DIR, SECRET_HEADER, type Har } from "./har";

/*
 * The committed HARs (e2e/har.ts; docs/CI.md, "HAR specs"), checked on every
 * pull request by guards:har: no secret in them, every body they name there
 * and none left over, and every JSON answer still the answer the planner's
 * and the gateway's documents describe, so a field renamed there fails here
 * rather than on a page that quietly draws nothing.
 */

const hars = readdirSync(HAR_DIR)
  .filter((f) => f.endsWith(".har"))
  .map((f) => ({ name: f, har: JSON.parse(readFileSync(join(HAR_DIR, f), "utf8")) as Har }));
const entries = hars.flatMap(({ name, har }) => har.log.entries.map((entry) => ({ name, entry })));

/** The two documents, by the gateway path their own paths answer at: the
 *  planner's behind /api/planner (its /api/x is the gateway's
 *  /api/planner/x), the gateway's as they are. */
const DOCUMENTS = [
  { id: "planner", file: "../../services/planner/openapi.json", at: (path: string) => path.replace(/^\/api\//, "/api/planner/") },
  { id: "gateway", file: "../../services/gateway/openapi.json", at: (path: string) => path },
];
type Operation = { responses?: Record<string, { content?: Record<string, unknown> }> };
type Document = { paths: Record<string, Record<string, Operation>> };

// The documents' own words beside the schemas' (x-gateway, discriminator,
// example) and their formats are no part of an answer's shape.
const ajv = new Ajv2020({ strict: false, validateFormats: false, allErrors: true });
const operations = DOCUMENTS.flatMap(({ id, file, at }) => {
  const doc = JSON.parse(readFileSync(file, "utf8")) as Document;
  ajv.addSchema(doc, id);
  return Object.entries(doc.paths).map(([path, methods]) => ({
    id,
    path,
    methods,
    // The gateway's /api/planner/** (its forwarding) is literal here, so
    // a planner path is the planner document's.
    pattern: new RegExp(
      `^${at(path)
        .replace(/[.*+?^$()|[\]\\]/g, "\\$&")
        .replace(/\{[^}]+\}/g, "[^/]+")}$`,
    ),
  }));
});
const pointer = (...parts: string[]) => parts.map((p) => p.replaceAll("~", "~0").replaceAll("/", "~1")).join("/");

/** The schema a recorded answer is held to, or why there is none. */
function schemaOf(method: string, url: URL, status: number) {
  const found = operations.filter((o) => o.pattern.test(url.pathname));
  // The most specific path first: /api/airport/{ident} after /api/airport/index.
  const op = found.sort((a, b) => a.path.split("{").length - b.path.split("{").length)[0];
  const responses = op?.methods[method.toLowerCase()]?.responses;
  if (!op || !responses) return `${method} ${url.pathname} is in neither document`;
  const code = String(status) in responses ? String(status) : "default";
  if (!responses[code]?.content?.["application/json"]) return undefined;
  return `${op.id}#/${pointer("paths", op.path, method.toLowerCase(), "responses", code, "content", "application/json", "schema")}`;
}

describe("the committed HARs", () => {
  test("carry no cookie, session or XSRF header", () => {
    const secret = entries.flatMap(({ name, entry: { request, response } }) => [
      ...[...request.headers, ...response.headers].filter((h) => SECRET_HEADER.test(h.name)).map((h) => `${name}: ${h.name}`),
      ...(request.cookies?.length || response.cookies?.length ? [`${name}: cookies on ${request.url}`] : []),
    ]);
    expect([...new Set(secret)]).toEqual([]);
  });

  test("name only bodies in the store, and the store holds no other", () => {
    const named = new Set(
      entries.flatMap(({ entry }) => [entry.request.postData?._file, entry.response.content._file]).filter((f): f is string => !!f),
    );
    const stored = new Set(readdirSync(join(HAR_DIR, BODIES)).map((f) => `${BODIES}/${f}`));
    expect(
      [...named].filter((f) => !stored.has(f)),
      "named but not in the store",
    ).toEqual([]);
    expect(
      [...stored].filter((f) => !named.has(f)),
      "in the store and named by no HAR: git rm them",
    ).toEqual([]);
  });

  test("answer as the planner's and the gateway's documents say", () => {
    // Each body held to each schema once: most are in many HARs.
    const checked = new Set<string>();
    const wrong = entries.flatMap(({ name, entry: { request, response } }) => {
      const file = response.content._file;
      if (!response.content.mimeType?.startsWith("application/json") || !file || response.status >= 300) return [];
      const ref = schemaOf(request.method, new URL(request.url), response.status);
      if (!ref?.includes("#")) return ref ? [`${name}: ${ref}`] : [];
      if (checked.has(`${ref} ${file}`)) return [];
      checked.add(`${ref} ${file}`);
      const validate = ajv.getSchema(ref) ?? ajv.compile({ $ref: ref });
      const body: unknown = JSON.parse(readFileSync(join(HAR_DIR, file), "utf8"));
      return validate(body) ? [] : [`${name}: ${request.method} ${request.url}: ${ajv.errorsText(validate.errors, { dataVar: "answer" })}`];
    });
    expect([...new Set(wrong)]).toEqual([]);
  });
});

describe("an ask as its HARs key it", () => {
  const recorded = (...urls: string[]) => ({
    asks: new Set(urls.map((u) => `GET ${u}`)),
    gets: urls.map((raw) => ({ raw, url: new URL(raw) })),
    posts: [],
    entries: [],
  });
  const AHEAD = "http://localhost/api/planner/airspace/ahead";

  test("a feed asked where the airplane is, the recorded one of its feed nearest it", () => {
    const har = recorded(
      `${AHEAD}?lat=42.4&lon=-88.1&track=315`,
      `${AHEAD}?lat=42.6&lon=-88.3&track=315`,
      "http://localhost/api/planner/copilot/around?lat=42.41&lon=-88.14",
    );
    expect(asRecorded(`${AHEAD}?lat=42.410000000000004&lon=-88.14&track=315&gs=130`, "GET", har)).toBe(
      `${AHEAD}?lat=42.4&lon=-88.1&track=315`,
    );
    expect(asRecorded(`${AHEAD}?lat=42.59&lon=-88.29&track=316`, "GET", har)).toBe(`${AHEAD}?lat=42.6&lon=-88.3&track=315`);
  });

  test("the chart's cycle and ahead, there or not as the frames fell, are taken off", () => {
    const course = "http://localhost/api/planner/course?dep=C81&dest=KDLH";
    expect(asRecorded(`${course}&c=11-26-2026`, "GET", recorded(course))).toBe(course);
    expect(asRecorded(`${course}&ahead=true`, "GET", recorded())).toBe(course);
  });

  test("one asked exactly as recorded stays, and a feed with none recorded fails as unrecorded", () => {
    const har = recorded(`${AHEAD}?lat=42.4&lon=-88.1`);
    expect(asRecorded(`${AHEAD}?lat=42.4&lon=-88.1`, "GET", har)).toBe(`${AHEAD}?lat=42.4&lon=-88.1`);
    const around = "http://localhost/api/planner/copilot/around?lat=42.4&lon=-88.1";
    expect(asRecorded(around, "GET", har)).toBe(around);
  });
});
