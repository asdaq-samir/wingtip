/**
 * What a press outside a dialog, a sheet or a popover is not: Base UI
 * hears it as a close (`onOpenChange(false)`, reason "outside-press"),
 * and these keep it open by cancelling that close.
 */
interface CloseDetails {
  reason: string;
  event: Event;
  cancel: () => void;
}

/** True, and the close cancelled, when the press that would close it
 *  landed in one of `places`. */
export function keepOpenOn(details: CloseDetails, places: string): boolean {
  if (details.reason !== "outside-press") return false;
  const at = details.event.target;
  if (!(at instanceof Element) || !at.closest(places)) return false;
  details.cancel();
  return true;
}

/** A toast is not "outside" in the sense a sheet means: the toasts' stack
 *  is outside the sheet's tree, and the outside-press listener is on the
 *  document, so a tap on a toast's Undo would close the sheet under it.
 *  Toasts sit above every sheet, so a tap on one is meant for it. */
export const TOAST = "[data-slot=toast-viewport]";

/** The boxes that ask something over the whole page (SheetDialog's phone
 *  sheet, its Dialog and its AlertDialog), open. */
const BOX_OVER_PAGE = ":is([data-slot=sheet-content], [data-slot=dialog-content], [data-slot=alert-dialog-content])[data-open]";

/**
 * True, and the close cancelled, when an Escape heard by a card is the
 * box's over it: a box that opened by itself (Ready to Fly's, as a dry
 * run starts from the Profile card) can find the focus still in the card,
 * and the card's own dismiss, a tree of its own, would close the card
 * behind the box and stop the key there. Let through, it reaches the
 * box's dismiss on the document, which closes the box.
 */
export function escapeIsTheBoxs(details: CloseDetails & { allowPropagation: () => void }): boolean {
  if (details.reason !== "escape-key") return false;
  const at = details.event.target;
  const box = document.querySelector(BOX_OVER_PAGE);
  if (!box || (at instanceof Node && box.contains(at))) return false;
  details.cancel();
  details.allowPropagation();
  return true;
}
