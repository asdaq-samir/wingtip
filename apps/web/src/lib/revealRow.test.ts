// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { revealRow } from "./revealRow";

afterEach(() => {
  document.body.innerHTML = "";
  vi.restoreAllMocks();
});

const frame = () => new Promise((resolve) => requestAnimationFrame(resolve));

/** A row in a card, and what is moving in the card. */
function rowInCard(animations: Partial<Animation>[]) {
  const card = document.createElement("div");
  card.setAttribute("data-sheet-card", "");
  const row = document.createElement("div");
  card.append(row);
  document.body.append(card);
  const asked = vi.fn((_options?: GetAnimationsOptions) => animations as Animation[]);
  Object.defineProperty(card, "getAnimations", { value: asked });
  const scrolled = vi.fn();
  row.scrollIntoView = scrolled;
  return { row, asked, scrolled };
}

const running = (finished: Promise<unknown>, iterations = 1) =>
  ({ playState: "running", finished, effect: { getTiming: () => ({ iterations }) } }) as unknown as Partial<Animation>;

describe("a row revealed", () => {
  it("waits for what is moving in its card, then is brought into sight the browser's way, clear of the detent", async () => {
    let done!: () => void;
    const sliding = new Promise<void>((resolve) => (done = resolve));
    const spinner = running(new Promise(() => {}), Infinity);
    const { row, asked, scrolled } = rowInCard([running(sliding), spinner]);
    revealRow(row);
    await frame();
    expect(asked).toHaveBeenCalledWith({ subtree: true });
    await Promise.resolve();
    expect(scrolled).not.toHaveBeenCalled();
    // The slide ends; the spinner, which never will, is not waited for.
    done();
    await vi.waitFor(() => expect(scrolled).toHaveBeenCalledWith({ block: "nearest" }));
    expect(row.style.scrollMarginBottom).toBe("calc(var(--sheet-offset, 0px) + 3rem)");
  });

  it("is left alone once called off, and after a cancelled animation still comes", async () => {
    const cancelled = Promise.reject(new Error("cancelled"));
    cancelled.catch(() => {});
    const { row, scrolled } = rowInCard([running(cancelled)]);
    revealRow(row)();
    await frame();
    await Promise.resolve();
    expect(scrolled).not.toHaveBeenCalled();
    revealRow(row);
    await vi.waitFor(() => expect(scrolled).toHaveBeenCalledTimes(1));
  });
});
