import type { Locator } from "@playwright/test";

/**
 * "in sight" where a list's selected row is wholly within what can be seen
 * of `scroller` (its box clipped to the screen, less the pinned head's and
 * a foot's scroll padding: revealRow's scrollIntoView "nearest" with its
 * scroll-margin), else what was measured, for the failure to say.
 */
export const inSight = (scroller: Locator) =>
  scroller.evaluate((box) => {
    const view = box.getBoundingClientRect();
    const room = getComputedStyle(box);
    const top = Math.max(view.top, 0) + (parseFloat(room.scrollPaddingTop) || 0);
    const bottom = Math.min(view.bottom, window.innerHeight) - (parseFloat(room.scrollPaddingBottom) || 0);
    const row = box.querySelector('[role="row"][data-selected]')!.getBoundingClientRect();
    const card = box.closest<HTMLElement>("[data-sheet-card]");
    return row.top >= top - 1 && row.bottom <= bottom + 1
      ? "in sight"
      : JSON.stringify({
          band: [top, bottom],
          row: [row.top, row.bottom],
          view: [view.top, view.bottom],
          card: card && [card.getBoundingClientRect().top, getComputedStyle(card).getPropertyValue("--sheet-offset")],
          room: [room.scrollPaddingTop, room.scrollPaddingBottom],
          scrollTop: box.scrollTop,
        });
  });
