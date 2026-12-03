import type { Locator } from "@playwright/test";

/**
 * "middle" where a list's selected row is within a quarter of the middle of
 * what can be seen of `scroller` (revealRow's own band: the scroller's box
 * clipped to the screen, less the pinned head's and a foot's scroll
 * padding), else what was measured, for the failure to say.
 */
export const offMiddle = (scroller: Locator) =>
  scroller.evaluate((box) => {
    const view = box.getBoundingClientRect();
    const room = getComputedStyle(box);
    const top = Math.max(view.top, 0) + (parseFloat(room.scrollPaddingTop) || 0);
    const bottom = Math.min(view.bottom, window.innerHeight) - (parseFloat(room.scrollPaddingBottom) || 0);
    const row = box.querySelector('[role="row"][data-selected]')!.getBoundingClientRect();
    const card = box.closest<HTMLElement>("[data-sheet-card]");
    const ratio = Math.abs((row.top + row.bottom) / 2 - (top + bottom) / 2) / (bottom - top);
    return ratio < 0.25
      ? "middle"
      : JSON.stringify({
          ratio,
          band: [top, bottom],
          row: [row.top, row.bottom],
          view: [view.top, view.bottom],
          card: card && [card.getBoundingClientRect().top, getComputedStyle(card).getPropertyValue("--drawer-snap-point-offset")],
          room: [room.scrollPaddingTop, room.scrollPaddingBottom],
          scrollTop: box.scrollTop,
        });
  });
