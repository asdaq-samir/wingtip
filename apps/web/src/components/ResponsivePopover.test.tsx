// @vitest-environment jsdom
import { describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen } from "@testing-library/react";
import { ResponsivePopover, ResponsivePopoverTrigger } from "./ResponsivePopover";

// A phone's width: the trigger is the plain button that opens a card.
vi.mock("../hooks/use-mobile", () => ({ useIsMobile: () => true }));

describe("ResponsivePopoverTrigger on a phone", () => {
  // An open popup is found by aria-haspopup and aria-expanded, as Base
  // UI's is.
  it("says it opens a dialog, and that the dialog is open", () => {
    render(
      <ResponsivePopover>
        <ResponsivePopoverTrigger asChild>
          <button type="button">Departure</button>
        </ResponsivePopoverTrigger>
      </ResponsivePopover>,
    );
    const button = screen.getByRole("button", { name: "Departure" });
    expect(button.getAttribute("aria-haspopup")).toBe("dialog");
    expect(button.getAttribute("aria-expanded")).toBe("false");
    fireEvent.click(button);
    expect(button.matches("[aria-haspopup][aria-expanded=true]")).toBe(true);
  });
});
