import { test, expect, type Page } from "./test";
import { DEVELOPER, openLinkFor, signInByEmail } from "./emailSignIn";
import {
  closeConsole,
  library,
  noTips,
  openConsole,
  openAccount,
  roleMenu,
  showTabs,
  sideDrawer,
  consolePage,
  consoleSheet,
} from "./helpers";
import { watchFor } from "./pacing";

/**
 * Signing in and out on the running stack, from a browser with no
 * session: the planner opens on the map, with sign-in one tap away in
 * the pilot console, a pilot's emailed link lands on the planner and a
 * developer's in dev mode, and either console signs out. Nothing here
 * is mocked -- the link is read from the local inbox (emailSignIn.ts).
 */
test.use({ storageState: { cookies: [], origins: [] } });
test.beforeEach(async ({ page }) => {
  await page.addInitScript(noTips);
});

/** Dev mode, Developer in the console's role menu: the console and the
 *  menu opened first. Present or absent, it is looked for there. The menu
 *  is drawn for whoever is signed in or may use dev mode (AccountGroup), so
 *  the caller says which it is: signed out here is no menu at all. */
async function devSwitchInSettings(page: Page, { signedIn }: { signedIn: boolean }) {
  return (await roleMenu(page, { menu: signedIn })).developer;
}

/** One pilot per test and project, the same on every run: a fresh
 *  address each time added a pilot row to the local database on every
 *  run, 76 of them in a day. Per project, so the phone's and the
 *  desktop's runs never read each other's link. */
const pilotAddress = (test: string, project: string) => `pilot-${test}-${project}@example.com`;

test("signed out, the planner opens on the map, and the sign-in is in the pilot console", { tag: ["@smoke", "@e2e"] }, async ({ page }) => {
  // The console used to come down by itself for anyone signed out,
  // over the map a pilot came to look at. It opens when asked.
  await page.goto("/app/plan");
  await showTabs(page);
  await expect(page.getByTestId("account-button")).toBeVisible();
  await watchFor(page, 500); // a moment for a console that was coming down by itself
  await expect(consoleSheet(page)).toHaveCount(0);
  await expect(await devSwitchInSettings(page, { signedIn: false })).toHaveCount(0);
  await closeConsole(page);

  await showTabs(page);
  await openConsole(page);
  await expect(consoleSheet(page).getByRole("button", { name: "Sign In", exact: true })).toBeVisible();
});

test("signed out, Personal says once what signing in keeps, its minimums need none, and the dialog offers only the providers registered", async ({
  page,
}) => {
  await page.goto("/app/plan");
  await showTabs(page);
  await openConsole(page);
  const sheet = consoleSheet(page);
  await consolePage(sheet, "Account");
  // Signed out: Sign In, the head's large line, said once, no line saying
  // so (the owner's "no need to show Not Signed in"; "just say sign in
  // once", 2026-11-13).
  await expect(sheet.getByTestId("setup-page").getByRole("button", { name: "Sign In", exact: true })).toHaveCount(1);
  // The minimums are kept on the device: no sign-in for them; the
  // account's Flights and Logbook wait for one (Airplanes opens, for the
  // checklists inside it).
  // Greyed with no word of their own: the head's one Sign In says it, in
  // the name's place, no "You" over it (the owner, 2026-11-13).
  await expect(sheet.getByTestId("library-section").getByRole("button", { name: /^Flights/ })).toBeDisabled();
  await expect(sheet.getByTestId("library-section")).not.toContainText("Sign In to Use");
  await expect(sheet.getByTestId("setup-pill-account")).not.toContainText("You");
  await library(sheet, "Minimums");
  await expect(sheet.getByTestId("minimum-ceilingFt")).toBeVisible();
  await sheet.getByRole("button", { name: "Back to You", exact: true }).click();
  // Signed out: Sign in at the Account's heading, no line saying so (the
  // owner's "no need to show Not Signed in").
  await expect(sheet.getByTestId("setup-page").getByRole("button", { name: "Sign In", exact: true })).toBeVisible();
  // This stack registers neither Google nor Apple: their buttons opened a blank 401.
  await sheet.getByTestId("setup-page").getByRole("button", { name: "Sign In", exact: true }).click();
  const dialog = page.getByRole("dialog", { name: "Sign In to Wingtip Maps" });
  await expect(dialog.getByLabel("Email Address")).toBeVisible();
  await expect(dialog.getByRole("link", { name: /Continue with/ })).toHaveCount(0);
  // An address that can't be one is said under the field, not in the
  // browser's bubble (the owner's Q3, 2026-11-21), and goes as it is typed.
  await dialog.getByLabel("Email Address").fill("pilot@");
  await dialog.getByRole("button", { name: "Send Link" }).click();
  await expect(dialog.getByTestId("sign-in-error")).toHaveText("Enter an email address like you@example.com.");
  await expect(dialog.getByLabel("Email Address")).toHaveAttribute("aria-invalid", "true");
  await dialog.getByLabel("Email Address").fill("pilot@example.com");
  await expect(dialog.getByTestId("sign-in-error")).toHaveCount(0);
  await page.keyboard.press("Escape");

  // Where Google is registered, Google alone.
  await page.route("**/api/auth/capabilities", (route) =>
    route.fulfill({ status: 200, contentType: "application/json", body: JSON.stringify({ access: "SIGN_IN", providers: ["google"] }) }),
  );
  await page.reload();
  await showTabs(page);
  await openConsole(page);
  await consoleSheet(page).getByTestId("setup-page").getByRole("button", { name: "Sign In", exact: true }).click();
  await expect(dialog.getByRole("link", { name: "Continue with Google" })).toBeVisible();
  await expect(dialog.getByRole("link", { name: "Continue with Apple" })).toHaveCount(0);
});

test("signed out, the dev page sends you to the planner", async ({ page }) => {
  await page.goto("/app/dev");
  await page.waitForURL(/\/app\/plan/);
  await showTabs(page);
  await expect(page.getByTestId("account-button")).toBeVisible();
  await expect(await devSwitchInSettings(page, { signedIn: false })).toHaveCount(0);
  await closeConsole(page);
});

test("the emailed link opens the app's own sign-in dialog, over the planner, naming its account, and a spent link says so", async ({
  page,
}, testInfo) => {
  // It used to open a bare server page with one button. The button
  // stays -- a mail scanner fetching the link must not spend it -- but
  // it is the app's dialog now, and the token never leaves the fragment.
  const address = pilotAddress("link", testInfo.project.name);
  await page.goto("/app/plan");
  const link = await openLinkFor(page, address);
  // The dialog, over the planner; and the token in the fragment or
  // nowhere, never in the query string, which the server would see.
  // (The fragment itself goes as soon as the planner writes the route
  // into the address, which is why it is not looked for here: the
  // dialog has the token by then, and checking the address for it was
  // a race the test lost once the page got quicker.)
  await expect(page.getByRole("dialog").getByRole("button", { name: "Sign In", exact: true })).toBeVisible();
  // It names the account the link signs in to, masked, before it is used.
  await expect(page.getByRole("dialog")).toContainText(`${address[0]}•••${address.slice(address.indexOf("@"))}`);
  // The planner under it, its one search there.
  await expect(page.getByTestId("search-airports")).toBeVisible();
  expect(new URL(page.url()).search).not.toContain("signin");

  await page.getByRole("dialog").getByRole("button", { name: "Sign In", exact: true }).click();
  await page.waitForURL((url) => url.pathname === "/app/plan" && url.hash === "");
  await showTabs(page);
  await openConsole(page);
  await openAccount(page);
  // Who is signed in, the role menu's title.
  await consoleSheet(page).getByTestId("role-menu").click();
  await expect(page.getByTestId("pilot-address")).toHaveText(address);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("menu")).toHaveCount(0);

  // Spent: said before anything is pressed, and nothing to press.
  await page.goto(link);
  await expect(page.getByRole("dialog").getByRole("alert")).toContainText("expired or was already used");
  await expect(page.getByRole("dialog").getByRole("button", { name: "Sign In", exact: true })).toBeDisabled();
});

test("a pilot's link lands on the planner, with no dev switch, and the pilot console logs out", async ({ page }, testInfo) => {
  const address = pilotAddress("landing", testInfo.project.name);
  await page.goto("/app/plan");
  await signInByEmail(page, address);

  await page.waitForURL((url) => url.pathname.startsWith("/app/plan"));
  // The planner as a fresh load opens, the one search alone.
  await expect(sideDrawer(page).getByTestId("search-airports")).toBeVisible();
  await watchFor(page, 500); // a moment for a console that was coming down by itself
  await expect(consoleSheet(page)).toHaveCount(0);
  await expect(await devSwitchInSettings(page, { signedIn: true })).toHaveCount(0);
  await closeConsole(page);

  await showTabs(page);
  await openConsole(page);
  // Who is signed in beside the role, whose menu ends in Sign out.
  await openAccount(page);
  // Who is signed in, the role menu's title.
  await consoleSheet(page).getByTestId("role-menu").click();
  await expect(page.getByTestId("pilot-address")).toHaveText(address);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("menu")).toHaveCount(0);
  await consoleSheet(page).getByTestId("role-menu").click();
  await page.getByRole("menuitem", { name: "Sign Out" }).click();
  await expect(consoleSheet(page).getByRole("button", { name: "Sign In", exact: true })).toBeVisible();
  await expect(consoleSheet(page).getByTestId("role-menu")).toHaveCount(0);
  await page.reload();
  await expect(consoleSheet(page)).toHaveCount(0);
  await showTabs(page);
  await openConsole(page);
  await expect(consoleSheet(page).getByRole("button", { name: "Sign In", exact: true })).toBeVisible();
});

test("a developer's link lands in dev mode, and the dev console logs out to the planner", async ({ page }, testInfo) => {
  // One address, so one project: two asking for its link at once would
  // each read whichever came in first. The phone's, since that is where
  // the switch and the console are squeezed hardest.
  test.skip(testInfo.project.name !== "mobile", "the developer's link is read by one project");
  await page.goto("/app/plan");
  await signInByEmail(page, DEVELOPER);

  await page.waitForURL((url) => url.pathname.startsWith("/app/dev"));
  await expect(await devSwitchInSettings(page, { signedIn: true })).toHaveAttribute("aria-checked", "true");
  await page.keyboard.press("Escape");
  // Gone, not just closing: a tap on the trigger while the menu animates
  // out is the closing menu's tap outside as well, and the menu opens and
  // is dismissed at once -- every time on CI's runners, never here.
  await expect(page.getByRole("menu")).toHaveCount(0);
  await openAccount(page);
  // Who is signed in, the role menu's title.
  await consoleSheet(page).getByTestId("role-menu").click();
  await expect(page.getByTestId("pilot-address")).toHaveText(DEVELOPER);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("menu")).toHaveCount(0);
  await consoleSheet(page).getByTestId("role-menu").click();
  await page.getByRole("menuitem", { name: "Sign Out" }).click();

  await page.waitForURL((url) => url.pathname.startsWith("/app/plan"));
  // The planner drawn, not the training page's bar on its way out: its
  // title was tapped as it went.
  await expect(page.getByRole("button", { name: /^Train/ })).toHaveCount(0);
  await showTabs(page);
  await expect(page.getByTestId("account-button")).toBeVisible();
  await expect(consoleSheet(page)).toHaveCount(0);
  await expect(await devSwitchInSettings(page, { signedIn: false })).toHaveCount(0);
  await closeConsole(page);
});
