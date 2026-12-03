import { useId } from "react";

/**
 * A popup's own check, for a `finalFocus` given as a function, that the
 * focus is still its own as it closes. Base UI (1.9) gives the focus back
 * to the trigger only where it is still inside the closing popup, or
 * nowhere, but skips that check when finalFocus is a function: a menu
 * Escaped and another opened before its fade had ended took the focus back
 * as it went and shut the one just opened (RowMenuImpl, flights.spec:294,
 * CI run 47055306970). `home` goes on the popup; `stayed()` is true while
 * the focus is in it, on it, or nowhere.
 */
export function useFocusHome() {
  const id = useId();
  return { home: { "data-focus-home": id }, stayed: () => focusStayed(id) };
}

function focusStayed(id: string) {
  const active = document.activeElement;
  if (!active || active === document.body || !active.isConnected) return true;
  return active.closest("[data-focus-home]")?.getAttribute("data-focus-home") === id;
}
