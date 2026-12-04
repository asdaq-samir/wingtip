import { useCallback, useEffect, useLayoutEffect, useState, type CSSProperties, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { Drawer } from "@base-ui/react/drawer";
import { cn } from "cn";
import { PILL_RADIUS, type PanelState } from "../../lib/mapChrome";
import { closeTopCard } from "../../lib/openCards";
import { cardOpening, dropCard, openedFrom, setCard, useSheetCards, type CardEntry } from "../../lib/sheetCards";
import { AT_PILL, letGo, snapsOf } from "./insets";
import { EASE, FROM_BELOW, FROM_EDGE, GONE, RISE, SIDE_EASE } from "./cardMotion";
import { UNDER_INDICATOR } from "./SheetDrawer";
import { GRABBER_FOOT_ROOM } from "./SheetGrabber";
import { cardSettled, sheetTopRef, useRidingCard } from "./sheetTopSlot";
import { SheetViewport } from "./SheetViewport";
import { PointerTapDiv } from "./PointerTapDiv";
import { tapOpens } from "./sheetLayout";
import { useCardScrollRoom } from "./cardScrollRoom";
import { CardFootSlot } from "./CardFoot";
import { inCardFoot, useCardFootHeight } from "./cardFeet";
import { escapeIsTheBoxs } from "../ui/dismiss";

export interface StackProps {
  /** A phone's sheet: the cards are drawers with its sizes and its swipe.
   *  Else the side panel's: each covers the panel, nothing to swipe. */
  onPhone: boolean;
  fromBottom: boolean;
  /** Eased only once the sheet has been drawn where it rests (useDrawn). */
  ready: boolean;
  /** The top card's grabber (SheetGrabber, the plain one), for its own size. */
  grabber: (size: PanelState, ask: (size: PanelState) => void) => ReactNode;
  /** The card look: the sheet's own. */
  look: string;
  /** Under the body's glass, the shade the sheet's body has (SheetParts). */
  below: string;
  /** From `md` up, the cards in the inspector's column at the map's right
   *  (MapPanel), not over the side panel: they come in from its edge. */
  inspector?: boolean;
}

/**
 * The cards over the map's sheet, each Base UI's own nested Drawer (the
 * owner, 2026-11-11: "Yes", the stock Drawer's nested drawers in place of
 * the hand-built card stack), stacked over the sheet as Apple Maps stacks
 * its cards, the last opened on top. Drawn in the sheet's own Drawer, so
 * each is its nested drawer: while one is open the sheet's swipe is the
 * card's, Escape is the card's (the top one's), and the sheet under it is
 * left where it was -- its size, its search, its list and its place in it.
 *
 * Each card has its own snap point among the sheet's three sizes (the
 * owner, 2026-11-11: "Just let the drawer do what it does"; "each card
 * sizes its own drawer"), its entry's `at`: it opens at the size of the
 * card it is opened from, else at half (cardOpening; Emergency all the way
 * up), then where the pilot drags it or the card asks (useCardSize). The sheet under
 * it, and each card under it, stay at their own. Put on the page inside the
 * sheet's popup (`host`), so a card is in the sheet for what looks for it
 * there (the browser tests, index.css), and placed from the sheet's snap
 * offset to its own. The keyboard's inset is the Drawer's own
 * (VirtualKeyboardProvider).
 *
 * Every card's drawer has one place in React's tree for its life: side by
 * side, by its id, in one Drawer of their own (`Cards`), whatever opens,
 * closes, is kept or raised over or under it, so React never draws one
 * anew with another parent (a card drawn all the way up for a frame, one
 * kept drawn anew closed).
 * Side by side they cannot tell the sheet themselves -- a Drawer tells its
 * parent how many are open over it by setting, not adding (useDialogRoot's
 * onNestedDialogOpen; @base-ui/react 1.9.0), so the last card to speak
 * would win -- so their Drawer, open while any card is, is what the sheet
 * hears: one nested drawer up. Each card's portal goes into a place of
 * its own in the host, one keyed element a card in the stack's order, so
 * React itself puts a raised card's last, over the rest and what the page
 * finds last (the browser tests' front sheet).
 */
export function CardStack(p: StackProps & { host: HTMLElement | null }) {
  const stack = useSheetCards((s) => s.stack);
  const riding = useRidingCard();
  const [places, setPlaces] = useState<Record<string, HTMLElement | null>>({});
  const placed = useCallback(
    (id: string, node: HTMLElement | null) => setPlaces((was) => (was[id] === node ? was : { ...was, [id]: node })),
    [],
  );
  if (!p.host) return null;
  const top = [...stack].reverse().find((entry) => entry.state === "open")?.id;
  return (
    <>
      {createPortal(
        stack.map((entry) => <CardPlace key={entry.id} id={entry.id} placed={placed} />),
        p.host,
      )}
      <Cards open={top !== undefined}>
        {stack.map((entry) => {
          const place = places[entry.id];
          return place ? (
            <CardDrawer key={entry.id} entry={entry} top={entry.id === top} riding={entry.id === riding} {...p} host={place} />
          ) : null;
        })}
      </Cards>
    </>
  );
}

/** A card's place in the host, where its drawer's portal goes. */
function CardPlace({ id, placed }: { id: string; placed: (id: string, node: HTMLElement | null) => void }) {
  const ref = useCallback((node: HTMLDivElement | null) => placed(id, node), [id, placed]);
  return <div ref={ref} className="contents" />;
}

/**
 * The cards' own Drawer, nested in the sheet's: open while any card is, so
 * the sheet hears one drawer up over it whichever cards open and close
 * under its children (CardStack). It has no popup of its own, nothing to
 * swipe or close: Escape, a tap outside, are its cards' (each card is its
 * nested drawer, which Base UI gives them first) and refused here.
 */
function Cards({ open, children }: { open: boolean; children: ReactNode }) {
  return (
    <Drawer.Root
      open={open}
      modal={false}
      disablePointerDismissal
      onOpenChange={(next, details) => {
        if (!next) details.cancel();
      }}
    >
      {children}
    </Drawer.Root>
  );
}

function CardDrawer({
  entry,
  top,
  riding,
  host,
  ...p
}: StackProps & { entry: CardEntry; top: boolean; riding: boolean; host: HTMLElement }) {
  const { id, frame } = entry;
  // Its scroller, the target of the caller's portal (useCardFrame).
  const slot = useCallback((node: HTMLElement | null) => setCard(id, { slot: node }), [id]);
  const { onPhone, fromBottom } = p;
  // The sheet's own snap points, the same constant values (sheet/insets).
  const snaps = snapsOf(fromBottom);
  // Its own snap point, kept in its entry: set as it opens, at the size of
  // the card it is opened from (cardOpening), from then on the pilot's or
  // the card's (useCardSize).
  const unset = entry.at === undefined && entry.state === "open";
  const from = useSheetCards((s) => (unset ? openedFrom(s.stack, id) : undefined));
  const at = entry.at ?? cardOpening(entry, from);
  // Its size set before it opens, so it comes up to it (RISE).
  useLayoutEffect(() => {
    if (unset) setCard(id, { at });
  }, [unset, id, at]);
  const ask = useCallback((size: PanelState) => setCard(id, { at: size }), [id]);
  // Gone, it is no longer up (useCardUp).
  useEffect(() => () => cardSettled(id, false), [id]);
  // Every card swiped down from half closes, as its ✕ does: the top card's
  // close (lib/openCards), so a form with an edit still asks first; the
  // main sheet alone, Search and FPL, stays at its pill (the owner,
  // 2026-11-26). From all the way up a swipe brings it to half, the
  // Drawer's next snap point, and it stays open (the owner, 2026-11-14).
  const swipeCloses = at !== "full";
  // Swiped away, it goes on down off the screen as it closes (RISE): told
  // here, as the close is the page's (closeTopCard), not the Drawer's own.
  const [swiped, setSwiped] = useState(false);
  const swipeClose = () => {
    setSwiped(true);
    closeTopCard();
  };
  // A drag let go (letGo): the top card's alone; a card under it refuses a close.
  const snapped = (point: Drawer.Root.SnapPoint | null, details: Drawer.Root.SnapPointChangeEventDetails) => {
    if (top) letGo(point, details, { fromBottom, at, ask, park: "half", close: swipeCloses ? swipeClose : undefined });
    else if (point === null) details.cancel();
  };
  const topSlot = onPhone && fromBottom && riding;
  // Its tab bar's slot at the screen's foot, in sight while it is the top
  // card and open, through every drag and slide, as FPL's foot bar is
  // (sheet/FootBar): out of sight from the moment its size is the pill.
  const footShown = top && entry.state === "open" && entry.at !== undefined && at !== "peek";
  const footPx = useCardFootHeight(id);
  return (
    <Drawer.Root
      // Mounted closed, opened once its size is set (the layout effect
      // above, before the first paint): so it comes up from the front's top
      // (RISE) at its own size.
      open={entry.state === "open" && entry.at !== undefined}
      modal={false}
      swipeDirection={fromBottom ? "down" : "up"}
      snapPoints={onPhone ? snaps.points : undefined}
      snapToSequentialPoints
      snapPoint={onPhone ? snaps.at[at] : undefined}
      onSnapPointChange={snapped}
      // Up or down: what waits for a card at rest hears it (useCardUp).
      onOpenChangeComplete={(open) => {
        cardSettled(id, open);
        if (!open) setSwiped(false);
        if (!open && entry.state === "leaving") dropCard(id);
      }}
      onOpenChange={(open, details) => {
        if (open) return;
        // The card on top alone hears it, as Base UI gives Escape to the
        // topmost of nested drawers; kept here for a tap or a swipe.
        // The focus going elsewhere -- the sheet, the map -- leaves it
        // open: it is no modal.
        // A tap on its tab bar, in its foot slot beside it (sheet/CardFoot), is not outside it.
        if (!top || details.reason === "focus-out" || (details.reason === "outside-press" && inCardFoot(details.event.target)))
          return details.cancel();
        // A box asking over the page takes the key first.
        if (escapeIsTheBoxs(details)) return;
        // The Drawer's own close carries a card swiped from half down;
        // all the way up, it comes down to half.
        if (details.reason === "swipe" && swipeCloses) return swipeClose();
        if (details.reason === "swipe") {
          details.cancel();
          ask("half");
          return;
        }
        if (frame.dismiss) return frame.dismiss(details);
        details.cancel();
        // Escape closes the top card, a level back, as a device's Back does
        // (lib/openCards), unless something took the key first (a desktop's
        // shortcuts); taken, so the Back's Escape (lib/backNavigation) goes
        // no further.
        if (details.reason !== "escape-key" || details.event.defaultPrevented) return;
        if (closeTopCard()) details.event.preventDefault();
      }}
    >
      <Drawer.VirtualKeyboardProvider>
        <Drawer.Portal container={host} keepMounted>
          {/* Over the sheet's whole popup, above the keyboard while it is up,
              no target itself: the card is. */}
          <SheetViewport
            className="pointer-events-none absolute inset-x-0 top-0 z-40 print:static"
            style={{ bottom: "var(--drawer-keyboard-inset, 0px)" }}
          >
            <Drawer.Popup
              role="region"
              aria-label={frame.label}
              aria-labelledby={frame.label ? undefined : frame.labelledBy}
              aria-describedby={undefined}
              initialFocus={frame.initialFocus ?? false}
              finalFocus={frame.finalFocus ?? false}
              data-testid={frame.testId}
              data-focus-home={frame.focusHome}
              data-sheet-card=""
              data-swiped={swiped ? "" : undefined}
              data-panel={at}
              // The side panel's card does not swipe: no sizes to swipe
              // between. Nor does a card under the top one: the top card's
              // nested drawers took that from it once (CardStack).
              data-base-ui-swipe-ignore={onPhone && top ? undefined : ""}
              // Its corners the sheet's: drawn outside the sheet's clip, so it can stand over it.
              style={onPhone ? ({ borderRadius: `${PILL_RADIUS}px ${PILL_RADIUS}px 0 0` } as CSSProperties) : undefined}
              className={cn(
                "group/sheet pointer-events-auto absolute inset-0 flex flex-col text-foreground outline-none print:static",
                p.look,
                // Its own snap offset and drag, from the sheet's offset it is
                // drawn in (--sheet-base, SheetDrawer). Its offset copied for
                // what is inside (a card's room, ProfileCard, PastFlightCard):
                // Base UI's own does not inherit.
                onPhone &&
                  "[transform:translateY(calc(var(--drawer-snap-point-offset)-var(--sheet-base,0px)+var(--drawer-swipe-movement-y)))] [--sheet-offset:var(--drawer-snap-point-offset)]",
                onPhone && p.ready && EASE,
                // Up from the screen's foot and back down to it, the Drawer's own.
                onPhone && RISE,
                !onPhone && p.ready && cn(SIDE_EASE, p.inspector ? FROM_EDGE : FROM_BELOW),
                onPhone && fromBottom && UNDER_INDICATOR,
                // Its caller gone, its content went with it: gone at once.
                entry.state === "leaving" && GONE,
              )}
            >
              {/* The map's buttons ride its top, as the sheet's (OnSheetTop), from its first frame. */}
              {topSlot && (
                <div
                  ref={sheetTopRef}
                  data-sheet-top=""
                  data-base-ui-swipe-ignore=""
                  className="pointer-events-none absolute inset-x-0 bottom-full"
                />
              )}
              {onPhone && fromBottom && top && p.grabber(at, ask)}
              {/* Its scroller ends over the grabber's box where the grabber is
                  at the foot (the side panel, a top sheet), so a row scrolled
                  to the foot is not under the box: "plates-row" and a nav log row there lost 3 to the grabber.
                  Only where the grabber is drawn, the card on top: one under
                  another, or kept mounted, kept 16 empty points at its foot, and the two rules now stay in step. */}
              <div
                className={cn(
                  "flex min-h-0 flex-1 flex-col overflow-clip rounded-[inherit]",
                  !(onPhone && fromBottom) && top && !p.inspector && GRABBER_FOOT_ROOM,
                )}
              >
                <CardScroller {...p} pill={onPhone && at === "peek"} raise={() => ask("half")} slot={slot} footPx={footPx} />
              </div>
              {!(onPhone && fromBottom) && top && p.grabber(at, ask)}
            </Drawer.Popup>
          </SheetViewport>
        </Drawer.Portal>
      </Drawer.VirtualKeyboardProvider>
      {onPhone && fromBottom && <CardFootSlot id={id} shown={footShown} />}
    </Drawer.Root>
  );
}

/**
 * A card's one scroller, the Drawer's own content (a mouse's drag there
 * selects words, a finger's moves the sheet), where the card's content is
 * put. At the pill its title row alone is in sight (data-sheet-head, the
 * card rule's 10), the rest of it hidden and out of the keyboard's reach,
 * and a tap on the row brings the card back to half.
 */
/** At half a card is the screen's height slid down by its snap offset, so
 *  its scroller ran that far below the screen's foot: a row "centred" in
 *  it was out of sight, and the log's last rows could not be scrolled up
 *  into sight at all (checkpoints.spec:154, run 47080924206: the picked
 *  row at 899 to 959 points of 844, the scroller at its end). Ended at the
 *  screen's foot by the offset, at rest, as the sheet's own scroller is
 *  (SheetScroller's BAR_END_HALF). */
const END_AT_HALF = cn(
  "group-data-[panel=half]/sheet:mb-[max(var(--sheet-offset,0px),-1*var(--sheet-offset,0px))] transition-[margin-bottom] duration-0 delay-(--motion-drawer)",
  "group-data-swiping/sheet:mb-0 group-data-swiping/sheet:transition-none print:mb-0",
);

function CardScroller({
  slot,
  pill,
  raise,
  below,
  footPx,
}: StackProps & { slot: (node: HTMLElement | null) => void; pill: boolean; raise: () => void; footPx: number }) {
  const [scroller, setScroller] = useState<HTMLElement | null>(null);
  const placed = useCallback(
    (node: HTMLElement | null) => {
      slot(node);
      setScroller(node);
    },
    [slot],
  );
  useCardScrollRoom(scroller, footPx);
  return (
    <PointerTapDiv
      onClick={pill ? (event) => tapOpens(event, raise) : undefined}
      className="flex min-h-0 flex-1 flex-col"
      style={{ "--sheet-head": "0px" } as CSSProperties}
    >
      <Drawer.Content
        ref={placed}
        data-sheet-scroll=""
        data-panel-body=""
        // What is scrolled into sight comes to rest clear of the card's
        // pinned head, a focused control included (WCAG 2.4.11): its
        // measured height (useCardScrollRoom), this its room till then.
        className={cn(
          "flex min-h-0 flex-1 flex-col overflow-y-auto scroll-pt-[calc(var(--corner-inset,0.75rem)+3.5rem)] print:overflow-visible",
          below,
          END_AT_HALF,
          pill && AT_PILL,
        )}
      />
    </PointerTapDiv>
  );
}
