// @vitest-environment jsdom
/**
 * FPL's route list is drawn once, as React Aria's GridList with its drag
 * and drop from its first render: no plain rows swapped for it later, so a
 * control a pilot has pressed is the same element once the list is in and
 * after (the swap lost the Departure's "Now" under a finger, the night's
 * iOS audit on WebKit).
 */
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, test } from "vitest";
import { PointGrip, RouteGrid } from "./RouteGrid";

afterEach(cleanup);

const items = [
  // React Aria asks a drag button of every row of a draggable list.
  {
    id: "C81",
    label: "C81",
    point: 0,
    node: (
      <>
        <PointGrip ident="C81" />
        <button data-testid="now">Now</button>
      </>
    ),
  },
  {
    id: "hold",
    label: "Hold",
    node: (
      <>
        <PointGrip ident="HOLD" />
        Hold
      </>
    ),
  },
  { id: "KDLH", label: "KDLH", point: 1, node: <PointGrip ident="KDLH" /> },
];

test("the list is React Aria's GridList, its points draggable, from its first draw", async () => {
  const { rerender } = render(<RouteGrid items={items} onMove={() => {}} />);
  const now = await screen.findByTestId("now");
  expect(screen.getByRole("grid", { name: "The route" })).toBeTruthy();
  const rows = screen.getAllByRole("row");
  // React Aria's own drag on every row (a row with no point is turned
  // down at its drag start, RouteGridList's fixedDrag), only the points'
  // its places.
  expect(rows.map((row) => row.hasAttribute("data-allows-dragging"))).toEqual([true, true, true]);
  expect(rows.map((row) => row.dataset.point)).toEqual(["0", undefined, "1"]);
  rerender(<RouteGrid items={items} onMove={() => {}} />);
  expect(screen.getByTestId("now")).toBe(now);
});
