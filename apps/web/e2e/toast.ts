import { expect, type Page } from "./test";

export const undoToast = (page: Page, words: string) => page.locator("[data-slot=toast]").filter({ hasText: words });

/** The toast's Undo taken, the toast held first by the pointer over it
 *  (Base UI's toast pauses every timer while its viewport is hovered and
 *  resumes only once the pointer leaves), the moment it is in the page and
 *  without waiting for it to come to rest, so it cannot go by itself,
 *  after lib/toast's UNDO_MS (5 s), before a loaded runner reaches its
 *  button. Held by Base UI's F6 instead it still went (undo.spec:79 on PR
 *  #738's run 47411933016): F6 came after its 5 s, and the focus F6 gives
 *  the viewport is lost when the page moves the focus after the step;
 *  Playwright's clock held still freezes the page's own address change. */
export async function undoFromToast(page: Page, words: string) {
  const bar = undoToast(page, words);
  await expect(bar).toBeAttached();
  await bar.hover({ force: true });
  await bar.getByRole("button", { name: "Undo" }).click();
}
