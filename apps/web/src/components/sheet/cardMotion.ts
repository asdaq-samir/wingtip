import { cn } from "cn";
import { SHEET_SLIDE } from "./insets";

/** How a card is put away: on a page's time (motion.page), shorter than
 *  its coming, as a system answers faster than the pilot decides (the
 *  owner took it, 2026-11-27). Base UI's own ending
 *  style, its time alone changed: the Drawer waits on the popup's own
 *  transition, so nothing mirrors it. SheetDrawer's GIVE_WAY brings the
 *  sheet back on the same time. */
const AWAY = "data-ending-style:duration-(--motion-page)";

/** A card's drag eased on the Drawer's own curve, never under a finger;
 *  its fade as it is put away the same, on AWAY's time. */
export const EASE = `transition-[transform,opacity] duration-(--motion-drawer) ease-(--motion-drawer-ease) ${AWAY} data-swiping:transition-none ${SHEET_SLIDE}`;

/**
 * A card comes up where the sheet's top is and eases from there to its
 * own size, as Apple Maps' place card takes over its sheet at the height
 * the sheet is, faded in; put away, it goes back to the sheet's top and
 * fades. Base UI's own data-starting-style and data-ending-style, with no
 * figure read by hand: the card's popup is drawn inside the sheet's, at
 * its top, so no move at all (translateY(0)) is the sheet's top. So the
 * map's buttons ride its top from its first frame (sheetTopSlot). Swiped
 * away it carries on down off the screen -- from the let-go on Base UI's
 * own data-swipe-dismiss, which it clears once the page's close comes,
 * then CardStack's data-swiped --
 * as the stock PhoneSheet does, rather than going back up as it fades.
 * It once read the front sheet's and the sheet under it's snap offsets
 * off their popups to come from and go to (frontOffset, frontUnder).
 *
 * Base UI plays that entry only for a drawer that opens after it has
 * mounted; one mounted already open is drawn where it rests from its first
 * frame, which before it has measured itself is all the way up. So a
 * card's drawer opens the render after its size is set (CardDrawer's
 * `open`), and is never drawn anew after that (CardStack).
 */
export const RISE = cn(
  "data-starting-style:[transform:translateY(0)] data-starting-style:opacity-0",
  "data-ending-style:[transform:translateY(0)] data-ending-style:opacity-0",
  "data-swiped:data-ending-style:[transform:translateY(100%)] data-swipe-dismiss:data-ending-style:[transform:translateY(100%)]",
);

/** A card whose caller has gone (an airport's ✕, a card swiped away):
 *  its content went with the caller, so it is gone at once rather than
 *  an empty card sliding away; the sheet or the card under it fades back
 *  in on its own time (SheetDrawer's GIVE_WAY). Base UI's close still
 *  runs, with no animation to wait for. */
export const GONE = "data-ending-style:transition-none data-ending-style:opacity-0";

/** From `md` up a card has no sizes to slide between: it comes in and goes
 *  with a fade and a short move from where it stands -- from the right
 *  edge in the inspector's column, up over the side panel -- on the
 *  Drawer's time, as Apple Maps' place card does on an iPad, where it was
 *  there and gone in one frame while the map eased to make room for it.
 * Opacity only under Reduce
 *  Motion. */
export const SIDE_EASE = `card-fade transition-[translate,opacity] duration-(--motion-drawer) ease-(--motion-drawer-ease) ${AWAY} data-starting-style:opacity-0 data-ending-style:opacity-0 motion-reduce:translate-none`;
export const FROM_EDGE = "data-starting-style:translate-x-4 data-ending-style:translate-x-4";
export const FROM_BELOW = "data-starting-style:translate-y-2 data-ending-style:translate-y-2";
