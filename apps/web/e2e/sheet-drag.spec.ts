import { test, expect, type Locator, type Page } from "./test";
import { firstRow, frontSheet, grabberTo, openBrief, panelTabs, settle, settled, sideDrawer } from "./helpers";
import { hold } from "./pacing";
import { fields } from "./fixtures/plannerFields";
// The planner's answers from recordings (e2e/recorded), not the stack's: C81 to KDLH's plan and Brief, the nearest airports, the KDLH card.
test.beforeEach(async ({ planner }) => {
  await planner.briefed();
  await planner.nearest();
  await fields(planner, "KDLH");
});

// About motion: the page's transitions and animations as a pilot sees them (test.ts).
test.use({ motion: true });

/**
 * The map's panel is Base UI's stock Drawer on a phone (MapPanel): a
 * finger on its grabber or its head takes it up and down; on a list in its
 * body a drag down takes it down once the list is back at its start, and
 * while the list is scrolled, it scrolls instead (the Drawer's own
 * arbitration, as an iOS sheet's scrolling content hands its drag on).
 */
test.use({ hasTouch: true });

/** A finger down on `at` and `dy` down the screen (up, negative), a
 *  frame a move, as a finger's moves come: slowly enough that the sheet
 *  comes to rest where it was let go, past half way to the next height
 *  rather than thrown there. */
async function fingerDrag(page: Page, at: { x: number; y: number }, dy: number, heldMs = 0) {
  const cdp = await page.context().newCDPSession(page);
  const touch = (type: "touchStart" | "touchMove" | "touchEnd" | "touchCancel", p?: { x: number; y: number }) =>
    cdp.send("Input.dispatchTouchEvent", { type, touchPoints: p ? [{ ...p, id: 1 }] : [] });
  await touch("touchStart", at);
  for (let i = 1; i <= 20; i++) {
    await touch("touchMove", { x: at.x, y: at.y + (dy * i) / 20 });
    await hold(page, 16);
  }
  // A finger held still sends no moves: what it was doing before it
  // stopped is not how it lets go.
  if (heldMs) await hold(page, heldMs);
  await touch("touchEnd");
  await cdp.detach();
}

/** Once `scroller` has stopped: no scroll for 300 ms, a few seconds at
 *  most. A finger put down while the last drag's fling still ran is sent
 *  passive -- Chromium's, every event of it cancelable false -- and the
 *  stock Drawer can claim no drag it cannot cancel, so the list took it
 *  and the sheet stayed full (sheet-drag on CI's runner, PR #591; 3 of 5
 *  on a copy of CI's stack at four CPUs, each red drag's events all
 *  cancelable false, each green one's all true). */
async function scrollStill(scroller: Locator) {
  await scroller.evaluate(
    (el) =>
      new Promise<void>((done) => {
        let timer = window.setTimeout(finish, 300);
        const moved = () => {
          window.clearTimeout(timer);
          timer = window.setTimeout(finish, 300);
        };
        const cap = window.setTimeout(finish, 5000);
        el.addEventListener("scroll", moved);
        function finish() {
          window.clearTimeout(timer);
          window.clearTimeout(cap);
          el.removeEventListener("scroll", moved);
          done();
        }
      }),
  );
}

/** The grabber's middle, where a finger takes the sheet. */
async function onGrabber(page: Page) {
  await settled(sideDrawer(page));
  const box = (await page.getByTestId("sidebar-trigger-button").boundingBox())!;
  return { x: box.x + box.width / 2, y: box.y + box.height / 2 };
}

test("the panel follows a finger from its grabber out to the top, and down from its content's start", async ({ page }) => {
  test.skip(page.viewportSize()!.width >= 660, "a phone's sheet");
  // On an iPhone SE's screen (375 x 667), so the Brief's Preflight has room
  // to scroll past the drag whatever the day's weather adds to it: at 844
  // tall it was about 230 past the screen on CI and less on the Mac, and
  // the check below failed there (the night of 2026-11-19).
  await page.setViewportSize({ width: 375, height: 667 });
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  // The Brief's pages, half way as it opens: its tabs' bar and a page.
  await openBrief(page);
  const panel = sideDrawer(page);
  // The Brief is a card, the stock Drawer's nested drawer over the sheet
  // (CardStack): its own size is its drawer's, the sheet's under it.
  const brief = frontSheet(page);
  await expect(brief).toHaveAttribute("data-panel", "half");
  const middleOf = async (locator: Locator) => {
    const box = (await locator.boundingBox())!;
    return { x: box.x + box.width / 2, y: box.y + Math.min(box.height / 2, 120) };
  };

  // Up from half by the grabber: the sheet comes all the way out. (A drag
  // up on a list in the body scrolls the list, the stock Drawer's rule.)
  await fingerDrag(page, await onGrabber(page), -400);
  await expect(brief).toHaveAttribute("data-panel", "full");
  await expect(panel.getByTestId("brief-glance")).toBeVisible();
  await expect(panelTabs(page)).toHaveCount(0);

  // A page of the Brief's, long enough to scroll: Preflight, by its card.
  await panel.getByTestId("brief-glance-preflight").click();
  await expect(page.getByTestId("brief-scroller")).toBeVisible();
  // The card's own drawer scrolls it (CardStack's data-sheet-scroll, the
  // one scroller a card has), not the page's box.
  const tab = page
    .locator("[data-sheet-scroll]")
    .filter({ has: page.getByTestId("brief-scroller") })
    .last();
  const middle = () => middleOf(tab);

  // Scrolled down, a drag down scrolls it back rather than taking the
  // sheet down: scrolled further than the drag's 120, by 200, which the
  // Brief's decluttered Preflight (its rows folded, 2026-11-16) has room
  // for -- about 230 past the screen at 390 x 844 -- where 300 it no
  // longer has.
  await expect.poll(() => tab.evaluate((el) => el.scrollHeight > el.clientHeight + 200)).toBe(true);
  await tab.evaluate((el) => {
    el.scrollTop = 200;
  });
  await fingerDrag(page, await middle(), 120);
  await expect(brief).toHaveAttribute("data-panel", "full");

  // At its start, a drag down takes the sheet down, half way: once the
  // drag before has stopped scrolling it.
  await scrollStill(tab);
  await tab.evaluate((el) => {
    el.scrollTop = 0;
  });
  await scrollStill(tab);
  await fingerDrag(page, await middle(), 400);
  await expect(brief).toHaveAttribute("data-panel", "half");

  // And a mouse on the body leaves the sheet where it is: a drag across
  // it selects its words.
  await grabberTo(page, "full");
  const at = await middle();
  await page.mouse.move(at.x, at.y);
  await page.mouse.down();
  await page.mouse.move(at.x, at.y - 200, { steps: 10 });
  await page.mouse.up();
  await expect(brief).toHaveAttribute("data-panel", "full");
});

test("a drag held still before it is let go sets the sheet down where it is, not on past it", async ({ page }) => {
  test.skip(page.viewportSize()!.width >= 660, "a phone's sheet");
  await page.goto("/app/plan");
  await settle(page);
  await grabberTo(page, "half");
  const panel = sideDrawer(page);
  // Down 110 from half, nearer half than the pill, held and let go: half
  // again. Its moves alone, let go at once, would have thrown it to the
  // pill (the engine's SPEED_WINDOW).
  const box = (await firstRow(page).boundingBox())!;
  await fingerDrag(page, { x: box.x + box.width / 2, y: box.y + box.height / 2 }, 110, 600);
  await expect(panel).toHaveAttribute("data-panel", "half");
});

test("a flick goes on the way it was thrown: up from the pill, down from all the way up", async ({ page }) => {
  test.skip(page.viewportSize()!.width >= 660, "a phone's sheet");
  // The stock Drawer reads the throw itself (no one-size rule of our own
  // since the owner's 2026-11-10 "let them be as is for stock ones").
  await page.goto("/app/plan");
  await settle(page);
  const panel = sideDrawer(page);
  await expect(panel).toHaveAttribute("data-panel", "peek");
  // A finger's flick on the first row (the one search's): two moves as fast
  // as they can be sent, let go at once.
  const flick = async (dy: number) => {
    await settled(panel);
    const box = (await firstRow(page).boundingBox())!;
    const at = { x: box.x + box.width / 2, y: box.y + box.height / 2 };
    const cdp = await page.context().newCDPSession(page);
    // Each event stamped a frame (16 ms) after the last, the times the
    // Drawer reads the throw's speed from, whatever the time it takes to
    // send one: on a loaded runner the release came 90 ms after the last
    // move, which the Drawer rightly reads as a finger held still and let
    // go -- not a flick -- and the sheet stayed where it was (CI, shard 9
    // of run 44566705876; and here under a 6x CPU throttle, 3 runs of 4,
    // on main's build as on this one).
    const start = Date.now() / 1000;
    let frame = 0;
    const touch = (type: "touchStart" | "touchMove" | "touchEnd" | "touchCancel", p?: { x: number; y: number }) =>
      cdp.send("Input.dispatchTouchEvent", { type, touchPoints: p ? [{ ...p, id: 1 }] : [], timestamp: start + 0.016 * frame++ });
    await touch("touchStart", at);
    for (let i = 1; i <= 2; i++) await touch("touchMove", { x: at.x, y: at.y + (dy * i) / 2 });
    await touch("touchEnd");
    await cdp.detach();
  };
  await flick(-210);
  await expect(panel).not.toHaveAttribute("data-panel", "peek");
  await grabberTo(page, "full");
  await flick(320);
  await expect(panel).not.toHaveAttribute("data-panel", "full");
});

/** How much of the screen the sheet at rest covers, from its foot: the
 *  Drawer's own snap point (a fixed "4.25rem" at the pill), measured. */
async function shown(page: Page) {
  await settled(sideDrawer(page));
  const box = (await sideDrawer(page).boundingBox())!;
  return Math.round(page.viewportSize()!.height - box.y);
}

/** The first row's middle, where a finger takes the sheet. */
async function onTabs(page: Page) {
  await settled(sideDrawer(page));
  const box = (await firstRow(page).boundingBox())!;
  return { x: box.x + box.width / 2, y: box.y + box.height / 2 };
}

test("a drag from half down past the pill lands on the pill: not closed, not back at half, and the pill its own height", async ({
  page,
}) => {
  test.skip(page.viewportSize()!.width >= 660, "a phone's sheet");
  await page.goto("/app/plan");
  await settle(page);
  const panel = sideDrawer(page);
  await expect(panel).toHaveAttribute("data-panel", "peek");
  const pill = await shown(page);
  await grabberTo(page, "half");
  // Down past the pill to the screen's foot: the pill, where the stock
  // sheet's refused close once took it back up to half (the drag probe,
  // 2026-11-04).
  const at = await onTabs(page);
  await fingerDrag(page, at, page.viewportSize()!.height - at.y - 4);
  await expect(panel).toHaveAttribute("data-panel", "peek");
  await expect(panel).toBeVisible();
  // The pill at rest the same height as before: a half's head once taken
  // for it put in a 236-point pill the sheet stopped at, then dropped from.
  await expect.poll(async () => Math.abs((await shown(page)) - pill)).toBeLessThanOrEqual(2);
});

test("a touch on the sheet that does not move leaves it where it is", async ({ page }) => {
  test.skip(page.viewportSize()!.width >= 660, "a phone's sheet");
  // A touch once took the stock sheet all the way up (the owner,
  // 2026-11-04). On the figures, not a tab, which a tap would pick.
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await settle(page);
  const panel = sideDrawer(page);
  await expect(panel).toHaveAttribute("data-panel", "peek");
  await settled(panel);
  const before = (await panel.boundingBox())!.y;
  const cdp = await page.context().newCDPSession(page);
  const at = { x: 20, y: before + 30, id: 1 };
  await cdp.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [at] });
  await hold(page, 150);
  expect(Math.abs((await panel.boundingBox())!.y - before)).toBeLessThanOrEqual(1);
  await cdp.send("Input.dispatchTouchEvent", { type: "touchCancel", touchPoints: [] });
  await cdp.detach();
});

// An airport's card dragged from half past its pill once faded out, dropped
// off the screen's foot, then faded in again at the pill (2026-11-14). A
// swipe down from half now closes every card, its close as its ✕'s (the
// owner, 2026-11-26; rules.md's card rule, "A swipe down from half closes
// a card"): it goes on down from where it was let go and never comes back.
// By a pointer's drag, which both engines take (card-once.spec's swipes).
test.describe("by a pointer's drag", () => {
  test.use({ hasTouch: false });
  test("an airport's card dragged down past its pill closes as its ✕ does, on down from where it was let go, never back", async ({
    page,
  }) => {
    test.skip(page.viewportSize()!.width >= 660, "a phone's cards");
    await page.goto("/app/plan?place=KDLH");
    await settle(page);
    const card = page.locator("[data-sheet-card]").filter({ has: page.getByTestId("place-card") });
    await expect(card).toHaveAttribute("data-panel", "half");
    await settled(card);
    const box = (await card.getByTestId("sidebar-trigger-button").boundingBox())!;
    const x = box.x + box.width / 2;
    await page.mouse.move(x, box.y + 6);
    await page.mouse.down();
    // 500 down, past the pill and the screen's foot, as the 2026-11-14 drag went.
    await page.mouse.move(x, box.y + 6 + 500, { steps: 16 });
    const at = (await card.boundingBox())!.y;
    // Its top each frame from the let-go, as painted, while it is there.
    const going = page.evaluate(
      () =>
        new Promise<number[]>((done) => {
          const out: number[] = [];
          const end = performance.now() + 700;
          const step = () => {
            const c = [...document.querySelectorAll("[data-sheet-card]")].find((e) => e.querySelector("[data-testid=place-card]"));
            if (c) out.push(c.getBoundingClientRect().top);
            if (performance.now() < end) requestAnimationFrame(step);
            else done(out);
          };
          requestAnimationFrame(step);
        }),
    );
    await page.mouse.up();
    const tops = await going;
    tops.forEach((top, i) => expect(top, `frame ${i}: never back up over where it was let go`).toBeGreaterThanOrEqual(at - 1));
    await expect(page.getByTestId("place-card")).toHaveCount(0);
    await expect(page).not.toHaveURL(/[?&]place=/);
  });
});
