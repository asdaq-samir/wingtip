import { test, expect } from "./test";
import { consolePage, library, openConsole, showTabs } from "./helpers";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

/**
 * Airplane mode: a list asked for with no connection says "No connection"
 * in place, never "could not be fetched" as if the server were at fault,
 * and answers by itself once the phone is back, with no Try again.
 * TanStack Query's own retries do the asking (lib/queryRetry), paused by
 * its online manager while the browser is offline and going on as it
 * comes back; the hand-built re-ask (lib/whenBack) is gone.
 */

const A_PILOT = { id: 1, email: "pilot@example.com", displayName: "A Pilot", developer: false };

test("a list asked for in airplane mode says No connection, and answers by itself once back", async ({ page, context }) => {
  await page.route("**/api/me", (route) => route.fulfill({ status: 200, contentType: "application/json", body: JSON.stringify(A_PILOT) }));
  // No connection from the first ask: the request never answered.
  let offline = true;
  await page.route("**/api/logbook", (route) =>
    offline ? route.abort("internetdisconnected") : route.fulfill({ status: 200, contentType: "application/json", body: "[]" }),
  );
  // And what is coming up, the page's other list: the stack's gateway
  // answered it for the setup's own pilot whenever it was asked before the
  // page went offline (the console warming it), so its "No connection"
  // never came on a first try (nightly, round 2). Never answered here
  // while offline, whenever it is asked; the gateway's once back.
  await page.route("**/api/paperwork", (route) => (offline ? route.abort("internetdisconnected") : route.fallback()));
  await page.goto("/app/plan");
  await showTabs(page);
  await openConsole(page);
  // The console's Account page drawn, its libraries' rows in, while still
  // online: offline before then, the page's own code still to come never
  // came and its tab was never drawn (the night of 2026-11-27, 30 s on
  // "Account"). The spec is about the lists' words offline, not the page's
  // loading.
  const console = page.getByTestId("console-sheet");
  await consolePage(console, "Account");
  await expect(console.getByTestId("library-section")).toBeVisible();
  await context.setOffline(true);

  await library(console, "Logbook");
  // Each of the page's lists says so in its own place: the logbook's
  // flights and what is coming up (/api/paperwork, asked offline too).
  for (const list of ["Flights", "Coming Up"])
    await expect(console.getByRole("group", { name: list }).getByText(/No connection\./)).toBeVisible();
  await expect(console.getByText("Your logbook could not be fetched.")).toHaveCount(0);

  // Back: asked again by itself -- a dropped query waits at most the half
  // minute between its retries (lib/queryRetry's retryDelay).
  offline = false;
  await context.setOffline(false);
  await expect(console.getByText("No flights logged yet: Add Entry logs one.")).toBeVisible({ timeout: 45_000 });
});
