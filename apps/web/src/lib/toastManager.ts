import { Toast } from "@base-ui/react/toast";

/**
 * The app's Base UI toast managers, which lib/toast's calls reach and the
 * Toaster's Providers listen to (components/ui/toast). In the first load:
 * Base UI's createToastManager is a set of listeners and an id, all the
 * rest of its Toast (the Toaster) on a chunk of its own (AppToaster).
 *
 * Two, as Base UI's docs keep stacked and anchored toasts apart: the
 * stack at the screen's edge (progress, an Undo), and the confirmations
 * anchored to the control that made them ("Copied" by the Copy).
 */
export const toastManager = Toast.createToastManager();
export const anchoredManager = Toast.createToastManager();
