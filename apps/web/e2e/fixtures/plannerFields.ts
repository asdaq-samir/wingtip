import { readFileSync } from "node:fs";
import type { Answer, Planner, Recorded } from "./planner";

/*
 * An airport's card from a recording (e2e/recorded/fields/<ident>.json):
 * what the card asks the planner when it opens, the field, its NOTAMs,
 * its photos and its services, in one file a field, each typed against
 * the planner's document as planner.ts's recordings are. The pictures
 * they name (the aerial, the diagram) are the stack's, as the tiles are.
 * Beside them, the answers a card's page asks next: a search by what was
 * typed, a field's ATIS and RVR, and the stops near a point. How to
 * record one again: docs/CI.md, "Recorded planner answers".
 */

type Card = {
  airport: Recorded<Answer<"/api/airport/{ident}">>;
  notams: Recorded<Answer<"/api/airport/{ident}/notams">>;
  photos: Recorded<Answer<"/api/airport/{ident}/photos">>;
  services: Recorded<Answer<"/api/airport/{ident}/services">>;
};
/** `File` as an airport's card, or a compile error where it no longer is one. */
type Is<File extends Card> = File;
type JsonOf<Module> = Omit<Module, "default">;

/** Each airport's card recorded under e2e/recorded/fields. */
type Cards = {
  "3CK": Is<JsonOf<typeof import("../recorded/fields/3CK.json")>>;
  C81: Is<JsonOf<typeof import("../recorded/fields/C81.json")>>;
  KBUR: Is<JsonOf<typeof import("../recorded/fields/KBUR.json")>>;
  KDLH: Is<JsonOf<typeof import("../recorded/fields/KDLH.json")>>;
  KMSN: Is<JsonOf<typeof import("../recorded/fields/KMSN.json")>>;
  KORD: Is<JsonOf<typeof import("../recorded/fields/KORD.json")>>;
  KOSH: Is<JsonOf<typeof import("../recorded/fields/KOSH.json")>>;
  KRST: Is<JsonOf<typeof import("../recorded/fields/KRST.json")>>;
  KUGN: Is<JsonOf<typeof import("../recorded/fields/KUGN.json")>>;
};

/** The cards of `idents` answered from their recordings, for the asks of
 *  each field by its ident (the planner's own asks for any other field
 *  still go to the stack). */
export async function fields(planner: Planner, ...idents: (keyof Cards)[]) {
  for (const ident of idents) {
    const card: Card = JSON.parse(readFileSync(new URL(`../recorded/fields/${ident}.json`, import.meta.url), "utf8"));
    const of = (tail: string) => (url: URL) => url.pathname === `/api/planner/airport/${ident}${tail}`;
    await planner.answer("/api/airport/{ident}", card.airport, { when: of("") });
    await planner.answer("/api/airport/{ident}/notams", card.notams, { when: of("/notams") });
    await planner.answer("/api/airport/{ident}/photos", card.photos, { when: of("/photos") });
    await planner.answer("/api/airport/{ident}/services", card.services, { when: of("/services") });
  }
}

/** `File` as the answer it records, or a compile error where it no longer is one. */
type Fits<File extends Answer, Answer> = File;
type Search = Recorded<Answer<"/api/airports/search">>;
type Atis = Recorded<Answer<"/api/live/atis">>;
type Rvr = Recorded<Answer<"/api/live/rvr">>;
type Near = Recorded<Answer<"/api/stops/near">>;

/** The other answers recorded beside the cards: a search by what was
 *  typed, a field's ATIS and RVR, and the stops near a point. */
type Others = {
  "search/KUGN.json": Fits<JsonOf<typeof import("../recorded/search/KUGN.json")>, Search>;
  "search/KOSH.json": Fits<JsonOf<typeof import("../recorded/search/KOSH.json")>, Search>;
  "search/KDLH.json": Fits<JsonOf<typeof import("../recorded/search/KDLH.json")>, Search>;
  "search/C81.json": Fits<JsonOf<typeof import("../recorded/search/C81.json")>, Search>;
  "search/duluth.json": Fits<JsonOf<typeof import("../recorded/search/duluth.json")>, Search>;
  "search/near-C81.json": Fits<JsonOf<typeof import("../recorded/search/near-C81.json")>, Search>;
  "live/atis-KDLH.json": Fits<JsonOf<typeof import("../recorded/live/atis-KDLH.json")>, Atis>;
  "live/atis-C81.json": Fits<JsonOf<typeof import("../recorded/live/atis-C81.json")>, Atis>;
  "live/rvr-C81.json": Fits<JsonOf<typeof import("../recorded/live/rvr-C81.json")>, Rvr>;
  "live/rvr-KDLH.json": Fits<JsonOf<typeof import("../recorded/live/rvr-KDLH.json")>, Rvr>;
  "live/rvr-KOSH.json": Fits<JsonOf<typeof import("../recorded/live/rvr-KOSH.json")>, Rvr>;
  "stops-near/44,-88.55.json": Fits<JsonOf<typeof import("../recorded/stops-near/44,-88.55.json")>, Near>;
  "stops-near/42.3,-88.05.json": Fits<JsonOf<typeof import("../recorded/stops-near/42.3,-88.05.json")>, Near>;
};
const other = <Name extends keyof Others>(name: Name): Others[Name] =>
  JSON.parse(readFileSync(new URL(`../recorded/${name}`, import.meta.url), "utf8"));

type Typed = "KUGN" | "KOSH" | "KDLH" | "C81" | "duluth" | "near C81";
/** The search's answers to what was typed, each from its recording; a
 *  search for anything else still goes to the stack. */
export async function searched(planner: Planner, ...typed: Typed[]) {
  for (const q of typed) {
    const name = `search/${q.replace(" ", "-")}.json` as `search/${"KUGN" | "KOSH" | "KDLH" | "C81" | "duluth" | "near-C81"}.json`;
    await planner.answer("/api/airports/search", other(name), { when: (url) => url.searchParams.get("q") === q });
  }
}

/** A field's ATIS and RVR from their recordings. */
export async function live(planner: Planner, ident: "C81" | "KDLH" | "KOSH") {
  const of = (url: URL) => url.searchParams.get("airport") === ident;
  if (ident !== "KOSH") await planner.answer("/api/live/atis", other(`live/atis-${ident}.json`), { when: of });
  await planner.answer("/api/live/rvr", other(`live/rvr-${ident}.json`), { when: of });
}

/** The stops near a point (lat,lon as the page asks it, to 0.05 degrees). */
export function stopsNear(planner: Planner, at: "44,-88.55" | "42.3,-88.05") {
  const [lat, lon] = at.split(",");
  return planner.answer("/api/stops/near", other(`stops-near/${at}.json`), {
    when: (url) => url.searchParams.get("lat") === lat && url.searchParams.get("lon") === lon,
  });
}
