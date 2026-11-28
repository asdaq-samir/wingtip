import type { Geo } from "../../lib/geo";

/** How far from where it starts a way flown must reach, nm, for its sketch
 *  to be drawn with neither end known: the planner's shortest flight, two
 *  minutes (wingtip.traffic LEG_MIN_S), at an airliner's 600 kt is 20 nm,
 *  so a few minutes caught out of the receivers' reach stays under it -- a
 *  bare line on white that says less than the map (the owner, 2026-11-26;
 *  N237AK's four minutes at FL373, 2026-11-28). */
const SKETCH_SPAN_NM = 20;

/** Whether "Where it has flown" is worth its slide: two reports at the
 *  least, and an end known (a field it left or is bound for), or a way
 *  that reaches SKETCH_SPAN_NM from where it starts. */
export function sketchSays(
  geo: Pick<Geo, "fromTo"> | null,
  trail: readonly { lat: number; lon: number }[],
  from: unknown,
  to: unknown,
): boolean {
  if (trail.length < 2) return false;
  if (from || to) return true;
  return !!geo && geo.fromTo(trail[0]!, trail).distanceNm.some((nm) => nm >= SKETCH_SPAN_NM);
}
