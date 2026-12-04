import type * as maplibregl from "maplibre-gl";
import { useEffect } from "react";
import { useMapInsets, type MapInsets } from "../../lib/mapChrome";
import { isLanding, padOf as padOfMap, room, type Pad } from "../../lib/map/gl/camera";
import { useOwnShip } from "../../lib/map/position/ownShip";
import { onSheetMoving, sheetMoving } from "../sheet/sheetMotion";
import { padOf } from "./makeMap";
import { DRAWER_MS } from "../sheet/insets";
import { drawerEasing } from "./drawerEasing";

const samePad = (a: Pad, b: Pad) => a.top === b.top && a.bottom === b.bottom && a.left === b.left && a.right === b.right;

/**
 * The map's room, MapLibre's padding, set once the sheet has come to rest
 * at its detent, as Apple Maps' map takes its sheet's: still while a
 * finger drags the sheet or it slides (sheetMotion: Base UI's own
 * data-swiping and the popup's transition), then one easeTo of the
 * padding, MapLibre keeping the centre in the middle of the room left,
 * whether or not the route is in sight (the owner, 2026-10-27), at the
 * pilot's zoom. The chart is kept still instead for a card come or gone,
 * and for a desktop's side panel (as Maps on a Mac leaves its map as the
 * sidebar comes and goes) unless own ship is followed. A pick or a fit landing is let land first, and takes
 * its room with it (lib/map/gl/camera).
 */
export function useMapRoom(map: maplibregl.Map | null, onPhone: boolean) {
  useEffect(() => {
    if (!map) return;
    let was: MapInsets = useMapInsets.getState();
    const take = () => {
      if (sheetMoving()) return;
      const to = useMapInsets.getState();
      const card = !!(to.card || was.card);
      was = to;
      const pad = padOf(to);
      if (samePad(pad, padOfMap(map))) return;
      if (isLanding(map)) return void map.once("moveend", take);
      const ship = useOwnShip.getState();
      const still = card || (!onPhone && !(ship.enabled && ship.follow));
      room(map, pad, still ? null : { duration: DRAWER_MS, easing: drawerEasing });
    };
    take();
    const unInsets = useMapInsets.subscribe(take);
    const unMoving = onSheetMoving(take);
    return () => {
      unInsets();
      unMoving();
      map.off("moveend", take);
    };
  }, [map, onPhone]);
}
