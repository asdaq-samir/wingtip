// @vitest-environment jsdom
import { describe, expect, it, vi } from "vitest";

type Added = {
  id?: string;
  type?: string;
  title: string;
  timeout?: number;
  actionProps?: { children: string; onClick: () => void };
  positionerProps?: { anchor: Element };
};
const calls: string[] = [];
const added: Added[] = [];
const manager = (name: string) => ({
  add: (options: Added) => {
    added.push(options);
    calls.push(`${name}${options.type ?? "toast"} ${options.title}`);
    return options.id ?? `id-${added.length}`;
  },
  close: (id?: string) => {
    calls.push(`${name}close ${id}`);
  },
});
vi.mock("./toastManager", () => ({ toastManager: manager(""), anchoredManager: manager("by its control: ") }));

describe("lib/toast", () => {
  it("gives an Undo its action, which does the undoing and takes the toast down", async () => {
    const { toast, UNDO_MS } = await import("./toast");
    const undo = vi.fn();
    const id = toast.undo("KMSN Removed", undo);
    const shown = added.at(-1)!;
    expect(id).toBe(`id-${added.length}`);
    expect(shown).toMatchObject({ type: "undo", title: "KMSN Removed", timeout: UNDO_MS });
    expect(shown.actionProps?.children).toBe("Undo");
    shown.actionProps!.onClick();
    expect(undo).toHaveBeenCalledTimes(1);
    expect(calls.at(-1)).toBe(`close ${id}`);
  });

  it("puts a confirmation by the control just used, and in the stack where there is none", async () => {
    const { toast } = await import("./toast");
    const save = document.createElement("button");
    document.body.append(save);
    save.getBoundingClientRect = () => ({
      left: 100,
      top: 300,
      width: 80,
      height: 40,
      right: 180,
      bottom: 340,
      x: 100,
      y: 300,
      toJSON: () => ({}),
    });
    save.focus();
    toast.done("Flight Saved");
    expect(calls.at(-1)).toBe("by its control: success Flight Saved");
    expect(added.at(-1)!.positionerProps?.anchor).toBe(save);

    save.blur();
    toast.done("Flight Saved");
    expect(calls.at(-1)).toBe("success Flight Saved");
  });
});
