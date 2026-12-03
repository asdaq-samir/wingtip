// @vitest-environment jsdom
import { renderHook } from "@testing-library/react";
import { afterEach, expect, it } from "vitest";
import { useFocusHome } from "./focusHome";

afterEach(() => document.body.replaceChildren());

/** A popup with one button in it, marked as `home`'s. */
function popup(home: Record<string, string>) {
  const box = document.createElement("div");
  for (const [k, v] of Object.entries(home)) box.setAttribute(k, v);
  box.tabIndex = -1;
  const button = document.createElement("button");
  box.append(button);
  document.body.append(box);
  return { box, button };
}

it("gives the focus back while it is in the closing popup, on it, or nowhere", () => {
  const { result } = renderHook(() => useFocusHome());
  const { box, button } = popup(result.current.home);
  expect(result.current.stayed()).toBe(true);
  button.focus();
  expect(result.current.stayed()).toBe(true);
  box.focus();
  expect(result.current.stayed()).toBe(true);
});

it("leaves the focus where another menu, opened as this one faded, took it", () => {
  const closing = renderHook(() => useFocusHome()).result.current;
  const opened = renderHook(() => useFocusHome()).result.current;
  popup(closing.home);
  popup(opened.home).button.focus();
  expect(closing.stayed()).toBe(false);
  expect(opened.stayed()).toBe(true);
});

it("leaves the focus on a control of the page it went to", () => {
  const { result } = renderHook(() => useFocusHome());
  popup(result.current.home);
  const field = document.createElement("input");
  document.body.append(field);
  field.focus();
  expect(result.current.stayed()).toBe(false);
});
