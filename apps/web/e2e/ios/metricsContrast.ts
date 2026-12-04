import AxeBuilder from "@axe-core/playwright";
import type { Page } from "@playwright/test";

/** P15: every visible word at WCAG's contrast (4.5:1, 3:1 for large type)
 *  against what is behind it, in whichever scheme the page is in, as
 *  axe-core's own `color-contrast` rule reads it (stock, not our maths).
 *
 *  Axe's two outcomes, and why only one fails: a violation is a pair of
 *  colours it resolved to an opaque background and found short, so it
 *  fails, as strictly as the hand-written check did for solid surfaces.
 *  "Incomplete" is axe saying it could not resolve a background at all --
 *  text over translucent glass, the map's tiles, a gradient or an image
 *  (bgImage, bgGradient, bgOverlap, ...) -- where no single colour exists
 *  to measure, so a number would be a guess. Those are not failed: the
 *  old check skipped the same backgrounds, and failing on a guess would
 *  make the audit flaky over a moving map. Axe's own exceptions (disabled
 *  controls, screen-reader-only text, hidden text) apply as WCAG has them. */
export async function contrastFindings(page: Page, scope = "body"): Promise<string[]> {
  const results = await new AxeBuilder({ page })
    .include(scope)
    .exclude(".maplibregl-canvas-container")
    .withRules(["color-contrast"])
    .analyze();
  return results.violations.flatMap((v) =>
    v.nodes.map((n) => {
      const data = (n.any[0]?.data ?? {}) as { contrastRatio?: number; expectedContrastRatio?: string };
      return `${n.target.join(" ")}: ${data.contrastRatio ?? "?"} (need ${data.expectedContrastRatio ?? "?"})`;
    }),
  );
}
