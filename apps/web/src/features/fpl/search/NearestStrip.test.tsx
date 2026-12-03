// @vitest-environment jsdom
/**
 * Nearest's strip while its fields come: the words, in a box a tile high,
 * so the answer coming in moves nothing under it (CI's run 47199479902).
 */
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, test } from "vitest";
import { NearestStrip } from "./NearestStrip";

afterEach(cleanup);

test("while the fields come, a tile's room is held, unseen, under the words", () => {
  render(<NearestStrip fields={undefined} located onOpen={() => {}} />);
  const box = screen.getByTestId("nearest-strip-fetching");
  expect(box.querySelector('[role="status"]')?.textContent).toBeTruthy();
  const held = box.querySelector('[aria-hidden="true"]')!;
  expect(held.classList).toContain("invisible");
  expect(held.querySelectorAll("button")).toHaveLength(1);
});
