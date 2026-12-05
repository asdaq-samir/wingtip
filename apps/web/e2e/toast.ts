import { expect, type Page } from "./test";

/** The toasts, by role: Base UI's Toast.Viewport is a region named
 *  Notifications and each toast in it a dialog (ui/toast). Hidden ones
 *  counted too (one past the stack's limit, one fading out), as a count
 *  of what the page holds. */
export const toasts = (page: Page) => page.getByRole("region", { name: "Notifications" }).getByRole("dialog", { includeHidden: true });

/** The toasts that say `words`. */
export const toastSaying = (page: Page, words: string | RegExp) => toasts(page).filter({ hasText: words });

/** The progress toasts ("Planning…"), by Base UI's own data-type. */
export const loadingToasts = (page: Page) => toasts(page).and(page.locator("[data-type=loading]"));

/** The toast's Undo taken, the toast held first by the pointer over it
 *  (Base UI's toast pauses every timer while its viewport is hovered and
 *  resumes only once the pointer leaves), as soon as it has come in, so it
 *  cannot go by itself, after lib/toast's UNDO_MS (5 s), before a loaded
 *  runner reaches its button. Held by Base UI's F6 instead it still went (undo.spec:79 on PR
 *  #738's run 47411933016): F6 came after its 5 s, and the focus F6 gives
 *  the viewport is lost when the page moves the focus after the step;
 *  Playwright's clock held still freezes the page's own address change. */
export async function undoFromToast(page: Page, words: string) {
  const bar = toastSaying(page, words);
  await expect(bar).toBeAttached();
  await bar.hover();
  await bar.getByRole("button", { name: "Undo" }).click();
}
