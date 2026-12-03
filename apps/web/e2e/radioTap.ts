import type { Locator, Page } from "@playwright/test";
import { steady } from "./pacing";

/**
 * A control on the map or in the sheet tapped once, once it is at rest:
 * the map's buttons ride the sheet's top and the sheet moves as the plan
 * comes in, so a tap aimed while it moved landed beside it, on the map,
 * and specs tapped again until it listened. A voice control listens from
 * its first draw: the spec's recognizer is on the window before the page's
 * first script (addInitScript), and useCanListen reads it as it draws.
 */
export async function tapAtRest(control: Locator) {
  await steady(() => control.boundingBox());
  await control.click();
}

/** Comms assist's button (RadioButton), tapped once at rest. */
export const tapRadio = (page: Page) => tapAtRest(page.getByTestId("radio-button"));
