/**
 * Brings a list's selected row into sight, if it is not already -- and
 * leaves it alone if it is. Returns a function that calls it off, for an
 * effect's cleanup.
 *
 * The browser's own: once whatever around the row is moving has finished
 * (the Web Animations API's `finished`, asked of the card or drawer the
 * row is in, its subtree whole), `scrollIntoView({ block: "nearest" })`,
 * which moves nothing for a row already in sight -- a row clicked in the
 * list itself stays under the pointer -- and scrolls every scroller
 * round one that is not. It replaced a watch of every frame, up to 90,
 * for two in a row with nothing moving, and a hand-made scroll to the
 * middle of the seen band, which the checkpoints spec caught out more
 * than once on a busy runner (the owner's "replace anything we can with
 * stock", 2026-12-03).
 *
 * The wait is for an accordion section opening, whose content clips and
 * grows for 200 ms, or the card or drawer sliding in: a scroll while a
 * section grows scrolls its clipping content too, which snaps back to
 * zero as it finishes, taking the row with it. A frame first, so an
 * animation that starts a frame after the reveal was asked for is waited
 * for too. One that never ends (a spinner) or is not running is not.
 *
 * Its room is CSS's scroll-margin: a line's clear of either edge, so
 * a row brought in from below is not the last line in sight, and at the
 * foot the room the sheet or card is slid below the screen's foot by its
 * detent (--sheet-offset, the Drawer's snap offset copied down to what is
 * in it, SheetDrawer and CardStack), the lower part of its scroller out
 * of sight: without it a row "in view" of a half-detent card's scroller
 * was below the screen (checkpoints.spec:211, main's run 47061442916). A
 * pinned head's room is the scroller's own scroll-padding.
 */
export function revealRow(row: HTMLElement | null): () => void {
  if (!row) return () => {};
  let live = true;
  const frame = requestAnimationFrame(() => {
    const around = row.closest<HTMLElement>("[data-sheet-card], [role='dialog']") ?? row.ownerDocument.body;
    const moving = around
      .getAnimations({ subtree: true })
      .filter((a) => a.playState === "running" && a.effect?.getTiming().iterations !== Infinity)
      // A cancelled one has finished moving too.
      .map((a) => a.finished.catch(() => undefined));
    void Promise.all(moving).then(() => {
      if (!live || !row.isConnected) return;
      row.style.scrollMarginTop = ROOM;
      row.style.scrollMarginBottom = `calc(var(--sheet-offset, 0px) + ${ROOM})`;
      row.scrollIntoView({ block: "nearest" });
    });
  });
  return () => {
    live = false;
    cancelAnimationFrame(frame);
  };
}

/** The room kept clear of a scroller's edge: a line of a list's. A row
 *  clicked within it of an edge comes in by that much, the line past it
 *  shown. */
const ROOM = "3rem";
