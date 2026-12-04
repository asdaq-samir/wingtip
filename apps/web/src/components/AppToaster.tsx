import { Suspense, useEffect, useState, type CSSProperties } from "react";
import { useNavEdge } from "../hooks/use-nav-edge";
import { fromChunk } from "../lib/fromChunk";
import { useToastsWanted, wantToasts } from "../lib/toast";

// Base UI's Toast on a chunk of its own, with the Toaster round it:
// mounted once a toast is asked for or the page is idle, not in the first
// load (issue #290). Its managers are in the first load (lib/toastManager),
// a toast asked for before it is up held until its Provider listens
// (lib/toast).
const { Part: Toaster } = fromChunk(
  () => import("./ui/toast"),
  (m) => m.Toaster,
);

/** Settles as the browser next says it is online. */
const backOnline = () => new Promise<void>((resolve) => window.addEventListener("online", () => resolve(), { once: true }));

/**
 * Whether the Toaster's chunk is in hand, so it is drawn only then: asked
 * for once toasts are wanted, and again as the connection comes back where
 * it could not be had. Drawn before, lazy() threw a chunk that would not
 * load, and this Toaster stands outside every error boundary, so a page
 * gone offline before it was idle lost the whole app, the open console
 * with it (airplane-mode.spec on CI's runner, validate-wave2 run
 * 44968065738: "Failed to fetch dynamically imported module" and the
 * console's rows detached from the page).
 */
function useToasterLoaded(wanted: boolean): boolean {
  const [loaded, setLoaded] = useState(false);
  useEffect(() => {
    if (!wanted || loaded) return;
    let live = true;
    const ask = (): Promise<void> =>
      import("./ui/toast").then(
        () => {
          if (live) setLoaded(true);
        },
        () => (live ? backOnline().then(ask) : undefined),
      );
    void ask();
    return () => {
      live = false;
    };
  }, [wanted, loaded]);
  return loaded;
}

/**
 * The app's one Toaster -- PageStatus's progress line (across every page
 * that has one) renders through it via toast.add/close, rather
 * than each page mounting its own floating status element.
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
  const wanted = useToastsWanted();
  const loaded = useToasterLoaded(wanted);
  // Fetched once the page is idle, so the first toast does not wait on it.
  useEffect(() => {
    const idle = window.requestIdleCallback ?? ((go: () => void) => window.setTimeout(go, 2000));
    const cancel = window.cancelIdleCallback ?? window.clearTimeout;
    const handle = idle(wantToasts);
    return () => cancel(handle);
  }, []);
  if (!loaded) return null;
  return (
    <Suspense fallback={null}>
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
            "--width":
              edge === "top" ? "min(34rem, calc(100vw - var(--toast-left) - var(--toast-right)))" : "min(34rem, calc(100vw - 2rem))",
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
    </Suspense>
  );
}
