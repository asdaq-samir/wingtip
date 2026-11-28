import type { LastHeard, PastFlightSummary } from "../../lib/api/types";
import { clockTime, dayMonth, duration, weekdayShort } from "../../lib/format";
import { reportedAltitude, wholeNm } from "../../lib/format/figures";

/** "Sat 11 Oct", this device's day (lib/format's weekday and day). */
export const dayOf = (at: Date) => `${weekdayShort(at)} ${dayMonth(at)}`;

/** A time from the planner, seconds since 1970, as a Date. */
export const when = (s: number) => new Date(s * 1000);

/** "2h 13m", "41m". */
export function lasted(seconds: number): string {
  return duration(seconds / 60);
}

/** "LCI → LWM", "LWM → in the air", "? → LCI": an end with no field
 *  near where it was first or last heard (out of the receivers' reach
 *  there) a question mark, where a dash read as a fault. */
export function legOf(flight: PastFlightSummary): string {
  const to = flight.in_air ? "in the air" : (flight.destination?.ident ?? "?");
  return `${flight.origin?.ident ?? "?"} → ${to}`;
}

/** Arrived, In the air, or Last heard (where it went unheard on its way). */
export const statusOf = (flight: PastFlightSummary) => (flight.in_air ? "In the air" : flight.landed ? "Arrived" : "Last heard");

/** "15:10 today", "09:42 yesterday", "18:05 Sat 11 Oct": when, as
 *  FlightAware's list says it, in this device's 24-hour clock. */
export function whenSaid(at: Date, today: Date = new Date()): string {
  const days = Math.round(
    (new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime() -
      new Date(at.getFullYear(), at.getMonth(), at.getDate()).getTime()) /
      86_400_000,
  );
  const day = days === 0 ? "today" : days === 1 ? "yesterday" : dayOf(at);
  return `${clockTime(at)} ${day}`;
}

/** A field's town as FlightAware writes it under the ident: "Skyhaven,
 *  NH" in the US, the town alone abroad; its name where its town is not
 *  known. */
export function placeOf(field: { city?: string | null; region?: string | null; name?: string | null } | null | undefined): string | null {
  if (!field) return null;
  const state = field.region?.startsWith("US-") ? field.region.slice(3) : null;
  if (field.city) return state ? `${field.city}, ${state}` : field.city;
  return field.name ?? null;
}

/** "16:02" today, "11 Oct" before: when, as short as a chip on the
 *  airplane's sketch has room for. */
export function shortWhen(at: Date, today: Date = new Date()): string {
  const same = at.getFullYear() === today.getFullYear() && at.getMonth() === today.getMonth() && at.getDate() === today.getDate();
  return same ? clockTime(at) : dayMonth(at);
}

/** "Last heard 14:43 today · 37,300 ft · 12 nm from KMKL": where an
 *  airplane was last heard, from a recording with no end known
 *  (wingtip.traffic's heard_only), said in a flight's place -- when, how
 *  high, and where by the field nearest it ("near" within 3 nm, its ident
 *  alone said). N237AK's four minutes at FL373 were a "flight" with a
 *  replay (the owner's iPhone, 2026-11-28). */
export function lastHeardWords(heard: LastHeard, today: Date = new Date()): string {
  const where = heard.near
    ? heard.near.distance_nm < 3
      ? `near ${heard.near.ident}`
      : `${wholeNm(Math.round(heard.near.distance_nm))} from ${heard.near.ident}`
    : null;
  const height = heard.alt_ft == null ? "on the ground" : reportedAltitude(heard.alt_ft);
  return [`Last heard ${whenSaid(when(heard.t), today)}`, height, where].filter(Boolean).join(" · ");
}

/** "Tries again at 14:05", "Tries again at 00:00 Sun 29 Nov": when the
 *  planner asks the OpenSky Network again for the days it held back
 *  (PastFlights' retry_at), this device's clock. */
export function triesAgain(at: number, today: Date = new Date()): string {
  const said = whenSaid(when(at), today);
  return `Tries again at ${said.endsWith(" today") ? said.slice(0, -" today".length) : said}`;
}
