import { useEffect, useState } from "react";
import { queryOptions, useQuery, useQueryClient, type QueryClient } from "@tanstack/react-query";
import { api } from "./api/client";
import { callEngineJson, engineReady, type EngineInput } from "./engine/engine";

/** One answer: an airport, or with `fixes` a waypoint (`kind` "fix"). */
export type AirportSearchRow = Awaited<ReturnType<typeof api.airportSearch>>[number];

/** A row of the phone's own copy: `whole` where an open field's ident is
 *  what is typed whole (KOSH, or OSH its FAA ID), which a navaid of the
 *  same ident is put after (useAirportSearch's merge). */
export type LocalSearchRow = AirportSearchRow & { whole?: true };

/** One airport of the planner's index (wingtip.airports.search_index): the
 *  ident pilots use, its name, town and state, its size rank (0 large to
 *  3 other), where it is, and the idents it is also found by. An index
 *  kept from before it said where (a day's, in the browser's cache) has
 *  the idents straight after the size. */
type Entry = [ident: string, name: string, town: string, state: string, size: number, ...rest: (number | string)[]];

export interface AirportIndex {
  rows: Entry[];
  /** Each row's latitude and longitude; NaN where the index does not say. */
  lat: Float64Array;
  lon: Float64Array;
  /** Each row's idents, upper-cased: the one shown and the others. */
  keys: string[][];
  /** Each row's idents, name and town upper-cased, a space before every
   *  word: what a search may answer, read before the engine is asked, so
   *  only the rows with a word that starts with what is typed are sent. */
  hay: string[];
  /** Each row as the engine's airport_search reads a field, written as
   *  JSON once (a first letter sends thousands, stringified again at each
   *  letter), its closing brace left off for `places`. */
  fields: string[];
  /** Each row's place as the field's last members, `,"lat":…,"lon":…`
   *  ("" where the index does not say): sent only with a `near`, the one
   *  thing the engine reads it for. Two numbers a field were a third of
   *  the engine's time reading a first letter's input. */
  places: string[];
  /** Each row's label where NASR lists the field as closed ("Closed
   *  indefinitely", the engine's field_status, as the planner sends it);
   *  null where it is open. Never offered to land (decision 0043). */
  closed: (string | null)[];
  /** Each row's use where it is not a public-use field the armed services
   *  do not own (the planner's `use`, NASR APT_BASE's FACILITY_USE_CODE and
   *  OWNERSHIP_TYPE_CODE): "private", "military" or "joint"; null else. */
  use: (FieldUse | null)[];
}

/** One field as the engine's airport_search reads it. */
type SearchField = EngineInput<"airport_search">["fields"][number];

/** Who may use a field, as the planner's index and search say it. */
export type FieldUse = "private" | "military" | "joint";

/** A field's use as a search row marks it, the word Nearest says it with. */
export const USE_WORDS: Record<FieldUse, string> = { private: "Private", military: "Military", joint: "Joint use" };

/**
 * The index's lookups: each row's idents, the words a search reads and
 * the field the engine is given, and nothing sorted -- a search reads
 * every row (searchIndex). The planner's own sorted lists, copied here at
 * first, took a third of a second of a phone's main thread to sort as the
 * page opened, its longest task (measured 2026-10-09, CPU 4x).
 */
export function indexOf(rows: Entry[], closed: Record<string, string> = {}, use: Record<string, FieldUse> = {}): AirportIndex {
  const placed = (row: Entry) => typeof row[5] === "number";
  const keys = rows.map((row) => [row[0].toUpperCase(), ...(row.slice(placed(row) ? 7 : 5) as string[]).map((k) => k.toUpperCase())]);
  return {
    rows,
    lat: Float64Array.from(rows, (row) => (placed(row) ? (row[5] as number) : NaN)),
    lon: Float64Array.from(rows, (row) => (placed(row) ? (row[6] as number) : NaN)),
    keys,
    hay: rows.map(([, name, town], i) => ` ${keys[i]!.join(" ")} ${name} ${town}`.toUpperCase()),
    // Only what a field has: thousands are sent for a first letter.
    fields: rows.map((row, i) => {
      const field: SearchField = { ident: row[0], name: row[1], town: row[2], size: row[4] };
      if (keys[i]!.length > 1) field.keys = keys[i]!.slice(1);
      if (closed[row[0]]) field.closed = closed[row[0]]!;
      return JSON.stringify(field).slice(0, -1);
    }),
    places: rows.map((row) => (placed(row) ? `,"lat":${JSON.stringify(row[5])},"lon":${JSON.stringify(row[6])}` : "")),
    closed: rows.map(([ident]) => closed[ident] ?? null),
    use: rows.map(([ident]) => use[ident] ?? null),
  };
}

/** Each index's last search, what was typed and the rows that may answer it. */
const lastScan = new WeakMap<AirportIndex, { query: string; rows: number[] }>();

/**
 * The airports answering what is typed, in the order the engine's
 * airport_search gives them, the very rule the planner's search_airports
 * asks: the ident typed whole first, then the idents it starts, then a
 * word of the name or town; within each, an open field before one NASR
 * lists as closed (labelled, never first, decision 0043), the bigger
 * first, a name that starts with it, the nearest to `near`; eight at
 * most. On the phone, at once, where each letter's question waited on
 * the planner. The engine is given only the rows with a word that starts
 * with what is typed (`hay`), and a letter added reads only the last
 * search's: every row "KOS" may answer, "KO" may.
 */
export function searchIndex(
  index: AirportIndex,
  typed: string,
  limit = 8,
  near: readonly { lat: number; lon: number }[] = [],
): LocalSearchRow[] {
  const query = typed.trim().toUpperCase();
  if (!query) return [];
  const word = ` ${query}`;
  const last = lastScan.get(index);
  const pool = last && query.startsWith(last.query) ? last.rows : null;
  const rows = pool ? pool.filter((row) => index.hay[row]!.includes(word)) : [];
  if (!pool) for (let row = 0; row < index.hay.length; row++) if (index.hay[row]!.includes(word)) rows.push(row);
  lastScan.set(index, { query, rows });
  const placed = near.length > 0;
  const { picks } = askSearch(
    { query, limit, near: near.map(({ lat, lon }) => ({ lat, lon })) },
    rows.map((row) => `${index.fields[row]}${placed ? index.places[row] : ""}}`),
  );
  return picks.map(({ at, whole }) => {
    const row = rows[at]!;
    const [ident, name, town, state] = index.rows[row]!;
    return {
      ...(whole ? { whole } : {}),
      ident,
      name,
      municipality: town || null,
      region: state ? `US-${state}` : null,
      kind: "airport",
      closed: index.closed[row]!,
      use: index.use[row]!,
    };
  });
}

/** The engine's airport_search asked with `fields` as the index keeps
 *  them, already JSON, put in the input as they are. */
function askSearch(head: Omit<EngineInput<"airport_search">, "fields">, fields: string[]) {
  const json = JSON.stringify(head);
  return callEngineJson("airport_search", `${json.slice(0, -1)},"fields":[${fields.join(",")}]}`);
}

/** The rows the engine is first asked with once the index is read: a
 *  few, with a place, enough for every part of the search to be compiled.
 *  The browser compiles a WebAssembly function at its first call, and a
 *  first letter typed paid for that: 30 to 35 ms against 15 to 18 for the
 *  same search again (CPU 4x, "K", 2026-12-04). */
const WARM_ROWS = 100;

/** One search, unshown, once the index is read and the engine is in, at
 *  the page's idle: the first letter the pilot types then finds the
 *  engine's search compiled. */
function warmSearch(index: AirportIndex) {
  const fields = index.fields.slice(0, WARM_ROWS).map((field, row) => `${field}${index.places[row]}}`);
  void engineReady.then(() => whenIdle(() => askSearch({ query: "A", near: [{ lat: 0, lon: 0 }] }, fields)));
}

/** Once the page has nothing else to do: what is put off until then.
 *  Safari has no requestIdleCallback; two seconds stand in for it there. */
function useIdle(): boolean {
  const [idle, setIdle] = useState(false);
  useEffect(() => {
    const wait = window.requestIdleCallback ?? ((go: () => void) => window.setTimeout(go, 2000));
    const stop = window.cancelIdleCallback ?? window.clearTimeout;
    const id = wait(() => setIdle(true), { timeout: 4000 });
    return () => stop(id);
  }, []);
  return idle;
}

/** Once the pilot goes to type: a field of the page focused, the
 *  keyboard on its way up. */
function useFocused(): boolean {
  const [focused, setFocused] = useState(false);
  useEffect(() => {
    if (focused) return;
    const go = (e: FocusEvent) => {
      if (e.target instanceof HTMLInputElement) setFocused(true);
    };
    document.addEventListener("focusin", go);
    return () => document.removeEventListener("focusin", go);
  }, [focused]);
  return focused;
}

const INDEX_KEY = ["airportIndex"];
const WARM_KEY = ["airportIndexWarm"];

/** The index, read and kept a day, as the planner says it may be. One
 *  download between the warm and the read: a route's figures read the
 *  index at once (PlanWorkspace's estimate) as the page warms it, and the
 *  two each fetched the half megabyte, 2 to 5 s apiece on a busy planner
 *  (2026-10-28); a read while the warm is out waits on it and reads the
 *  browser's cache. */
function indexQuery(client: QueryClient) {
  return queryOptions({
    queryKey: INDEX_KEY,
    queryFn: async () => {
      if (client.isFetching({ queryKey: WARM_KEY })) await client.ensureQueryData(warmQuery(client)).catch(() => {});
      const { airports, closed, use } = await api.airportIndex();
      const index = await indexInSlices(airports as Entry[], closed, use);
      warmSearch(index);
      return index;
    },
    staleTime: 24 * 60 * 60_000,
    gcTime: Infinity,
    meta: { silent: true },
  });
}

/** The index's bytes downloaded once the page is idle, then read ahead at
 *  the next idle (prefetchQuery), for the first focus to find it read:
 *  read at the focus, its half megabyte of JSON and its lookups were a
 *  long task while the keyboard came up and the first letters were typed.
 *  Nothing to warm where it is read or being read. */
function warmQuery(client: QueryClient) {
  return queryOptions({
    queryKey: WARM_KEY,
    queryFn: async () => {
      if (client.getQueryData(INDEX_KEY) || client.isFetching({ queryKey: INDEX_KEY })) return true;
      await api.warmAirportIndex();
      whenIdle(() => void client.prefetchQuery(indexQuery(client)));
      return true;
    },
    staleTime: Infinity,
    gcTime: Infinity,
    meta: { silent: true },
  });
}

/**
 * The index, read once the pilot goes to type -- a field focused, or
 * something typed (`wanted`), and only where the caller's search is on
 * (`enabled`; a screen that never searches never downloads or reads it);
 * none until it is in, when the planner answers as before. Its bytes are
 * downloaded before that, once the page is idle after opening
 * (useWarmAirportIndex). Asked for and read as the page opened (#156), it
 * put two long tasks in the opening -- reading half a megabyte of JSON and
 * building the lookups, 95 and 64 ms at CPU 4x -- for a search the pilot
 * may not make.
 */
export function useAirportIndex(enabled = true, wanted = false): AirportIndex | null {
  const focused = useFocused();
  const client = useQueryClient();
  useWarmAirportIndex(enabled);
  const { data } = useQuery({ ...indexQuery(client), enabled: enabled && (wanted || focused) });
  return data ?? null;
}

/** The index once it is read: the read in flight, else a new one. For an
 *  event that needs it before the page has it (a search sent round a
 *  field named while the index was still coming), awaited there rather
 *  than held in state for an effect to send. */
export const airportIndexRead = (client: QueryClient): Promise<AirportIndex> => client.ensureQueryData(indexQuery(client));

/** Once the page has nothing else to do; Safari has no
 *  requestIdleCallback, and two seconds stand in for it there. */
function whenIdle(go: () => void) {
  const wait = window.requestIdleCallback ?? ((then: () => void) => window.setTimeout(then, 2000));
  wait(go, { timeout: 4000 });
}

/** A turn of the page's own between two slices of work. */
const yieldToPage = () => new Promise<void>((go) => setTimeout(go, 0));

/** The index's lookups built a slice of rows at a time, the page given a
 *  turn between them: built at once, its 20,000 rows were one long task. */
const SLICE = 2500;
async function indexInSlices(rows: Entry[], closed?: Record<string, string>, use?: Record<string, FieldUse>): Promise<AirportIndex> {
  const parts: AirportIndex[] = [];
  for (let i = 0; i < rows.length; i += SLICE) {
    if (i > 0) await yieldToPage();
    parts.push(indexOf(rows.slice(i, i + SLICE), closed, use));
  }
  const lat = new Float64Array(rows.length);
  const lon = new Float64Array(rows.length);
  parts.forEach((part, k) => {
    lat.set(part.lat, k * SLICE);
    lon.set(part.lon, k * SLICE);
  });
  return {
    rows,
    lat,
    lon,
    keys: parts.flatMap((p) => p.keys),
    hay: parts.flatMap((p) => p.hay),
    fields: parts.flatMap((p) => p.fields),
    places: parts.flatMap((p) => p.places),
    closed: parts.flatMap((p) => p.closed),
    use: parts.flatMap((p) => p.use),
  };
}

/** The index's bytes downloaded once the page is idle, by the page itself
 *  as well as by a search: the planner opens as its tabs alone, no search
 *  in sight, and the first one opened should find them there. */
export function useWarmAirportIndex(enabled = true) {
  const idle = useIdle();
  const client = useQueryClient();
  useQuery({ ...warmQuery(client), enabled: enabled && idle });
}

/** Each index's rows by every ident they are found by, made at the first
 *  lookup. */
const byIdent = new WeakMap<AirportIndex, Map<string, number>>();

/** Where an airport is, from the index the browser keeps (a present
 *  position, "@lat,lon", from itself); null for what the index does not
 *  place -- a waypoint, a pilot's own point. For the route's figures
 *  before the planner's (PlanWorkspace's estimate). */
export function placeOf(index: AirportIndex, ident: string): { lat: number; lon: number } | null {
  if (ident.startsWith("@")) {
    const [lat, lon] = ident.slice(1).split(",").map(Number);
    return Number.isFinite(lat) && Number.isFinite(lon) ? { lat: lat!, lon: lon! } : null;
  }
  const row = rowOf(index, ident);
  if (row === undefined || Number.isNaN(index.lat[row]!)) return null;
  return { lat: index.lat[row]!, lon: index.lon[row]! };
}

/** The index's row for an ident, by any it is found by. */
function rowOf(index: AirportIndex, ident: string): number | undefined {
  let rows = byIdent.get(index);
  if (!rows) {
    rows = new Map();
    for (let i = 0; i < index.keys.length; i++) for (const key of index.keys[i]!) if (!rows.has(key)) rows.set(key, i);
    byIdent.set(index, rows);
  }
  return rows.get(ident.toUpperCase());
}

/** The label of a field NASR lists as closed (the engine's field_status,
 *  as the planner sends it, decision 0043), null where it is open or the
 *  index does not know it (a waypoint, a position) or is not read yet. */
export function closedOf(index: AirportIndex | null | undefined, ident: string): string | null {
  if (!index) return null;
  const row = rowOf(index, ident);
  return row === undefined ? null : index.closed[row]!;
}
