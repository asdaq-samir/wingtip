import { test, expect } from "./test";
import { noTips, openConsole, openSetup, showTabs, consolePage } from "./helpers";

// The planner's answers from recordings (e2e/recorded), not the stack's.
test.beforeEach(({ planner }) => planner.routes());

/**
 * The privacy policy, terms and support pages (public/*.html, written
 * from docs/legal by scripts/build/legal_pages.py): served
 * as plain HTML that needs no JavaScript, for App Store Connect's URLs,
 * and linked from Settings and from the sign-in dialog (Apple's Review
 * Guidelines 1.5 and 5.1.1(i)).
 */
test.beforeEach(async ({ page }) => {
  await page.addInitScript(noTips);
});

const PAGES = [
  { path: "/app/privacy.html", heading: "Privacy policy", text: /Anthropic/ },
  { path: "/app/terms.html", heading: "Terms of use", text: /Wingtip Maps is a planning aid for VFR and IFR flight\./ },
  { path: "/app/support.html", heading: "Support", text: /github\.com\/asdaq-samir\/wingtip\/issues/ },
];

test.describe("without JavaScript", () => {
  test.use({ javaScriptEnabled: false });
  for (const p of PAGES) {
    test(`${p.heading} loads`, async ({ page }) => {
      const response = await page.goto(p.path);
      expect(response?.status()).toBe(200);
      expect(response?.headers()["content-type"]).toContain("text/html");
      await expect(page.getByRole("heading", { level: 1, name: p.heading })).toBeVisible();
      await expect(page.locator("body")).toContainText(p.text);
    });
  }
});

test("the console's About links the three pages", async ({ page }) => {
  await page.goto("/app/plan");
  await openSetup(page);
  // With the app's build and its sources, since About took them from
  // under Settings.
  await consolePage(page.getByTestId("console-sheet"), "About");
  for (const [key, p] of [
    ["privacy", PAGES[0]!],
    ["terms", PAGES[1]!],
    ["support", PAGES[2]!],
  ] as const) {
    await expect(page.getByTestId(`legal-${key}`)).toHaveAttribute("href", p.path);
  }
});

test("Settings' Help & About links Privacy, Terms and Legal, and the map's credits row does not", async ({ page }) => {
  await page.goto("/app/plan");
  await openSetup(page);
  await page.getByTestId("help-row").click();
  const foot = page.getByTestId("settings-foot");
  await expect(foot.locator("button, a")).toHaveText(["Privacy", "Terms", "Legal"]);
  await expect(page.getByTestId("settings-privacy")).toHaveAttribute("href", "/app/privacy.html");
  await expect(page.getByTestId("settings-terms")).toHaveAttribute("href", "/app/terms.html");
  await expect(page.locator(".maplibregl-ctrl-attrib a", { hasText: /^(Privacy|Terms|Legal)$/ })).toHaveCount(0);
  await page.getByTestId("settings-legal").click();
  await expect(page.getByTestId("about-panel")).toBeVisible();
});

// Signed out: a signed-in session has no Sign in button to open (signin.spec.ts does the same).
test.describe("signed out", () => {
  test.use({ storageState: { cookies: [], origins: [] } });
  test("the sign-in dialog links them", async ({ page }) => {
    await page.goto("/app/plan");
    await showTabs(page);
    await openConsole(page);
    await consolePage(page.getByTestId("console-sheet"), "Account");
    await page.getByTestId("console-sheet").getByTestId("setup-page").getByRole("button", { name: "Sign In", exact: true }).click();
    const legal = page.getByRole("dialog", { name: "Sign In to Wingtip Maps" }).getByTestId("sign-in-legal");
    await expect(page.getByTestId("sign-in-accept")).toHaveText("By signing in you accept the");
    await expect(legal.getByRole("link", { name: "Terms of Use" })).toHaveAttribute("href", "/app/terms.html");
    await expect(legal.getByRole("link", { name: "Privacy Policy" })).toHaveAttribute("href", "/app/privacy.html");
    await expect(legal.getByRole("link", { name: "Support" })).toHaveAttribute("href", "/app/support.html");
  });
});
