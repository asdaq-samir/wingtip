import { Button } from "react-aria-components";
import { GripVertical } from "lucide-react";
import { pointName } from "../../lib/identSchema";
import type { RouteGridProps } from "./RouteGridList";
import { routeGridList } from "./routeListChunk";

export type { RouteGridProps, RouteItem } from "./RouteGridList";

// The list with its drag and drop (RouteGridList: React Aria's GridList,
// useDragAndDrop and the selection and drop code under them) on a chunk of
// its own, kept off the page's first load, and drawn once, as it comes:
// never plain rows first and the GridList after. That swap mounted every
// row twice, and a press, a focus or a menu begun on the first rows was
// lost in it (the iOS audit's departure picker; stops-reorder,
// route-fields and procedures-route on CI), whatever guards were put
// round it. React Aria asks the drag hooks to be there from a list's
// first render or not at all, so the list cannot draw first and take
// them later. Drawn by a store update once its module is in (lazyModule),
// never by suspending: a Suspense boundary's retry waits on React's
// lowest lane, which never expires, and behind a dry run's update every
// frame SheetDialog's body stayed unseen for 18 s. Its module and its
// ask ahead are routeListChunk's.
const list = routeGridList;
/** The list's module once it is in, else null (and asked for); a hook by
 *  name, as SheetDialog's, so the compiler keeps it one. */
const useList = () => list.use();

/** FPL's route list (RouteGridList, where its reading is): React Aria's
 *  GridList, drawn once its chunk is in, a moment after the route's panel;
 *  nothing until then. */
export function RouteGrid(props: RouteGridProps) {
  const List = useList()?.default;
  return List ? <List {...props} /> : null;
}

/** A typed point's drag button, React Aria's: Enter for the keyboard's and
 *  VoiceOver's drag, out of sight (its row is what a finger drags). */
export function PointGrip({ ident }: { ident: string }) {
  return (
    <Button
      slot="drag"
      aria-label={`Move ${pointName(ident)}`}
      data-testid="route-grip"
      data-ident={ident}
      // Its drag the row's, not the stock sheet's.
      data-base-ui-swipe-ignore=""
      // Out of sight, the keyboard's and VoiceOver's drag button alone (React
      // Aria asks one of every row): its three lines gave way to the
      // line's chevron (the owner, 2026-11-19: "replace three lines with the
      // arrow for expanding list"); a finger or a mouse drags the row itself,
      // and the point's menu has Move Up and Move Down. Shown with its
      // grip while the keyboard has it, so a Tab never lands out of sight
      // (WCAG 2.4.7).
      className="sr-only data-focus-visible:not-sr-only data-focus-visible:grid data-focus-visible:size-11 data-focus-visible:shrink-0 data-focus-visible:place-items-center data-focus-visible:rounded-lg data-focus-visible:ring-2 data-focus-visible:ring-ring data-focus-visible:outline-none"
    >
      <GripVertical className="size-4 text-muted-foreground" aria-hidden="true" />
    </Button>
  );
}
