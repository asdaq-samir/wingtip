import { describe, expect, test } from "vitest";
import { closedOf, indexOf, placeOf, searchIndex } from "./airportIndex";
import search from "./fixtures/airportSearch.json";

// The shared fixture the engine's airport_search is held to
// (engine/facade/tests/airport_search.rs), as the planner's index sends
// its fields: ident, name, town, state, size rank, place, other idents.
const INDEX = indexOf(
  search.fields.map((f) => [f.ident, f.name, f.town, "", f.size, f.lat, f.lon, ...f.keys] as Parameters<typeof indexOf>[0][number]),
  Object.fromEntries(search.fields.flatMap((f) => (f.closed ? [[f.ident, f.closed]] : []))),
);

describe("the phone's own airport search", () => {
  test.each(search.cases)("answers $query as the engine's airport_search does", (c) => {
    const rows = searchIndex(INDEX, c.query, "limit" in c ? c.limit : 8, "near" in c ? c.near : []);
    expect(rows.map((r) => r.ident)).toEqual(c.picks);
    expect(rows.filter((r) => "whole" in r).map((r) => r.ident)).toEqual(c.whole);
  });

  test("names each row as the planner's search does", () => {
    // `whole`: an open field's ident typed whole, which a navaid of the
    // same ident is put after when the planner's waypoints come in.
    const c81 = indexOf([["C81", "Campbell Airport", "Grayslake", "IL", 2, 42.32, -88.07, "KC81"]]);
    expect(searchIndex(c81, "C81")[0]).toEqual({
      whole: true,
      ident: "C81",
      name: "Campbell Airport",
      municipality: "Grayslake",
      region: "US-IL",
      kind: "airport",
      closed: null,
      use: null,
    });
  });
});

describe("the search, letter by letter", () => {
  test("answers a letter added from the last answer's matches, as a whole scan would", () => {
    const rows = Array.from(
      { length: 40 },
      (_, i) => [`K${String(i).padStart(3, "0")}`, `Field ${i}`, "Town", "WI", i % 4] as [string, string, string, string, number],
    );
    const index = indexOf(rows);
    const fresh = indexOf(rows);
    searchIndex(index, "K");
    searchIndex(index, "K0");
    expect(searchIndex(index, "K01").map((r) => r.ident)).toEqual(searchIndex(fresh, "K01").map((r) => r.ident));
    // Taken back, every row is read again.
    expect(searchIndex(index, "K").map((r) => r.ident)).toEqual(searchIndex(indexOf(rows), "K").map((r) => r.ident));
  });
});

describe("a field NASR lists as closed (decision 0043)", () => {
  // The planner's index sends each closed field's label beside the rows
  // (wingtip.airports.search_index's `closed`, the engine's field_status).
  const index = indexOf(
    [
      ["9II2", "Campbell Nelund Field", "Grayslake", "IL", 2, 42.3, -88.06],
      ["C81", "Campbell Airport", "Grayslake", "IL", 2, 42.32, -88.07, "KC81"],
    ],
    { "9II2": "Closed indefinitely" },
  );

  test("is found by its ident, labelled", () => {
    expect(searchIndex(index, "9II2")).toEqual([
      {
        ident: "9II2",
        name: "Campbell Nelund Field",
        municipality: "Grayslake",
        region: "US-IL",
        kind: "airport",
        closed: "Closed indefinitely",
        use: null,
      },
    ]);
  });

  test("is told closed by any of its idents, an open field and an unknown one not", () => {
    expect(closedOf(index, "9ii2")).toBe("Closed indefinitely");
    expect(closedOf(index, "KC81")).toBeNull();
    expect(closedOf(index, "ZZZZ")).toBeNull();
  });
});

describe("placeOf", () => {
  test("places an airport by any of its idents, a present position by itself, and nothing else", () => {
    const index = indexOf([
      ["KDLH", "Duluth International", "Duluth", "MN", 1, 46.8421, -92.1936, "DLH"],
      ["C81", "Campbell", "Grayslake", "IL", 3, 42.3246, -88.0741],
    ]);
    expect(placeOf(index, "dlh")).toEqual({ lat: 46.8421, lon: -92.1936 });
    expect(placeOf(index, "C81")).toEqual({ lat: 42.3246, lon: -88.0741 });
    expect(placeOf(index, "@42.3,-88.1")).toEqual({ lat: 42.3, lon: -88.1 });
    expect(placeOf(index, "VPBNG")).toBeNull();
  });
});

describe("who may use a field", () => {
  // The planner's index sends each private, military or joint-use field's
  // use beside the rows (wingtip.airports.search_index's `use`).
  const index = indexOf(
    [
      ["IL11", "Donald Alfred Gade", "Antioch", "IL", 2, 42.4, -88.1],
      ["KMXF", "Maxwell AFB", "Montgomery", "AL", 1, 32.38, -86.36],
      ["C81", "Campbell Airport", "Grayslake", "IL", 2, 42.32, -88.07, "KC81"],
    ],
    {},
    { IL11: "private", KMXF: "military" },
  );

  test("is said on its search row, and nothing for a public field", () => {
    expect(searchIndex(index, "IL11")[0]!.use).toBe("private");
    expect(searchIndex(index, "maxwell")[0]!.use).toBe("military");
    expect(searchIndex(index, "C81")[0]!.use).toBeNull();
  });
});
