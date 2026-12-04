import type * as maplibregl from "maplibre-gl";
import { useCallback, useEffect, useRef } from "react";
import { roomAsCardOpens, useMapInsets } from "../../lib/mapChrome";
import { useSheetCards, type CardEntry } from "../../lib/sheetCards";
import { endFollows, picked, pick, pilotMoved, type Point } from "../../lib/map/gl/camera";
import { TAP } from "../../lib/map/gl/layers/common";
import { DRAWER_MS } from "../sheet/insets";
import { drawerEasing } from "./drawerEasing";
import { padOf } from "./makeMap";

/** Whether a place is the one a tap was for: drawn within a mark's reach
 *  of the finger (TAP.mark, glLayer's nearestHit), as the map is now. */
export function sameSpot(map: maplibregl.Map, tap: Point, place: Point): boolean {
  const a = map.project(tap),
    b = map.project(place);
  return Math.hypot(a.x - b.x, a.y - b.y) <= TAP.mark;
}

/** How long a tap waits for the card it opens, ms: past it the tap is old
 *  news and a card that opens later moves nothing. */
const TAP_WAITS_MS = 3000;

const opened = (stack: CardEntry[]) => stack.filter((entry) => entry.state === "open").length;

/**
 * A tap on the chart that opens a card, kept in sight as Apple Maps keeps
 * a place it opens: as the card opens (the cards' store), if the card at
 * the size it opens at (roomAsCardOpens) would hide the spot tapped, one
 * easeTo brings it to the middle of the room above the card; otherwise
 * nothing moves. A tap is a pick: every follow ends, so own ship's next
 * fix does not ease the map back (the owner's iPhone, 2026-11-14: "When I
 * tap the EON ... It flickers"). `note` is the map's tap (GlMapShell);
 * `take` hands the tap to the place it opened (an airport's card), seen to
 * once whichever comes first.
 */
export function useTapInSight(map: maplibregl.Map | null) {
  const tapped = useRef<{ at: Point; when: number; seen: boolean } | null>(null);
  const note = useCallback((at: Point) => {
    endFollows();
    picked();
    tapped.current = { at, when: performance.now(), seen: false };
  }, []);
  /** The tap still waiting on its card, marked seen to; null if none. */
  const take = useCallback((): Point | null => {
    const tap = tapped.current;
    if (!tap || tap.seen || performance.now() - tap.when > TAP_WAITS_MS) return null;
    tap.seen = true;
    return tap.at;
  }, []);
  /** The last tap, seen to or not, for a place to know it was tapped. */
  const last = useCallback(() => {
    const tap = tapped.current;
    return tap && performance.now() - tap.when <= TAP_WAITS_MS ? tap.at : null;
  }, []);
  const bring = useCallback(
    (at: Point) => {
      if (!map || pilotMoved()) return;
      pick(map, at, {
        onlyIfHidden: true,
        pad: roomAsCardOpens(padOf(useMapInsets.getState())),
        duration: DRAWER_MS,
        easing: drawerEasing,
      });
    },
    [map],
  );
  // A mark drawn as an element over the chart (a checkpoint's numbered
  // dot), tapped: its own click, which the map's tap does not hear.
  useEffect(() => {
    if (!map) return;
    const box = map.getContainer();
    const click = (event: MouseEvent) => {
      const mark = event.target instanceof Element ? event.target.closest(".maplibregl-marker") : null;
      if (!mark) return;
      const r = mark.getBoundingClientRect(),
        at = box.getBoundingClientRect();
      note(map.unproject([r.left + r.width / 2 - at.left, r.top + r.height / 2 - at.top]).toArray());
    };
    box.addEventListener("click", click, true);
    return () => box.removeEventListener("click", click, true);
  }, [map, note]);
  useEffect(
    () =>
      useSheetCards.subscribe((now, was) => {
        if (opened(now.stack) <= opened(was.stack)) return;
        const at = take();
        if (at) bring(at);
      }),
    [take, bring],
  );
  return { note, take, last, bring };
}
