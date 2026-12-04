import { useCallback, useLayoutEffect, useRef, type RefObject } from "react";
import type { PanelTab } from "../plan";

/**
 * The focus kept in the Brief's card when what had it goes with the page
 * the pilot chose: a glance's tile opening its page, a tab as the overview
 * comes back, a link on a page to another. Returns `hold`, called as the
 * page is chosen, before the page goes.
 *
 * The control is never let go with the focus on it: `hold` gives the focus
 * to the card's own popup while the control is still there, and the commit
 * that shows the new page gives it on to the tab up (or the overview's
 * first control). Left on a control taken away, the browser dropped the
 * focus to the body and Base UI's restoreFocus ("popup", the Drawer's
 * FloatingFocusManager) gave it to FPL's sheet, behind the card -- and
 * again a frame later, taking it from the tab an arrow key had just moved
 * it to (checkpoints.spec, 2026-11-18); a frame's wait of our own to win
 * that race took the focus back to the old tab 4 ms after an arrow moved
 * it (3 of 4 runs, the night of 2026-11-19). Nothing goes to the body now,
 * so nothing is restored and nothing waits a frame: the tabs are kept
 * mounted under the overview (PanelTabs), so they know their order in the
 * commit that shows them, and an arrow from the tab focused there goes
 * from it.
 */
export function useFocusKept(
  tab: PanelTab | null,
  headRef: RefObject<HTMLElement | null>,
  pagesRef: RefObject<HTMLElement | null>,
): (next: PanelTab | null) => void {
  const held = useRef(false);
  const hold = useCallback(
    (next: PanelTab | null) => {
      const focused = document.activeElement;
      // A tab chosen from another stays: only the overview's coming or
      // going takes the tabs away. A page's control goes with any change.
      const goes = !!pagesRef.current?.contains(focused) || (!!headRef.current?.contains(focused) && (tab === null || next === null));
      held.current = goes;
      if (goes) pagesRef.current?.closest<HTMLElement>("[data-sheet-card]")?.focus({ preventScroll: true });
    },
    [tab, headRef, pagesRef],
  );
  useLayoutEffect(() => {
    if (!held.current) return;
    held.current = false;
    const to = tab
      ? headRef.current?.querySelector<HTMLElement>(`[data-testid="panel-tab-${tab}"]`)
      : pagesRef.current?.querySelector<HTMLElement>("button, a[href], [tabindex='0']");
    to?.focus({ preventScroll: true });
  }, [tab, headRef, pagesRef]);
  return hold;
}
