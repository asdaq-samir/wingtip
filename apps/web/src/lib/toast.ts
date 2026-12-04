import type { ReactNode } from "react";

import { anchoredManager, toastManager } from "./toastManager";

/**
 * Brief news that goes by itself -- the progress line, "Charts Saved
 * Offline", "Route Cleared · Undo" -- as Base UI's Toast, the toast
 * shadcn's own page now opens (docs/design/web.md, gap 3). A confirmation
 * with Undo is a toast with its action (Base UI's `actionProps`, the web's
 * stock confirmation, at the owner's ask, 2026-11-10), and a confirmation
 * of a control's ("Copied") an anchored toast by that control (`done`).
 * What went wrong is never a toast: it is said where it happens
 * (lib/problems).
 *
 * The calls are Base UI's own (`toast.add` and `toast.close` take the
 * toast manager's options as they are), on Base UI's managers
 * (lib/toastManager, `createToastManager`), whose Toaster is in the first
 * load and mounted before the pages (main.tsx, AppToaster), so its
 * Providers are listening before any page's effect can ask for a toast:
 * Base UI's manager keeps nothing for a Provider not yet listening.
 */
/** How long an Undo stays: long enough to read its two or three words and
 *  reach it, and no longer, since on a phone it sits over FPL's head
 *  (Search, the title, the ✕) for as long as it is up (the HIG review,
 *  2026-11-21: kept where it is, as iOS's banners are, its time shortened;
 *  the owner took it). 5 s, Gmail's Undo Send's least and between
 *  Material's short (4 s) and long (10 s) snackbar; it was 8. Base UI's
 *  toast holds its timer while it is hovered or focused, so a keyboard or
 *  a pointer reaching for Undo keeps it, and Cmd-Z undoes the same step
 *  after it has gone (lib/planUndo). */
export const UNDO_MS = 5_000;
/** How long a confirmation by its control stays, as Apple's "Copied". */
const DONE_MS = 2_000;

/** Where a confirmation goes: by the control just used, or with none (one
 *  the tap took off the screen, a sheet closing) in the stack. */
function anchorOf(near: Element | null | undefined): Element | null {
  const el = near === undefined ? (typeof document === "undefined" ? null : document.activeElement) : near;
  if (!el || el === document.body || !el.isConnected) return null;
  const r = el.getBoundingClientRect();
  return r.width || r.height ? el : null;
}

export const toast = {
  /** A toast, by Base UI's options; its id (one given, or Base UI's own),
   *  to update it in place or take it down by. */
  add: toastManager.add,
  close: toastManager.close,
  /** What was just taken away and Undo, which gives it back: "KMSN
   *  Removed · Undo". Its id, to take it down when it no longer applies. */
  undo(title: ReactNode, onUndo: () => void, options: { testId?: string; onClose?: () => void } = {}): string {
    const id: string = toastManager.add({
      title,
      type: "undo",
      timeout: UNDO_MS,
      onClose: options.onClose,
      actionProps: {
        children: "Undo",
        // Base UI leaves the closing to the action's own handler.
        onClick: () => {
          onUndo();
          toast.close(id);
        },
        ...(options.testId ? { "data-testid": options.testId } : {}),
      },
    });
    return id;
  },
  /** A confirmation by the control that made it ("Flight Saved" by its
   *  Save, "Link Copied" by Share): Base UI's anchored toast, with the
   *  tint's tick, gone in two seconds; `near` the control, the one with
   *  the focus where none is given. */
  done(title: ReactNode, options: { detail?: ReactNode; near?: Element | null } = {}) {
    const anchor = anchorOf(options.near);
    if (!anchor) {
      toastManager.add({ title, description: options.detail, type: "success", timeout: DONE_MS });
      return;
    }
    anchoredManager.add({
      title,
      description: options.detail,
      type: "success",
      timeout: DONE_MS,
      positionerProps: { anchor, side: "top", sideOffset: 8 },
    });
  },
};
