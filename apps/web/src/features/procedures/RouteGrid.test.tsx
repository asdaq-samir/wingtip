// @vitest-environment jsdom
/**
 * FPL's plain rows give way to the drag list once its chunk is in, but
 * never under a press: the swap drew a new button under a finger already
 * down on the old one, the release landed elsewhere, and the tap was lost
 * (the night's iOS audit on WebKit, the Departure's "Now" pressed as the
 * chunk came in: its picker never opened).
 */
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, expect, test, vi } from "vitest";
import type { RouteGridProps } from "./RouteGridList";

let letIn: () => void = () => {};
const chunk = new Promise<void>((resolve) => (letIn = resolve));
vi.mock("./RouteGridList", async () => {
  await chunk;
  return { default: ({ items }: RouteGridProps) => <div data-testid="drag-list">{items.map((i) => i.node)}</div> };
});

afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

test("the drag list waits for a press on the rows to end", async () => {
  vi.useFakeTimers();
  const { RouteGrid } = await import("./RouteGrid");
  render(<RouteGrid items={[{ id: "C81", label: "C81", node: <button data-testid="now">Now</button> }]} />);
  const now = screen.getByTestId("now");
  // The press begins, which asks for the chunk; it comes in while the
  // finger is still down.
  fireEvent.pointerDown(now);
  await act(async () => {
    letIn();
    await vi.dynamicImportSettled();
    await vi.runAllTimersAsync();
  });
  expect(screen.queryByTestId("drag-list")).toBeNull();
  expect(now.isConnected).toBe(true);
  // Let go: the list is drawn once the press's click has run.
  fireEvent.pointerUp(now);
  await act(() => vi.runAllTimersAsync());
  expect(screen.getByTestId("drag-list")).toBeTruthy();
});
