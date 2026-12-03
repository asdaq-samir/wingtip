import { useEffect, useMemo, useState } from "react";
import { loadDeclination, type Declination } from "../../../magnetic";
import { PINCHED_LEVELS, RulerDrawing } from "../../ruler/RulerDrawing";
import { placed } from "../../ruler/rulerPlaced";
import { useCruiseTas } from "../../useCruiseTas";
import { HOLD_MS, heldStill } from "../../ruler/ruler";
import { useGlMap } from "../glLayer";
import { useGeo } from "../../../geo";

type XY = { x: number; y: number };

/** A turn of the map past this while two fingers are held, in degrees, is
 *  a twist, not a ruler held still. */
const TWISTED_DEG = 1;
/** A frame this late after the one the hold asked for is a busy page's,
 *  in ms: three at 60 frames a second. */
const BUSY_MS = 50;
/** The most busy frames the ruler waits through before it comes anyway,
 *  so a page that is slow all the time still has one. */
const BUSY_FRAMES = 3;
type Ends = readonly [XY, XY];
type Hold = { ids: [number, number]; from: XY[]; zoom: number; bearing: number; timer: number; due: number; waits: number };

/**
 * Two fingers held still on the chart measure it, as ForeFlight's ruler
 * (MapRuler) -- the WebGL map's: held for HOLD_MS without the map zooming
 * or turning, the pinch handed over to the ruler, which follows the fingers until
 * they lift, its distance, course and time en route along it. Its
 * figures are the engine's (lib/geo): none until its .wasm is there,
 * while the chart under it draws at once (MapPage).
 */
export function RulerGl() {
  const { map } = useGlMap();
  const [ends, setEnds] = useState<{ first: Ends; now: Ends } | null>(null);
  const [declination, setDeclination] = useState<Declination | null>(null);
  const tasKt = useCruiseTas();
  useEffect(() => {
    const el = map.getContainer();
    let hold: Hold | null = null;
    let held: XY[] = [];
    let ruling: { ids: [number, number]; at: XY[]; box: DOMRect; pitch: boolean } | null = null;
    const pointOf = (t: Touch, box?: DOMRect): XY => ({ x: t.clientX - (box?.left ?? 0), y: t.clientY - (box?.top ?? 0) });
    const find = (list: TouchList, id: number) => Array.from(list).find((t) => t.identifier === id);
    const cancelHold = () => {
      if (hold) window.clearTimeout(hold.timer);
      hold = null;
    };
    // Of the hold it was asked for: a frame asked by a hold since let go
    // is not the next hold's.
    const begin = (asked: Hold) => (frame: number) => {
      if (!hold || hold !== asked) return;
      // A finger's moves sent while the page was busy can still be on their
      // way at the first frame after it: the first frame after half a
      // second with none ran before a pinch's first move, sent 90 ms after
      // the fingers came down and heard 590 ms after, and the ruler came up
      // under the pinch (gestures.spec:163, an iPhone on main's run
      // 47046279861). A frame that comes late is a busy page's, so the
      // ruler waits for one on time, or BUSY_FRAMES of them, by which the
      // moves are heard and a move has cancelled the hold.
      if (frame - hold.due > BUSY_MS && hold.waits < BUSY_FRAMES) {
        hold.due = frame;
        hold.waits += 1;
        requestAnimationFrame(begin(asked));
        return;
      }
      // A difference of zooms: the same in MapLibre's levels as in the app's.
      if (Math.abs(map.getZoom() - hold.zoom) > PINCHED_LEVELS) return cancelHold();
      // Two fingers twisted turn the map (makeMap): a turn, not a ruler.
      if (Math.abs(map.getBearing() - hold.bearing) > TWISTED_DEG) return cancelHold();
      const { ids } = hold;
      hold = null;
      const box = el.getBoundingClientRect();
      const from = held.map((p) => ({ x: p.x - box.left, y: p.y - box.top }));
      // Two fingers moved together tilt the map in 3D (TerrainGl): held
      // still under the ruler as the pinch and the pan are, and given back
      // only where they were on.
      ruling = { ids, at: from, box, pitch: map.touchPitch.isEnabled() };
      map.touchZoomRotate.disable();
      map.touchPitch.disable();
      map.dragPan.disable();
      const first = [from[0]!, from[1]!] as const;
      setEnds({ first, now: first });
    };
    const end = () => {
      if (!ruling) return;
      // enable() keeps the rotation as it was, on (makeMap): turning it off
      // here once left 3D unable to twist.
      map.touchZoomRotate.enable();
      if (ruling.pitch) map.touchPitch.enable();
      map.dragPan.enable();
      ruling = null;
      setEnds(null);
    };
    const start = (e: TouchEvent) => {
      if (ruling) return;
      cancelHold();
      if (e.touches.length !== 2) return;
      loadDeclination().then(
        (at) => setDeclination(() => at),
        () => {},
      );
      const [a, b] = [e.touches[0]!, e.touches[1]!];
      const asked: Hold = {
        ids: [a.identifier, b.identifier],
        from: [pointOf(a), pointOf(b)],
        zoom: map.getZoom(),
        bearing: map.getBearing(),
        due: performance.now() + HOLD_MS,
        waits: 0,
        // Begun at the frame after the hold, not at the timer: a finger's
        // moves are handed to the page once a frame, so on a busy page the
        // timer ran before a pinch's first move was heard, and the ruler
        // came up under a pinch (ruler.spec:82 on a phone's CPU). By that
        // frame a move has cancelled the hold.
        timer: window.setTimeout(() => requestAnimationFrame(begin(asked)), HOLD_MS),
      };
      hold = asked;
      held = asked.from;
    };
    const move = (e: TouchEvent) => {
      if (hold) {
        const now = hold.ids.map((id) => find(e.touches, id));
        if (now.some((t) => !t)) return cancelHold();
        held = now.map((t) => pointOf(t!));
        if (!heldStill(hold.from, held) || Math.abs(map.getZoom() - hold.zoom) > PINCHED_LEVELS) cancelHold();
        return;
      }
      if (!ruling) return;
      const r = ruling;
      const at = r.ids.map((id, i) => {
        const t = find(e.touches, id);
        return t ? pointOf(t, r.box) : r.at[i]!;
      });
      r.at = at;
      setEnds((was) => was && { first: was.first, now: [at[0]!, at[1]!] });
    };
    const lift = (e: TouchEvent) => {
      if (hold && e.touches.length < 2) cancelHold();
      if (ruling && e.touches.length === 0) end();
    };
    const options = { capture: true, passive: true } as const;
    el.addEventListener("touchstart", start, options);
    el.addEventListener("touchmove", move, options);
    el.addEventListener("touchend", lift, options);
    el.addEventListener("touchcancel", lift, options);
    return () => {
      el.removeEventListener("touchstart", start, options);
      el.removeEventListener("touchmove", move, options);
      el.removeEventListener("touchend", lift, options);
      el.removeEventListener("touchcancel", lift, options);
      cancelHold();
      end();
    };
  }, [map]);
  const toLatLon = useMemo(
    () => (p: XY) => {
      const ll = map.unproject([p.x, p.y]);
      return { lat: ll.lat, lon: ll.lng };
    },
    [map],
  );
  const geo = useGeo();
  const drawn = useMemo(
    () => (geo && ends ? placed(geo, toLatLon, ends.now, declination, tasKt) : null),
    [geo, ends, toLatLon, declination, tasKt],
  );
  const first = ends?.first;
  const spoken = useMemo(
    () => (geo && first ? placed(geo, toLatLon, first, declination, tasKt).words.spoken : ""),
    [geo, first, toLatLon, declination, tasKt],
  );
  return <RulerDrawing drawn={drawn} spoken={spoken} />;
}
