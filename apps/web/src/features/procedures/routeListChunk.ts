import { lazyModule } from "../../lib/lazyModule";

/**
 * FPL's route list (RouteGridList: React Aria's GridList, useDragAndDrop
 * and the selection and drop code under them) on a chunk of its own, kept
 * off the page's first load: drawn by RouteGrid once it is in, and asked
 * for ahead as the page goes idle (usePrefetchWhenIdle), through this one
 * lazyModule, so a route's first render finds it in hand. Asked for only
 * as the first route drew, or by an import of its own that this module
 * never heard of, the box round the list was drawn a frame before its
 * rows, its Add a Stop and the route's line under it jumping 151 px as
 * they came (card-once.spec, a layout shift of 0.028 on Fly Here, run
 * 47277037047; 220 ms between the box and its rows at 1.5x throttle).
 */
export const routeGridList = lazyModule(() => import("./RouteGridList"));

/** The list's chunk asked for ahead (usePrefetchWhenIdle). */
export const loadRouteGrid = () => void routeGridList.load().catch(() => {});
