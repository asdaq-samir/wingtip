import { cubicBezier } from "motion";
import { MOTION } from "../../lib/tokens";

/** The Drawer's curve (design/tokens.json motion.drawer-ease), as a function of
 *  time for the map's own eases (MapLibre takes `easing(t)`), so the map
 *  and the sheet move on one curve: Motion's own cubic-bezier, solved as a
 *  browser solves the CSS one. */
export const drawerEasing: (t: number) => number = cubicBezier(...MOTION.drawerEase);
