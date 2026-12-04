import { useLayoutEffect, useRef } from "react";
import { raiseCard, setCard, useSheetCards, type CardFrame, type CardState } from "../../lib/sheetCards";
import { useShown } from "../../lib/shown";
import { useLatest } from "../../lib/steady";

/**
 * A card's own nested Drawer over the map's sheet (CardStack), held while
 * the caller draws it: the drawer's content element, the target of the
 * React portal the caller draws its content into, once the drawer is
 * there. Open while what it is drawn in is in sight (lib/shown): under a
 * page put away (TabKept) it is kept, closed, and opens again as it was
 * when the page is back. `id` is the card's (useCardSize).
 *
 * Held in a layout effect, so the drawer is on the page in the same frame
 * as the tap. Its drawer is mounted once for the card's life (CardStack,
 * keepMounted), so the portal's target never changes under the content
 * and the content is drawn once.
 */
export function useCardFrame(frame: CardFrame & { fullScreen?: boolean; title?: string; open?: boolean }, id: string): HTMLElement | null {
  // A card kept between its openings (`open`, CardLayer's) is shown only
  // while it is open; one drawn only while open is open while drawn.
  const open = frame.open ?? true;
  const shown = useShown() && open;
  const slot = useSheetCards((s) => s.stack.find((entry) => entry.id === id)?.slot ?? null);
  // The caller's latest, read as the Drawer tells it something.
  const latest = useLatest(frame);
  const { fullScreen, title, testId, label, labelledBy } = frame;
  const state: CardState = shown ? "open" : "kept";
  const opened = useRef({ fullScreen, state });
  useLayoutEffect(() => {
    const { fullScreen, state } = opened.current;
    const entry = {
      id,
      fullScreen,
      state,
      frame: {
        dismiss: latest.current.dismiss && ((details) => latest.current.dismiss?.(details)),
        initialFocus: latest.current.initialFocus,
        finalFocus: latest.current.finalFocus,
        focusHome: latest.current.focusHome,
      } satisfies CardFrame,
    };
    // One opened again while its last drawer still closes takes its place,
    // and its drawer: the same element, so its content goes back into it.
    useSheetCards.setState((s) => ({
      stack: [...s.stack.filter((e) => e.id !== id), { ...entry, slot: s.stack.find((e) => e.id === id)?.slot ?? null }],
    }));
    // Its caller gone (the Map card's close, an airplane's edit cancelled):
    // its drawer is closed, not taken off the page open, so Base UI's close
    // runs -- the focus handed back (finalFocus), the sheet told no card is
    // up over it, its focus manager's marks and Escape put back -- and the
    // entry goes once that close is done (CardStack's onOpenChangeComplete).
    // Its content went with its caller, so it closes at once (CardStack's
    // GONE), not as an empty card sliding away.
    return () => {
      useSheetCards.setState((s) => ({
        stack: s.stack.flatMap((e) => (e.id !== id ? [e] : e.at === undefined ? [] : [{ ...e, state: "leaving" as const }])),
      }));
    };
  }, [id, latest]);
  useLayoutEffect(() => setCard(id, { state }), [id, state]);
  // Opened again by the pilot, it opens by the card rule's 2 as a new card
  // does (CardStack's cardOpening), not at the size it was put away at, and
  // on top, the newest card: kept where it was first opened in the stack,
  // You opened from the Map card's gear came up under it (the owner's
  // iPhone, 2026-11-14). Kept closed under a card over it, it comes back
  // as it was.
  useLayoutEffect(() => {
    if (open) raiseCard(id);
  }, [id, open]);
  useLayoutEffect(() => setCard(id, { title }), [id, title]);
  useLayoutEffect(() => {
    const was = useSheetCards.getState().stack.find((e) => e.id === id)?.frame;
    if (was && (was.testId !== testId || was.label !== label || was.labelledBy !== labelledBy))
      setCard(id, { frame: { ...was, testId, label, labelledBy } });
  }, [id, testId, label, labelledBy]);
  return slot;
}
