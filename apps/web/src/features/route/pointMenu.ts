import { useRef, type ComponentType, type ReactNode } from "react";
import { useFocusHome } from "../../lib/focusHome";
import {
  DropdownMenuGroup,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuShortcut,
} from "../../components/ui/dropdown-menu";

/** The menu's own parts, a DropdownMenu's (shadcn's): FPL's timeline's
 *  "⋯" and the route box's pill (RoutePill) alike. */
export interface MenuKit {
  Item: ComponentType<{ onClick?: () => void; variant?: "default" | "destructive"; "data-testid"?: string; children?: ReactNode }>;
  /** Round a Label and what it names, as Base UI asks. */
  Group: ComponentType<{ children?: ReactNode }>;
  Label: ComponentType<{ children?: ReactNode }>;
  Separator: ComponentType;
  Shortcut: ComponentType<{ className?: string; children?: ReactNode }>;
}

export const DROPDOWN: MenuKit = {
  Item: DropdownMenuItem,
  Group: DropdownMenuGroup,
  Label: DropdownMenuLabel,
  Separator: DropdownMenuSeparator,
  Shortcut: DropdownMenuShortcut,
};

/**
 * A sheet, a dialog or a search opened from a menu's item once the menu has
 * closed and given the focus back to what opened it: opened while the menu
 * still held the focus, a desktop's popover lost it to the menu and took
 * that for a click outside it, and closed (the hold spec on the desktop
 * project); and with the focus back there as it opens, the sheet gives it
 * back there as it closes, where VoiceOver was left on the page. `keep`, the focus left where the opened thing puts it (the
 * route box's search, which takes it itself). `finalFocus` is Base UI's
 * menu popup's: true gives the focus back, false leaves it; `home` goes
 * on that popup.
 */
export function useAfterMenu() {
  const pending = useRef<{ go: () => void; keep: boolean } | null>(null);
  const focus = useFocusHome();
  return {
    /** On the menu's popup, for `finalFocus`'s check (useFocusHome). */
    home: focus.home,
    later:
      (go: () => void, keep = false) =>
      () => {
        pending.current = { go, keep };
      },
    finalFocus: () => {
      const next = pending.current;
      // Closed without a pick: back only while the focus is still the
      // menu's, not taken by a menu opened as this one faded.
      if (!next) return focus.stayed();
      pending.current = null;
      window.setTimeout(next.go);
      return !next.keep;
    },
  };
}
