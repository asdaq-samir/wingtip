import { expect, type Page } from "./test";

export const undoToast = (page: Page, words: string) => page.locator("[data-slot=toast]").filter({ hasText: words });

/** The toast's Undo taken, its timer held first by Base UI's own F6 (the
 *  Toast viewport's key to reach the toasts, which pauses them as a
 *  hovered or focused toast is): it goes by itself after lib/toast's
 *  UNDO_MS, 5 s, and on a loaded runner the click's own wait for a still
 *  button outlasted it (the night's run 47386957178, undo.spec:50 on
 *  mobile: the toast up at 37.4 s, the click begun at 39.3 s, resolved at
 *  41.1 s and the toast gone at 42.4 s before it landed). */
export async function undoFromToast(page: Page, words: string) {
  const bar = undoToast(page, words);
  await expect(bar).toBeVisible();
  await page.keyboard.press("F6");
  await bar.getByRole("button", { name: "Undo" }).click();
}
