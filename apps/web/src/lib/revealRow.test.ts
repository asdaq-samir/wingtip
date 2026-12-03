// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { revealRow } from "./revealRow";

const rect = (top: number, bottom: number) =>
  ({ top, bottom, left: 0, right: 390, width: 390, height: bottom - top, x: 0, y: top }) as DOMRect;

afterEach(() => {
  document.body.innerHTML = "";
  vi.restoreAllMocks();
});

describe("a row revealed", () => {
  it("comes to the middle of what can be seen of its scroller, not of its whole box", async () => {
    // A card at its half detent on an 844-point phone: 836 tall, slid
    // 468 down, so the lower half of its scroller is below the screen's
    // foot; a pinned head of 70 over its top.
    vi.spyOn(window, "innerHeight", "get").mockReturnValue(844);
    const scroller = document.createElement("div");
    scroller.style.overflowY = "auto";
    scroller.style.scrollPaddingTop = "70px";
    const row = document.createElement("div");
    const sideways = document.createElement("div");
    sideways.style.overflowX = "auto";
    sideways.style.overflowY = "auto";
    sideways.append(row);
    scroller.append(sideways);
    document.body.append(scroller);
    scroller.getBoundingClientRect = () => rect(468, 1304);
    // Taller inside than its box, and a sideways-only container round the
    // row, as the nav log's table has, that is not.
    Object.defineProperty(scroller, "scrollHeight", { get: () => 4000 });
    Object.defineProperty(scroller, "clientHeight", { get: () => 836 });
    // The table, as tall as its rows, moved by the scroller.
    sideways.getBoundingClientRect = () => rect(100 - scroller.scrollTop, 4000 - scroller.scrollTop);
    row.getBoundingClientRect = () => rect(900 - scroller.scrollTop, 950 - scroller.scrollTop);
    scroller.scrollTop = 0;
    let top = 0;
    Object.defineProperty(scroller, "scrollTop", { get: () => top, set: (v: number) => (top = v) });
    revealRow(row);
    await vi.waitFor(() => expect(top).not.toBe(0));
    // The seen band is 538 to 844, its middle 691; the row's middle was 925.
    expect(top).toBe(234);
    const { top: rowTop, bottom } = row.getBoundingClientRect();
    expect((rowTop + bottom) / 2).toBe(691);
  });
});
