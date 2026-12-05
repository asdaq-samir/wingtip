import { expect, type Locator, type Page } from "@playwright/test";

/**
 * What the browser suite's specs share: the two pages, the waits CI
 * doubles, and the drawer opened and closed the way the stock
 * components open and close it. The head of layout.spec.ts, when
 * that file held nearly every test. The route in the sheet is
 * routeHelpers'.
 */

export const PAGES = ["/app/plan", "/app/dev"] as const;

/** The seen-once keys (lib/firstRunTips: the first flight's welcome and FPL tip, the sunlight banner) marked seen, every one, in the page's
 *  storage: for page.evaluate, or page.addInitScript where a spec starts
 *  with none of the suite's saved session. */
export function noTips() {
  localStorage.setItem("wingtip.tips", JSON.stringify({ state: { seen: ["*"] }, version: 0 }));
  // The route's VFR checkpoints on, as a student has them: off by default
  // (lib/preferences), and most specs read the route through them; Comms
  // Assist on, off by default (2026-11-13), as the radio's specs need it.
  if (!localStorage.getItem("wingtip.preferences"))
    localStorage.setItem("wingtip.preferences", JSON.stringify({ state: { waypoints: true }, version: 1 }));
  if (localStorage.getItem("wingtip.commsAssist") === null) localStorage.setItem("wingtip.commsAssist", "true");
}

/** An explicit wait, doubled in CI: playwright.config.ts doubles the
 *  default waits there, and a wait written out here would otherwise
 *  stay at its local figure -- which on a runner carrying the stack,
 *  the browsers and a planner rendering tiles on four cores ran out. */
export const slow = (ms: number) => ms * (process.env.CI ? 2 : 1);

/** An element's box once the test has waited for it to be there. */
export const boxOf = async (l: Locator) => (await l.boundingBox())!;

export async function settle(page: Page) {
  // The map drawn: the chart and the overlays in view drawn, or its first
  // rest once loaded (makeMap's data-drawn, from MapLibre's own sourcedata,
  // load and idle), after the container has been measured
  // and the chart asked for -- these tests assert on structure and
  // position, not on the route's data arriving. Both pages, Plan and Dev,
  // always draw a map (MapPage); the one page without one is the page's
  // error in its place (PageError's page-error), which has nothing to wait
  // on. Not "no map host yet": the app's first frames have none, so that
  // let settle through before the map was made, and a map that never drew
  // went unseen (run 47513144335's airplane audit failed only when the
  // host came first). One assertion, which fails where a map is never
  // drawn rather than giving up after a guessed time.
  const drawn = page.locator("[data-map-host]:has([data-drawn])");
  const noMap = page.getByTestId("page-error");
  await expect(drawn.or(noMap).first()).toBeAttached({ timeout: slow(30_000) });
}

/** The panel over the map (MapPanel): a phone's sheet, else a side panel.
 *  Its `data-panel` is its own size, under a card too (a card's is on its
 *  own drawer, frontSheet): peek at rest, half or full when it is out. */
export const sideDrawer = (page: Page) => page.locator('[data-slot="map-panel"]');
/** The panel with its foot -- FPL's figures and its tab bar (Brief, Nav
 *  Log, Routes, More), the figures in flight and in a dry run: on a phone's
 *  bottom sheet the foot is a fixed bar beside the sliding popup, not in it
 *  (sheet/FootBar, SheetFoot's BesideSheet; data-foot-bar), elsewhere the
 *  panel's own foot. */
export const sheetFoot = (page: Page) => page.locator('[data-slot="map-panel"], [data-foot-bar]');
/** A card with its floating tab bar (CardTabBar): on a phone's bottom
 *  sheet the bar stands in the card's foot slot, fixed at the screen's
 *  foot beside the sliding cards (sheet/CardFoot, data-card-foot), not in
 *  the card; elsewhere in it. */
export const withFoot = (card: Locator) => card.or(card.page().locator("[data-card-foot]:not([hidden])"));
/** Where the cards open: over the side panel, or, on a touch screen as
 *  wide as an iPad on its side, in the inspector at the map's right
 *  (MapPanel, useInspector), the plan staying in the side panel. */
export const cardHost = (page: Page) => page.locator('[data-slot="map-panel"], [data-slot="map-inspector"]');
/** The sheet in front: the top card's own drawer (CardStack), else the map's. */
export const frontSheet = (page: Page) => page.locator('[data-slot="map-panel"], [data-sheet-card][data-open]').last();

/** The first row in sight: the sheet's, static over a card, at the pill too. */
export async function showTabs(page: Page) {
  // From the sheet at rest. The first row: the one search, or Nearest's field where its card is up; or the developer's places.
  await settled(sideDrawer(page));
  const first = page.getByTestId("search-airports").or(page.getByTestId("nearest-from"));
  if (!(await first.or(page.getByTestId("dev-tabs")).first().isVisible())) await grabberTo(page, "half");
}

/** The panel's head in sight: half way, with the route's box and its
 *  chips (Share, Procedures, Saved), a tab's search bar, a card. Nothing
 *  when it is out already, half or all the way up. */
export async function openPanel(page: Page) {
  const panel = sideDrawer(page);
  await panel.waitFor();
  // Once it has come to rest: on its way down to the pill it is not the capsule yet, and was taken for one out already.
  await settled(panel);
  if ((await panel.getAttribute("data-capsule")) === null) return;
  await grabberTo(page, "half");
}

const RANK = { peek: 0, half: 1, full: 2 } as const;

/** The sheet in front to a height by its grabber (a card's, the map's):
 *  the pill, half and all the way up, a step at a time by its arrow keys,
 *  as a keyboard and VoiceOver move it. Each step waited on. */
export async function grabberTo(page: Page, state: "peek" | "half" | "full") {
  const panel = frontSheet(page);
  await panel.waitFor();
  // A card in the inspector's column (a wide iPad, MapPanel) is the
  // window's height and has no grabber, as inSheet says: nothing to raise
  // or lower, where the wait on its size ran out (the night's iOS audit,
  // 2026-11-27: "card all the way up" on the 13-inch iPad on its side).
  if (await panel.evaluate((el) => !!el.closest("[data-slot=map-inspector]"))) return;
  const grabber = page.getByTestId("sidebar-trigger-button");
  const size = async () => (await panel.getAttribute("data-panel")) as keyof typeof RANK;
  for (let steps = 0; steps < 6; steps++) {
    const now = await size();
    if (now === state) break;
    // One press a step, once the sheet is at rest and the grabber holds
    // the focus: a layer opening in the panel (the console's) takes the
    // focus as it comes, and an arrow pressed just then went to it (the
    // iOS audit's iPad); and a press pressed again on a busy page, the
    // first late to land, went on past the size asked for.
    await settled(panel);
    await grabber.focus();
    await expect(grabber).toBeFocused();
    await page.keyboard.press(RANK[state] > RANK[now] ? "ArrowUp" : "ArrowDown");
    await expect.poll(size, { message: `the sheet moved from ${now} by its arrow` }).not.toBe(now);
  }
  await expect(panel).toHaveAttribute("data-panel", state);
  // And come to rest there, its layout the size's own.
  await settled(panel);
}

/** What Escape takes away, a layer a press: the menus, lists and dialogs
 *  open, the cards up and the page each is on (its first heading), a
 *  console's page, and the panel's size, which Escape lowers with no card
 *  over it (SheetDrawer). */
const escapeLayers = (page: Page) =>
  page.evaluate(() => {
    const seen = (q: string) => [...document.querySelectorAll(q)].filter((e) => e.checkVisibility()).length;
    const cards = [...document.querySelectorAll("[data-sheet-card][data-open]")].map(
      (c) => c.querySelector('[role="heading"], h1, h2')?.textContent ?? "",
    );
    const popups = seen('[role="menu"], [role="listbox"], [role="dialog"], [role="alertdialog"], [data-slot="console-page"]');
    return JSON.stringify([popups, cards, document.querySelector('[data-slot="map-panel"]')?.getAttribute("data-panel")]);
  });

/** Escape, one press a layer, until nothing with these test ids is up (in
 *  an open card, or in sight outside one): each press once the top layer
 *  hears it -- a popup just opened holding the focus, not its trigger
 *  (ConsoleLayer leaves the key to the popup there), the card on top done
 *  moving -- and each seen to take a layer away (escapeLayers), never
 *  pressed again on the chance it lands. */
export async function escapeAway(page: Page, ...testIds: string[]) {
  const up = () =>
    page.evaluate(
      (ids) =>
        ids.some((id) =>
          [...document.querySelectorAll(`[data-testid="${id}"]`)].some((el) => {
            const card = el.closest("[data-sheet-card]");
            return card ? card.hasAttribute("data-open") : el.checkVisibility();
          }),
        ),
      testIds,
    );
  // ConsoleLayer's OPEN_POPUP_TRIGGER: a menu's or a list's, open.
  const onTrigger = () =>
    page.evaluate(
      () =>
        !!document.activeElement?.matches(
          '[aria-expanded="true"]:is([aria-haspopup="menu"], [aria-haspopup="listbox"], [aria-haspopup="true"])',
        ),
    );
  for (let layer = 0; layer < 6 && (await up()); layer++) {
    await expect.poll(onTrigger, { message: "the popup open holding the focus" }).toBe(false);
    await settled(frontSheet(page));
    const before = await escapeLayers(page);
    await page.keyboard.press("Escape");
    await expect.poll(() => escapeLayers(page), { message: "a layer taken away by the Escape" }).not.toBe(before);
  }
  for (const id of testIds) await expect(page.getByTestId(id)).toHaveCount(0);
}

/** The sheet half way from the pill, as a pilot pulls it up to type: typing
 *  leaves it where it is (5db1f8b10), its results under the pill's edge. */
export async function sheetUpToType(page: Page) {
  if ((await sideDrawer(page).getAttribute("data-panel")) === "peek") await grabberTo(page, "half");
}

/** A row of the sheet's, or of a card's over it, in sight before it is
 *  tapped. Half way the sheet's body is cut off at its edge, as Apple
 *  Maps' is, and a row under that edge is reached by pulling the sheet up,
 *  not by scrolling (the owner, 2026-11-05); a click there landed on the
 *  map. A card opens half way too (6d7eba6d7), its rows under the edge
 *  alike. All the way up when it is under the edge, then scrolled to, as a
 *  pilot's finger would. */
export async function inSheet(page: Page, locator: Locator) {
  const panel = frontSheet(page);
  await locator.waitFor();
  // Measured once the card is at rest: a card opened over one at full is
  // drawn at the top and eases down to half over about 450 ms, already
  // marked half, and a row measured on the way down read as on screen and
  // was left under the edge (instrument-currency.spec, the night of
  // 2026-11-19).
  await settled(panel);
  const under = await locator.evaluate((el) => {
    const sheet = el.closest("[data-sheet-card], [data-slot=map-panel]");
    // A card in the inspector's column (a wide iPad, MapPanel) is the
    // window's height with no grabber: scrolled to, never raised (the
    // night's iOS audit, 2026-11-24: Practice's pages waited on a grabber
    // that is not there).
    if (!sheet || sheet.getAttribute("data-panel") === "full" || sheet.closest("[data-slot=map-inspector]")) return false;
    const box = sheet.getBoundingClientRect();
    // A bottom sheet's edge is the screen's foot; a top sheet's, its own;
    // either way above the route's figures pinned at its foot, and above
    // A phone's bottom sheet's foot bar beside the sheet (sheet/FootBar, FPL's
    // tabs over its figures; in flight and a dry run SheetFoot's BesideSheet).
    const foot = (
      sheet.querySelector("[data-testid=panel-foot]") ?? document.querySelector("[data-foot-bar]:not(.invisible)")
    )?.getBoundingClientRect();
    // A card's floating tab bar (CardTabBar) at that edge too, on a phone's
    // bottom sheet in the card's foot slot beside it (sheet/CardFoot), and
    // FPL's own floating bar of actions.
    const tabs = [
      ...sheet.querySelectorAll("[data-testid$=tab-bar] > *"),
      ...document.querySelectorAll("[data-card-foot]:not([hidden]) > * > *"),
    ]
      .find((b) => !b.contains(el))
      ?.getBoundingClientRect();
    const bar = sheet.querySelector("[data-testid=fpl-actions] [role=toolbar]")?.getBoundingClientRect();
    const edge = Math.min(
      box.top < 0 ? box.bottom : window.innerHeight,
      foot && foot.height > 0 ? foot.top : Infinity,
      tabs && tabs.height > 0 ? tabs.top : Infinity,
      bar && bar.height > 0 ? bar.top : Infinity,
    );
    return el.getBoundingClientRect().bottom > edge + 1;
  });
  if (under) await grabberTo(page, "full");
  await settled(panel);
  await locator.scrollIntoViewIfNeeded();
  // All the way up a card's page scrolls under its pinned head and its
  // floating tab bar: one under either is scrolled clear, to the middle, as
  // a finger would, not tapped through them.
  await locator.evaluate((el) => {
    const box = el.getBoundingClientRect();
    const hit = document.elementFromPoint(box.left + box.width / 2, box.top + Math.min(box.height / 2, 20));
    if (hit && !el.contains(hit) && hit.closest("[data-sheet-head], [data-testid$=tab-bar]")) el.scrollIntoView({ block: "center" });
  });
}

/** At rest: only its head in sight. */
export async function expectDrawerClosed(page: Page) {
  await expect(frontSheet(page)).toHaveAttribute("data-panel", "peek");
  // And come to rest there: easing down it is still the half's layout and
  // height, over what a tap next would be aimed at. The panel's own
  // easing, not what is in it: a button's easing in the body, put out of
  // sight on the way, can stay unfinished (settled).
  await expect
    .poll(() => sideDrawer(page).evaluate((el) => el.getAnimations().filter((a) => a.playState === "running").length), {
      message: "the panel's own easing run out",
    })
    .toBe(0);
}

/** Out: all the way up. */
export async function expectDrawerOpen(page: Page) {
  await expect(frontSheet(page)).toHaveAttribute("data-panel", "full");
}

/** Lowering the panel is one shape everywhere: Escape, pressed in it.
 *  The sheet on a phone, and the card elsewhere, lower on an Escape
 *  pressed inside them. The pointer off the panel first, as a finger is:
 *  left on the toggle, a tooltip could take the Escape. And the panel at
 *  rest first: an Escape pressed while it was still moving left it out,
 *  now and then, on a loaded machine. */
export async function closeSidebarWithTheStockKey(page: Page) {
  const viewport = page.viewportSize();
  if (!viewport) throw new Error("no viewport configured");
  await page.mouse.move(viewport.width - 4, viewport.height / 2);
  await settled(sideDrawer(page));
  await page.getByTestId("sidebar-trigger-button").focus();
  await page.keyboard.press("Escape");
}

/** A sheet, a card or a panel come to rest: Base UI's own marks of a
 *  popup entering or leaving (data-starting-style, data-ending-style)
 *  gone from it and from what it holds, it in sight, and no finite
 *  animation left running on or under it -- a sheet's slide, the panel's
 *  width easing in, a snap to a detent -- the same Web Animations Base UI
 *  itself waits on before it calls a popup open or closed
 *  (useAnimationsFinished). A spinner's spin is endless and left out; so
 *  is one out of sight in a tab not up (PanelTabs' data-hidden page,
 *  content-visibility: hidden) or scrolled out of sight under
 *  content-visibility: auto, which the browser stops updating. Each a
 *  web-first assertion, retried until it holds and failing with its
 *  name when it never does, rather than given up on after a few
 *  seconds as it once was. */
export async function settled(locator: Locator) {
  await expect(
    locator.locator(":scope[data-starting-style], :scope[data-ending-style], [data-starting-style], [data-ending-style]"),
  ).toHaveCount(0);
  await expect(locator).toBeInViewport();
  await expect
    .poll(
      () =>
        locator.evaluate(
          (el) =>
            el
              .getAnimations({ subtree: true })
              .filter((a) => a.playState === "running" && a.effect?.getTiming().iterations !== Infinity)
              .filter((a) => {
                const target = a.effect instanceof KeyframeEffect ? a.effect.target : null;
                return !target || target.checkVisibility({ contentVisibilityAuto: true });
              }).length,
        ),
      { message: "no finite animation running on or under it" },
    )
    .toBe(0);
}

/** The panel's box once it is out and done moving: measured 300 ms
 *  after the tap, a drawer was 29 px short of its width on a loaded
 *  runner. */
export async function openedDrawerBox(page: Page) {
  await expectDrawerOpen(page);
  await settled(sideDrawer(page));
  return sideDrawer(page).boundingBox();
}

export async function openSidebar(page: Page) {
  const sidebarTrigger = page.getByTestId("sidebar-trigger-button");
  // All the way up, the grabber's Up arrow (grabberTo).
  await grabberTo(page, "full");
  await expectDrawerOpen(page);
  await expect(sidebarTrigger).toHaveAttribute("aria-expanded", "true");
  await expect(sidebarTrigger).toBeEnabled();

  await closeSidebarWithTheStockKey(page);
  await expectDrawerClosed(page);
  await expect(sidebarTrigger).toHaveAttribute("aria-expanded", "false");
}

/** A card put away by its way back: its own close in its head, inline
 *  with its name (CardClose), which goes back one card -- no Back, at the
 *  owner's ask ("close button should behave as the back button"). */
export async function closeCard(page: Page, closeTestId: string) {
  await page.getByTestId(closeTestId).click();
}

/** A card's own close in the map's sheet, by its test id: in its head on
 *  every screen, the tabs over it static (TabBar). */
export function cardClose(page: Page, testId: string) {
  return page.getByTestId(testId);
}
