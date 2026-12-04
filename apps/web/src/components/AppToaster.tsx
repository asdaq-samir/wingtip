import type { CSSProperties } from "react";
import { useNavEdge } from "../hooks/use-nav-edge";
import { Toaster } from "./ui/toast";

/**
 * The app's one Toaster -- PageStatus's progress line (across every page
 * that has one) renders through it via toast.add/close, rather
 * than each page mounting its own floating status element. Base UI's Toast
 * in the first load, mounted before the pages (main.tsx), so its managers
 * have a Provider listening before any page asks for a toast (lib/toast).
 *
 * On the edge away from the header (useNavEdge): bottom-centre under a
 * header at the top, and top-centre over one at the bottom. From the top
 * it comes in as an iOS banner does, over the map and clear of a sheet
 * from the bottom; on a phone, across the map's buttons from either edge,
 * the location arrow under it still taking a tap (a toast takes none,
 * index.css).
 *
 * Only news that goes by itself -- progress, "Charts Saved Offline" -- so
 * no close button, as iOS's banners have none: what went wrong is said
 * where it belongs (lib/problems), not in a toast. Apple Maps' banner, at
 * the owner's ask (the toast rewrite, 2026-10-27): a frosted capsule with
 * a tick in the tint, two seconds of it, the words a short title.
 */
export default function AppToaster() {
  const edge = useNavEdge();
  return (
    <Toaster
      position={edge === "bottom" ? "top" : "bottom"}
      style={
        {
          // From md up the panel stands at the left the screen's whole
          // height, so the toast comes up from the foot in the map's room
          // beside it, centred between the panel's edge and the map's
          // buttons at the right, a rem of air from each: centred on the
          // window it lay over the panel's foot (problems.spec, the
          // nightly run of 2026-11-20). The buttons' glass card is their
          // margin, a 44-point button and the glass's 4 either side
          // (MapControls' group); 4.25rem had left out the glass since it
          // came in, the toast 8 nearer it than the panel.
          "--toast-left": edge === "top" ? "calc(max(1rem, env(safe-area-inset-left)) + var(--panel-room) + 1rem)" : "0px",
          "--toast-right":
            edge === "top" ? "calc(max(0.5rem, env(safe-area-inset-right)) + var(--size-map-button) + 0.5rem + 1rem)" : "0px",
          "--width": edge === "top" ? "min(34rem, calc(100vw - var(--toast-left) - var(--toast-right)))" : "min(34rem, calc(100vw - 2rem))",
          // Under the notch or the Dynamic Island, or over the home
          // indicator, where there is one.
          "--offset-top": "max(0.5rem, env(safe-area-inset-top))",
          "--offset-bottom": "max(1rem, env(safe-area-inset-bottom))",
        } as CSSProperties
      }
      // A toast still on screen was printing over the briefing's table;
      // the paper is the briefing alone.
      // The panel's width beside the map, as MapPanel sizes it.
      className="[--panel-room:var(--size-panel)] print:hidden lg:[--panel-room:var(--size-panel-wide)]"
    />
  );
}
