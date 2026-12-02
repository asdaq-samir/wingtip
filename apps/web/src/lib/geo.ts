/** Distance, course and the point a course and distance out, along the
 *  geodesic on the WGS-84 ellipsoid (engine/crates/core/src/geo.rs):
 *  the planner (wingtip.geo) and the phones ask the same rules, so a card's
 *  "18 nm NE" is the nav log's figure, worked out in one place (the owner,
 *  2026-11-12: the geo maths moves into the engine).
 *
 *  Those rules are reached only through a `Geo`, which exists once the
 *  engine's .wasm is there: `useGeo()` in a component or hook (null until
 *  then), `geoLoaded` where a promise will do. A part that asks before
 *  then is a type error rather than a throw on the phone: five callers
 *  drew before the engine had loaded and were found only at run time
 *  (e385bb20f, f13ad6cb4). The plain sums below need no engine. */
import { callEngine, engineReady } from "./engine/engine";
import { useEngineReady } from "./engine/useEngineReady";

/** Degrees to radians, and back: each file that turned a bearing or a
 *  latitude into one wrote its own. */
export const rad = (deg: number) => (deg * Math.PI) / 180;
export const deg = (r: number) => (r * 180) / Math.PI;

export type LatLon = { lat: number; lon: number };

/** A direction brought into 0 up to 360, whatever sign or size it came
 *  as: -10 is 350, 370 is 10. Eleven files wrote this sum out. */
export const normalizeDeg = (d: number) => ((d % 360) + 360) % 360;

/** Metres in a nautical mile, the international one (NIST SP 811 B.9). */
export const M_PER_NM = 1852;

/** Metres in a foot, the international foot of the 1959 yard and pound
 *  agreement (exactly 0.3048 m, NIST SP 811 B.9): the one place the web
 *  turns feet to metres, which five files once wrote each. */
export const M_PER_FT = 0.3048;

/** Feet in a nautical mile, worked out from the two exact definitions
 *  above (6,076.115 485...), as the engine's core::units does, not the
 *  rounded 6,076.12. */
export const FT_PER_NM = M_PER_NM / M_PER_FT;

/** Knots in a metre a second: a knot is a nautical mile an hour, so 3,600
 *  seconds over the 1,852 m above (1.943 844 49...), not the rounded
 *  1.943844 the browser's GPS speed was once multiplied by (NIST SP 811
 *  B.9). The phones derive it the same way (Units.swift, Units.kt). */
export const KT_PER_M_S = 3600 / M_PER_NM;

/** Feet in a statute mile, the international mile of the 1959 yard and
 *  pound agreement: 5,280 international feet exactly (NIST SP 811 B.9),
 *  the mile flight visibility and cloud distances are given in. */
export const FT_PER_SM = 5280;

/** Metres in a statute mile, from the two exact definitions above
 *  (1,609.344, NIST SP 811 B.9). */
export const M_PER_SM = FT_PER_SM * M_PER_FT;

/** Statute miles in a nautical mile (1,852 / 1,609.344, about 1.1508),
 *  from the two exact definitions above: the strip's distance in statute
 *  miles at the pilot's tap. */
export const SM_PER_NM = M_PER_NM / M_PER_SM;

/** Pounds in a short ton, the US ton: 2,000 lb exactly (NIST SP 811 B.9),
 *  an airliner's weight written short ("250 tons"). */
export const LB_PER_SHORT_TON = 2000;

/** Nautical miles in a degree of latitude, as the nautical mile was first
 *  defined (a minute of arc, 60 to the degree; today's 1,852 m is within
 *  a percent of it everywhere): the scale of the flat sums below. */
export const NM_PER_DEG = 60;

/** Kilometres, and metres, in a degree of the WGS-84 equator (6,378,137 m
 *  times pi over 180 is 111,319.5 m), rounded: the metric flat sums' scale.
 *  A degree of latitude is 110.6 to 111.7 km (the meridian's), near enough
 *  for a label's spacing or a camera's few hundred metres. */
export const KM_PER_DEG = 111.32;
export const M_PER_DEG = KM_PER_DEG * 1000;

/** How much a degree of longitude shrinks at a latitude against one of
 *  latitude: the parallel's cosine, on a sphere. */
export const lonScale = (latDeg: number) => Math.cos(rad(latDeg));

/** A longitude written within 180° of `reference` (179 near -179 is -181),
 *  as the engine's geo::lon_near: so a line or a box between two points
 *  across the antimeridian is the short way round, as the geodesic is. */
export const lonNear = (lon: number, reference: number) => reference + ((((lon - reference + 180) % 360) + 360) % 360) - 180;

/** A line of [lat, lon] points with each longitude within 180° of the one
 *  before (lonNear): MapLibre draws a longitude past 180 on the world's
 *  next copy, so a course across the antimeridian (Adak to Shemya) is
 *  drawn the short way, not as one segment the long way round the map, and
 *  its box (lonBounds) is the leg's, not the world's. */
export function unwrapLine(line: readonly (readonly [number, number])[]): [number, number][] {
  const out: [number, number][] = [];
  for (const [lat, lon] of line) out.push([lat, out.length ? lonNear(lon, out[out.length - 1]![1]) : lon]);
  return out;
}

/** The west and east longitudes of points taken in order (unwrapLine), so
 *  the box round a route across the antimeridian spans the route alone;
 *  east may be past 180, as MapLibre's own bounds are. */
export function lonBounds(lons: readonly number[]): [number, number] {
  const line = unwrapLine(lons.map((lon) => [0, lon] as const)).map(([, lon]) => lon);
  return [Math.min(...line), Math.max(...line)];
}

/**
 * The flat sums: a small patch of the earth taken as a plane, the
 * longitude shrunk by `atLat`'s cosine (lonScale). For an order -- which
 * field is nearest, which point of a line a target's -- a sampling step,
 * a label's spacing or a camera's offset, never a figure a pilot reads:
 * a distance or a course shown is the engine's geodesic (Geo, below).
 * Each was once written out by hand in its own file.
 */
/** Squared flat degrees between two points `dLat` and `dLon` apart: an
 *  order alone, with no square root to take. */
export const flatDeg2 = (dLat: number, dLon: number, atLat: number) => dLat ** 2 + (dLon * lonScale(atLat)) ** 2;
/** Flat degrees between two points `dLat` and `dLon` apart. */
export const flatDeg = (dLat: number, dLon: number, atLat: number) => Math.hypot(dLat, dLon * lonScale(atLat));
/** Flat nautical miles between two points `dLat` and `dLon` apart. */
export const flatNm = (dLat: number, dLon: number, atLat: number) => flatDeg(dLat, dLon, atLat) * NM_PER_DEG;
/** The direction of a flat offset `north` and `east` (any one unit), true
 *  degrees 0 to 360. */
export const flatBearingDeg = (north: number, east: number) => normalizeDeg(deg(Math.atan2(east, north)));

const ends = (a: LatLon, b: LatLon) => ({ lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon });

function distanceNm(a: LatLon, b: LatLon): number {
  return callEngine("distance_nm", ends(a, b));
}

/** Each leg's length, nm, between successive `points`, asked of the
 *  engine at once (`great_circles`): a flown trail is thousands of fixes. */
function legsNm(points: LatLon[]): number[] {
  const from = points.slice(0, -1),
    to = points.slice(1);
  return callEngine("great_circles", {
    lat1: from.map((p) => p.lat),
    lon1: from.map((p) => p.lon),
    lat2: to.map((p) => p.lat),
    lon2: to.map((p) => p.lon),
  }).distance_nm;
}

/** Where a stop at `at` goes in a route's stops so it adds the least
 *  distance: between the two of `points` -- the departure, the stops,
 *  the destination -- it bends the route least between. The index into
 *  the stops. */
function bestStopIndex(points: LatLon[], at: LatLon): number {
  const direct = legsNm(points);
  let best = 0,
    bestAdded = Infinity;
  for (let i = 0; i < points.length - 1; i++) {
    const added = distanceNm(points[i]!, at) + distanceNm(at, points[i + 1]!) - direct[i]!;
    if (added < bestAdded) [best, bestAdded] = [i, added];
  }
  return best;
}

/** True bearing from `a` to `b`, 0 to 360; 0 to itself. */
// nosemgrep: aviation-rule-outside-engine -- the sphere's figures where they are the host's own: MapLibre's drawing between frames
function bearingDeg(a: LatLon, b: LatLon): number {
  return callEngine("bearing_deg", ends(a, b));
}

/** Where a great circle from `a` on a true bearing reaches `nm` out. */
function destination(a: LatLon, bearing: number, nm: number): LatLon {
  return callEngine("destination", { points: [{ lat: a.lat, lon: a.lon, bearing_deg: bearing, nm }] })[0]!;
}

/** From `a` to each of `to`, its distance, nm, and true bearing, in one
 *  call to the engine (`great_circles`): a list of fields or an area's
 *  corners measured from the airplane, where a call a field each was two
 *  crossings into the .wasm a field at each draw. */
function fromTo(a: LatLon, to: readonly LatLon[]): { distanceNm: number[]; bearingDeg: number[] } {
  if (!to.length) return { distanceNm: [], bearingDeg: [] };
  const { distance_nm, bearing_deg } = callEngine("great_circles", {
    lat1: to.map(() => a.lat),
    lon1: to.map(() => a.lon),
    lat2: to.map((p) => p.lat),
    lon2: to.map((p) => p.lon),
  });
  return { distanceNm: distance_nm, bearingDeg: bearing_deg };
}

/** Each leg between successive `points`, its length, nm, and its initial
 *  true course, in one call (`great_circles`). */
function legs(points: readonly LatLon[]): { distanceNm: number[]; bearingDeg: number[] } {
  if (points.length < 2) return { distanceNm: [], bearingDeg: [] };
  const from = points.slice(0, -1),
    to = points.slice(1);
  const { distance_nm, bearing_deg } = callEngine("great_circles", {
    lat1: from.map((p) => p.lat),
    lon1: from.map((p) => p.lon),
    lat2: to.map((p) => p.lat),
    lon2: to.map((p) => p.lon),
  });
  return { distanceNm: distance_nm, bearingDeg: bearing_deg };
}

/** `destination` for many at once, in one call: where each great circle
 *  from its point on its true bearing reaches its `nm` out. */
function destinations(points: readonly (LatLon & { bearing: number; nm: number })[]): LatLon[] {
  if (!points.length) return [];
  return callEngine("destination", { points: points.map((p) => ({ lat: p.lat, lon: p.lon, bearing_deg: p.bearing, nm: p.nm })) });
}

/** The geodesic rules, each the engine's. Only a loaded engine hands
 *  one out (useGeo, geoLoaded). The many-at-once forms (fromTo, legs,
 *  destinations) for anything asked over a list: one crossing into the
 *  engine, not one an item. */
export interface Geo {
  distanceNm: typeof distanceNm;
  legsNm: typeof legsNm;
  bestStopIndex: typeof bestStopIndex;
  bearingDeg: typeof bearingDeg;
  destination: typeof destination;
  fromTo: typeof fromTo;
  legs: typeof legs;
  destinations: typeof destinations;
}

const geo: Geo = { distanceNm, legsNm, bestStopIndex, bearingDeg, destination, fromTo, legs, destinations };

/** The geodesic rules once the engine is there, null while its .wasm is
 *  still coming: a part draws without its figure until then and again
 *  with it (useEngineReady). Handled, never asserted away (eslint.config.js
 *  bans `useGeo()!`). */
export function useGeo(): Geo | null {
  return useEngineReady() ? geo : null;
}

/** The geodesic rules, once the engine is loaded: for what runs outside
 *  a render (a store's subscriber, a test). */
export const geoLoaded: Promise<Geo> = engineReady.then(() => geo);
