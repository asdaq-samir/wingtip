import { Activity, Suspense, useId, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { CardId, type CardFrame } from "../../lib/sheetCards";
import { Shown, useShown } from "../../lib/shown";
import { useCardFrame } from "./useCardFrame";
import { useSheetTop } from "./sheetTopSlot";
import { CardDialogs } from "./CardDialogs";

/**
 * Content shown as a card of its own over the map's sheet -- a place's
 * (SheetCard), the Brief, Settings (ConsoleLayer) -- a nested Drawer
 * (CardStack) with the sheet's sizes, its grabber and its swipe; drawn
 * here, for the caller's providers, and put in the drawer's scroller.
 * Escape and a swipe down from half are its drawer's: the top card closed
 * (lib/openCards), or for Escape the caller's own `dismiss`; a tap on the
 * map leaves it open, the map's own tap deciding. It sizes its own drawer: half as it opens, then
 * useCardSize from its content (or its owner's, by `cardId`).
 *
 * `open`, for a card kept between its openings (the Nav Log, the Profile,
 * the Stops; the owner, 2026-11-11): drawn from its first opening on, its
 * drawer closed while it is not open and its content kept in React's own
 * <Activity mode="hidden"> once its drawer has gone down, its state held
 * and its effects stopped, so opening it again builds nothing -- the Nav
 * Log was 0.6 s to build -- and it goes down with its face on it. Kept is
 * not working: what is inside reads it is out of sight (lib/shown).
 */
export function CardLayer({
  label,
  dismiss,
  finalFocus,
  cardId,
  open,
  children,
}: {
  label?: string;
  dismiss?: CardFrame["dismiss"];
  /** Where the focus goes as it closes (Base UI's); left where it is by default. */
  finalFocus?: CardFrame["finalFocus"];
  cardId?: string;
  open?: boolean;
  children: ReactNode;
}) {
  const fallback = useId();
  const id = cardId ?? fallback;
  const shown = useShown() && open !== false;
  const slot = useCardFrame({ label, dismiss, finalFocus, open }, id);
  // Hidden once its drawer has finished going down (useCardUp's signal,
  // the Drawer's onOpenChangeComplete), not as it starts to.
  const up = useSheetTop((s) => s.up.includes(id));
  return slot
    ? createPortal(
        <Shown.Provider value={shown}>
          {/* Its dialogs its own, not the sheet's (CardDialogs). */}
          <CardDialogs>
            {/* A card's content from a chunk not in yet (the tap cards,
                routePanelParts' cardsPanel) waits inside its own card: with
                no boundary here it hid the whole page under MapPage's, which
                put the card's own entry away and back with every try, and
                Find Nearby's Stops opened before the chunk was in looped
                until React gave up (error 185, the page's error shown). */}
            <Suspense fallback={null}>
              <Activity mode={shown || up ? "visible" : "hidden"}>
                <CardId.Provider value={id}>{children}</CardId.Provider>
              </Activity>
            </Suspense>
          </CardDialogs>
        </Shown.Provider>,
        slot,
      )
    : null;
}
