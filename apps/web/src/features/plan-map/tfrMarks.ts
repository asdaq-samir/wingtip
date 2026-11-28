import type { Tfr } from "../../lib/api/types";
import { CHART } from "../../lib/tokens";
import { instantOf } from "../../lib/format";
import { callEngine } from "../../lib/engine/engine";

// A temporary flight restriction's ink on the map, and whether it is in
// force (features/plan-map/layers/TfrGl draws them; TfrCard is its card).

/** The FAA's own TFR red, as tfr.faa.gov and every EFB draw one. */
export const TFR_RED = CHART.tfr;

/** Whether a TFR is in force now, between its own times: the engine's
 *  gonogo_tfr_when with no margin, as the phones' cards and maps ask it
 *  (the half hour either side is a pass time's, an estimate). One with no
 *  times is taken as so, and a time that does not read is no bound:
 *  Date.parse's NaN made every comparison false, so a TFR whose time did
 *  not read was drawn as not in force, the unsafe side. */
export function inForce(tfr: Tfr, now: number): boolean {
  const us = (iso: string | null | undefined) => {
    const ms = instantOf(iso);
    return ms == null ? null : ms * 1000;
  };
  return (
    callEngine("gonogo_tfr_when", { at_us: now * 1000, effective_us: us(tfr.effective), expires_us: us(tfr.expires), margin_min: 0 }) ===
    "in-force"
  );
}
