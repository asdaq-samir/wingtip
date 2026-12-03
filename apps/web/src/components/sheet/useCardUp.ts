import { useContext, useEffect, useState } from "react";
import { CardId } from "../../lib/sheetCards";
import { useSheetTop } from "./sheetTopSlot";

/** The longest a card's later content waits for its drawer, ms: a drawer
 *  that never says it has come up does not hold it back for good. */
const LATEST_MS = 800;

/**
 * Whether the card this is drawn in has finished coming up (its Drawer's
 * onOpenChangeComplete, sheetTopSlot's cardSettled): for what is past a
 * card's first screen to be drawn after its ease, not in its frames, where
 * the Nav Log's whole list was one long task as the card slid up. Once up, up for the card's life; drawn outside a
 * card (CardId), up.
 */
export function useCardUp(): boolean {
  const upNow = useCardUpNow();
  const [up, setUp] = useState(upNow);
  if (upNow && !up) setUp(true);
  useEffect(() => {
    if (up) return;
    const timer = window.setTimeout(() => setUp(true), LATEST_MS);
    return () => window.clearTimeout(timer);
  }, [up]);
  return up;
}

/**
 * Whether the card this is drawn in is up now: false again as it closes
 * and true each time it has come up anew, where useCardUp stays up for
 * the card's life. A card closed is kept drawn and opened again as it
 * was (the Nav Log's, its scroller where it was left), so what is to be
 * done at each opening -- a picked row brought back into sight -- waits on
 * this. Drawn outside a card (CardId), up.
 */
export function useCardUpNow(): boolean {
  const id = useContext(CardId);
  return useSheetTop((s) => id === null || s.up.includes(id));
}

/**
 * Which cards are up, as one key that changes as any card comes up or goes:
 * for what is to be looked at again once a card has settled over or beside
 * this one, which can move it with no animation of its own to wait for.
 */
export function useCardsUp(): string {
  return useSheetTop((s) => s.up.join(" "));
}
