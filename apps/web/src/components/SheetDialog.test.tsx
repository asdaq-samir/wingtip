// @vitest-environment jsdom
/**
 * A box opened is drawn as soon as its chunk is in, by a store update, with
 * no Suspense boundary to wait on: a boundary's retry gives way to any other
 * work, and behind a dry run's update every frame Ready to fly's prompt,
 * opened at the start, was drawn 18 s late over the run's Close
 * (dry-run.spec:30, CI run 47245756296).
 */
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, test } from "vitest";
import SheetDialog from "./SheetDialog";

afterEach(cleanup);

describe("SheetDialog", () => {
  test("draws a box opened, with no Suspense boundary over it", async () => {
    render(<SheetDialog open onOpenChange={() => {}} title="Ready to fly" testId="box" />);
    expect(await screen.findByTestId("box")).toBeTruthy();
  });

  test("draws nothing while it has never been opened", () => {
    const { container } = render(<SheetDialog open={false} onOpenChange={() => {}} title="Ready to fly" testId="box" />);
    expect(container.innerHTML).toBe("");
  });
});
