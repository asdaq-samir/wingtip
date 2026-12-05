import type { Map as GlMap, PaddingOptions } from "maplibre-gl";
import { FIT_MARGIN } from "../clear";
import { useOwnShip } from "../position/ownShip";
import { useTracking } from "../position/tracking";

/*
 * The map's moves, MapLibre's own (the owner, 2026-12-03: stock camera
 * behaviour over the home-made glue, which raced under a busy CPU). Each
 * mover calls MapLibre once -- easeTo, flyTo, fitBounds -- and a newer
 * move stops an older one, as MapLibre's own moves do. Two rules are kept:
 * the pilot's hand ends a follow (a drag, as Apple Maps' tracking ends),
 * and a pick or a fit lands before a follow's next step or the sheet's
 * room moves the map (`landing`), so a GPS fix does not stop the move to
 * a place half way.
 */

export type Pad = Required<PaddingOptions>;
/** A point as MapLibre takes one: longitude, latitude. */
export type Point = [number, number];
export type Bounds = [Point, Point];

/** A pick's or a fit's move, ms: near enough at once that the map answers
 *  the tap, long enough to see where it went. */
export const CAMERA_MS = 400;

/** Whether the pilot has moved the map by hand (a drag, a pinch, a turn:
 *  a move with MapLibre's `originalEvent`) since they last picked
 *  something: the map is then theirs, and what the app fetched later (a
 *  list's points, a replay) does not move it (the owner, 2026-11-11: "I
 *  like the stock behavior"). */
let movedByHand = false;
export const pilotMoved = () => movedByHand;
/** Something picked: the map is the app's to bring to it again. */
export function picked() {
  movedByHand = false;
}

/** The maps a pick or a fit is moving now, till MapLibre's moveend. */
const landing = new WeakSet<GlMap>();
export const isLanding = (map: GlMap) => landing.has(map);
const land = (map: GlMap) => {
  // A move of no time is over by now, its moveend fired.
  if (map.isMoving()) landing.add(map);
};

/** The pilot's own moves of `map` heard: made with the map (GlMapShell). */
export function watchCamera(map: GlMap) {
  map.on("movestart", (e: { originalEvent?: unknown }) => {
    if (e.originalEvent) movedByHand = true;
  });
  // A drag ends every follow; a pinch keeps own ship in the middle, as
  // Apple Maps' tracking does.
  map.on("dragstart", (e: { originalEvent?: unknown }) => {
    if (e.originalEvent) endFollows();
  });
  map.on("moveend", () => landing.delete(map));
}

type Follow = "own-ship" | "track";

/** Every follow but `keeps` turned off: the pilot's switches, which the
 *  location arrow and an airplane's card turn on again. */
export function endFollows(keeps?: Follow) {
  const ship = useOwnShip.getState();
  if (keeps !== "own-ship" && ship.enabled && ship.follow) ship.setFollow(false);
  if (keeps !== "track" && useTracking.getState().follow) useTracking.setState({ follow: false });
}

/** The map's padding now, as MapLibre keeps it. */
export function padOf(map: GlMap): Pad {
  const { top = 0, bottom = 0, left = 0, right = 0 } = map.getPadding();
  return { top, bottom, left, right };
}

/** Whether `at` is in the room `pad` leaves, clear of the map's buttons. */
function inRoom(map: GlMap, at: Point, pad: Pad = padOf(map)): boolean {
  const p = map.project(at);
  const { clientWidth: w, clientHeight: h } = map.getContainer();
  const m = FIT_MARGIN;
  return p.x >= pad.left + m.left && p.x <= w - pad.right - m.right && p.y >= pad.top + m.top && p.y <= h - pad.bottom - m.bottom;
}

export interface PickOptions {
  /** In MapLibre's levels; the zoom now when left out. */
  zoom?: number;
  /** The room to bring it into, set with the move; the map's own when left out. */
  pad?: Pad;
  duration?: number;
  easing?: (t: number) => number;
  /** Moved only if out of the room: a mark tapped is in sight already unless a card hides it. */
  onlyIfHidden?: boolean;
  /** The follow this pick starts (the location arrow, an airplane tracked); every other ends. */
  keeps?: Follow;
}

/** `at` brought to the middle of the room: one easeTo, or a flyTo for a
 *  point off the screen. False where nothing moved. */
export function pick(map: GlMap, at: Point, o: PickOptions = {}): boolean {
  endFollows(o.keeps);
  if (o.onlyIfHidden && inRoom(map, at, o.pad)) return false;
  picked();
  const options = {
    center: at,
    zoom: o.zoom ?? map.getZoom(),
    duration: o.duration ?? CAMERA_MS,
    ...(o.pad ? { padding: o.pad } : {}),
    ...(o.easing ? { easing: o.easing } : {}),
  };
  const p = map.project(at);
  const { clientWidth: w, clientHeight: h } = map.getContainer();
  // A gentler arc than MapLibre's default (1.42): less of the zoom out and back in (FL-18).
  if (p.x >= 0 && p.y >= 0 && p.x <= w && p.y <= h) map.easeTo(options);
  else map.flyTo({ ...options, curve: 1 });
  land(map);
  return true;
}

/** `bounds` fitted clear of `margin` over the room `pad` (the map's own
 *  when left out), at the bearing the pilot turned the map to. A single
 *  point is brought into sight only if it is out of the room (FL-20). */
export function fit(map: GlMap, bounds: Bounds, o: { margin?: Pad; maxZoom?: number; duration?: number; pad?: Pad } = {}) {
  const [[west, south], [east, north]] = bounds;
  if (west === east && south === north) {
    pick(map, [west, south], { onlyIfHidden: true, pad: o.pad, duration: o.duration });
    return;
  }
  picked();
  endFollows();
  if (o.pad) map.setPadding(o.pad);
  map.fitBounds(bounds, {
    padding: o.margin ?? FIT_MARGIN,
    duration: o.duration ?? CAMERA_MS,
    bearing: map.getBearing(),
    ...(o.maxZoom !== undefined ? { maxZoom: o.maxZoom } : {}),
  });
  land(map);
}

/** North up again (the compass): the bearing alone in 3D, the bearing and
 *  any tilt on the flat chart. It ends no follow. */
export function northUp(map: GlMap) {
  if (map.getTerrain()) map.resetNorth();
  else map.resetNorthPitch();
  land(map);
}

/**
 * The sheet's room taken (map/useMapRoom): eased on `ease`, MapLibre
 * keeping the centre in the middle of the room left; or with none, the padding set with the centre moved to what is in
 * the middle of the new room already, so nothing a pilot sees moves (the
 * owner's iPhone, 2026-11-12: "Why are all the cards jumping like this?").
 */
export function room(map: GlMap, pad: Pad, ease: { duration: number; easing: (t: number) => number } | null) {
  if (ease) {
    // Essential: under Reduce Motion the sheet still slides (.sheet-slide), the room with it.
    map.easeTo({ padding: pad, ...ease, essential: true }, ROOM);
    return;
  }
  const { clientWidth: w, clientHeight: h } = map.getContainer();
  const middle = map.unproject([pad.left + (w - pad.left - pad.right) / 2, pad.top + (h - pad.top - pad.bottom) / 2]);
  map.jumpTo({ center: middle, padding: pad }, ROOM);
}

/** On the events of a move that only took the sheet's room (`room`), for
 *  what follows the pilot's view and not the sheet's height (lib/map/
 *  mapCentre). */
export const ROOM = { room: true } as const;
export const byRoom = (event: object) => "room" in event && event.room === true;

/** When each map's follow last stepped, and the point it went with. */
const steps = new WeakMap<GlMap, { t: number; at: Point }>();

const linear = (t: number) => t;

/**
 * A follow's next point (own ship, the dry run, an airplane tracked, a
 * replay): one linear easeTo lasting till the next point is due, so each
 * continues the last at one pace (FL-13); none while a pick or a fit
 * lands. `keep: "place"` moves the map by the point's own move, leaving
 * it where it is on the screen (an airplane tapped is in sight already);
 * `edge` puts it in the middle at once only once it is within that share
 * of the screen's edge (a replay); `jumpUnderPx` jumps a step shorter than
 * that, one redraw for a fix (own ship's real GPS: the owner's Q1,
 * 2026-11-21, battery for nothing at 60 frames a second).
 */
export function follow(map: GlMap, at: Point, o: { keep?: "middle" | "place"; edge?: number; jumpUnderPx?: number } = {}) {
  const now = performance.now();
  const last = steps.get(map);
  steps.set(map, { t: now, at });
  if (landing.has(map)) return;
  const { clientWidth: w, clientHeight: h } = map.getContainer();
  const there = map.project(at);
  if (o.edge !== undefined) {
    const e = o.edge;
    if (there.x < w * e || there.x > w * (1 - e) || there.y < h * e || there.y > h * (1 - e)) map.jumpTo({ center: at });
    return;
  }
  const centre = map.getCenter().toArray() as Point;
  const to: Point = o.keep === "place" ? (last ? [centre[0] + at[0] - last.at[0], centre[1] + at[1] - last.at[1]] : centre) : at;
  const a = map.project(centre),
    b = map.project(to);
  const step = Math.hypot(a.x - b.x, a.y - b.y);
  // Under a pixel: a point kept in place keeps its last to add to the next step.
  if (step < 1) return void (o.keep === "place" && last && steps.set(map, { t: now, at: last.at }));
  if (step < (o.jumpUnderPx ?? 0)) return void map.jumpTo({ center: to });
  // The time since the last point, so each ease lands as the next comes; a stream begun again starts on a quarter second.
  // Not essential: under Reduce Motion MapLibre makes it a jump, one draw a fix (Apple's HIG; the owner, 2026-12-03).
  const since = last && now - last.t < 3000 ? now - last.t : 250;
  map.easeTo({ center: to, duration: Math.min(1500, Math.max(100, since)), easing: linear });
}
