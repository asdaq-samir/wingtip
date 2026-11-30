import { readFileSync } from "node:fs";
import type { Answer, Planner, Recorded } from "./planner";

/*
 * An airport's card from a recording (e2e/recorded/fields/<ident>.json):
 * what the card asks the planner when it opens, the field, its NOTAMs,
 * its photos and its services, in one file a field, each typed against
 * the planner's document as planner.ts's recordings are. The pictures
 * they name (the aerial, the diagram) are the stack's, as the tiles are.
 * How to record one again: docs/CI.md, "Recorded planner answers".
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
  C81: Is<JsonOf<typeof import("../recorded/fields/C81.json")>>;
  KDLH: Is<JsonOf<typeof import("../recorded/fields/KDLH.json")>>;
  KMSN: Is<JsonOf<typeof import("../recorded/fields/KMSN.json")>>;
  KORD: Is<JsonOf<typeof import("../recorded/fields/KORD.json")>>;
  KOSH: Is<JsonOf<typeof import("../recorded/fields/KOSH.json")>>;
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
