import { expect, type Locator, type Page } from "@playwright/test";
import { openPanel, sideDrawer, slow } from "./helpers";

/* The dry run's side of the suite: the side view's card it starts from,
 * and its start. helpers re-exports them, as the specs import them there. */

/** The side view, a card over FPL, with the altitude's wheel in its
 *  corner: opened at rest from the Profile's button at the altitude pill's
 *  end (ProfilePillButton; the owner, 2026-11-20). */
export async function openProfile(page: Page) {
  await openPanel(page);
  const card = page.getByTestId("profile-card");
  if (!(await card.isVisible()))
    await sideDrawer(page)
      .getByTestId("route-profile")
      .click({ timeout: slow(60_000) });
  await expect(card).toBeVisible();
  return card;
}

/** The side view's card put away: its close, kept for a keyboard and a
 *  screen reader (CardClose), as the nav log's is. */
export async function closeProfile(page: Page) {
  await page.getByTestId("profile-close").focus();
  await page.keyboard.press("Enter");
  // Kept between its openings, closed (CardLayer's `open`).
  await expect(page.getByTestId("profile-card")).toBeHidden();
}

/** A dry run started from its button, and Ready to fly's prompt, which
 *  comes once a route when the device lacks something for the flight
 *  (features/readyToFly), passed with Fly Anyway as a pilot may: the
 *  suite's device never has the route's charts kept or the briefing
 *  fresh. Started again on the same route, there is no prompt. Which of
 *  the two follows the start is the app's own word before it, Dry run's
 *  data-ready-check (readyCheck), never whichever shows first: the
 *  own-ship arrow could come before the prompt, which then stood over the
 *  run's Play (emergency:44 and dry-run:210 on desktop, run 47283988713). */
export async function pressDryRunStart(page: Page, start: Locator) {
  // Dimmed until every leg of the nav log is in (useDryRun's `ready`): a
  // nav log that never came failed here in the expect's time with its own
  // words, where the click waited out the test, twice (the desktop
  // emergency spec's 2 x 120 s in run 45152106014).
  await expect(start, "Dry run is enabled once every leg of the nav log is in").toBeEnabled();
  await expect(start, "Ready to fly has decided what a start meets").toHaveAttribute("data-ready-check", /^(ask|clear)$/);
  const asks = (await start.getAttribute("data-ready-check")) === "ask";
  await start.click();
  if (asks) {
    const prompt = page.getByTestId("ready-prompt");
    await prompt.getByTestId("ready-fly-anyway").click();
    await expect(prompt).toHaveCount(0);
  }
  await expect(page.locator('[data-own-ship="on"]').first()).toBeVisible();
}
