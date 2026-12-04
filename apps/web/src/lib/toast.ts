import { useSyncExternalStore, type ReactNode } from "react";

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
 * (lib/toastManager, `createToastManager`), which are in the first load: a
 * few lines, with nothing to fetch. Only the Toaster that draws them is on
 * a chunk of its own, fetched at the first toast or once the page is idle
 * (AppToaster, issue #290). Base UI's manager tells only a Provider
 * already listening (its `add` emits to its listeners and keeps nothing,
 * @base-ui/react 1.9's createToastManager), so a call made before the
 * Toaster is up waits in `pending`, in the order asked, and is made as its
 * Provider says it is listening (`toasterReady`). Nothing here fetches, so
 * nothing here can fail to: a page gone offline before the Toaster's chunk
 * came only waits for it (AppToaster).
 */
/** Base UI's own options for a toast (its manager's `add`). */
type ToastOptions = Parameters<typeof toastManager.add>[0];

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

/** The calls made before the Toaster listens, in order; null from then on. */
let pending: (() => void)[] | null = [];
let wanted = false;
const listeners = new Set<() => void>();

/** Asks for the Toaster: at the first toast, or once the page is idle. */
export function wantToasts() {
  if (wanted) return;
  wanted = true;
  listeners.forEach((listener) => listener());
}

/** Whether the Toaster has been asked for, for AppToaster. */
export function useToastsWanted(): boolean {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => wanted,
  );
}

/** The Toaster is listening (its Provider has subscribed): the calls made
 *  before it, made now, in order. */
export function toasterReady() {
  const calls = pending ?? [];
  pending = null;
  calls.forEach((call) => call());
}

const later = (call: () => void) => {
  if (pending) {
    pending.push(call);
    wantToasts();
  } else call();
};

let next = 1;

/** A toast, by Base UI's options; its id (one given, or its own), to
 *  update it in place or take it down by. */
function add(options: ToastOptions): string {
  const id = options.id ?? `toast-${next++}`;
  later(() => toastManager.add({ ...options, id }));
  return id;
}

/** Where a confirmation goes: by the control just used, or with none (one
 *  the tap took off the screen, a sheet closing) in the stack. */
function anchorOf(near: Element | null | undefined): Element | null {
  const el = near === undefined ? (typeof document === "undefined" ? null : document.activeElement) : near;
  if (!el || el === document.body || !el.isConnected) return null;
  const r = el.getBoundingClientRect();
  return r.width || r.height ? el : null;
}

export const toast = {
  add,
  /** Nothing to take down before a toast was ever asked for. */
  close(id?: string) {
    if (wanted) later(() => toastManager.close(id));
  },
  /** What was just taken away and Undo, which gives it back: "KMSN
   *  Removed · Undo". Its id, to take it down when it no longer applies. */
  undo(title: ReactNode, onUndo: () => void, options: { testId?: string; onClose?: () => void } = {}): string {
    const id = `toast-${next++}`;
    return add({
      id,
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
  },
  /** A confirmation by the control that made it ("Flight Saved" by its
   *  Save, "Link Copied" by Share): Base UI's anchored toast, with the
   *  tint's tick, gone in two seconds; `near` the control, the one with
   *  the focus where none is given. */
  done(title: ReactNode, options: { detail?: ReactNode; near?: Element | null } = {}) {
    const anchor = anchorOf(options.near);
    if (!anchor) {
      add({ title, description: options.detail, type: "success", timeout: DONE_MS });
      return;
    }
    later(() =>
      anchoredManager.add({
        title,
        description: options.detail,
        type: "success",
        timeout: DONE_MS,
        positionerProps: { anchor, side: "top", sideOffset: 8 },
      }),
    );
  },
};
