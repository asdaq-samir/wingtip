import { useCallback, useEffect, type RefObject } from "react";
import { useMapInsets, type MapInsets } from "../../lib/mapChrome";

const samePad = (a: MapInsets, b: MapInsets) => a.top === b.top && a.bottom === b.bottom && a.left === b.left && a.right === b.right;

/**
 * Each change of the panel's room (the insets' store) once there is a map,
 * told to `move` with the room the map was last given (`givenRef`: set where
 * the map is made or taken up, and here), in the store's own call, not a
 * render and an effect later; `insetsRef` kept to the room now, map or no
 * map, for the map's load to take.
 *
 * Measured from what the map has, not from the room last told: a room told
 * in the commit the map comes in (its load sets the state; the panel's
 * insets are told in that commit's layout effects, before its passive ones
 * subscribe this follow with the map) went to the follow before it, which
 * had no map, and the map kept the room it loaded with. A desktop's side
 * panel put away as the map loaded left it padded for the whole panel,
 * own ship at the window's foot (route-fit.spec:45 on CI, 2026-12-03).
 */
export function useRoomFollow<M>(
  map: M | null,
  insetsRef: RefObject<MapInsets>,
  givenRef: RefObject<MapInsets | null>,
  move: (map: M, was: MapInsets, to: MapInsets) => void,
) {
  const follow = useCallback(
    (to: MapInsets) => {
      insetsRef.current = to;
      const was = givenRef.current;
      if (!map || !was) return;
      givenRef.current = to;
      if (!samePad(was, to)) move(map, was, to);
    },
    [map, insetsRef, givenRef, move],
  );
  useEffect(() => {
    follow(useMapInsets.getState());
    return useMapInsets.subscribe(follow);
  }, [follow]);
}
