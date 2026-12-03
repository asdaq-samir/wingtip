// @vitest-environment jsdom
import { act, renderHook } from "@testing-library/react";
import type * as maplibregl from "maplibre-gl";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { cardSettled, useSheetTop } from "../sheet/sheetTopSlot";
import { sameSpot, useTappedInSight } from "./cardRoom";

const pick = vi.fn(() => true);
vi.mock("../../lib/map/gl/camera", () => ({ cameraOf: () => ({ pick, tapped: vi.fn(), picking: () => false }) }));
vi.mock("../../lib/map/gl/pilotCamera", () => ({ pilotMoved: () => false }));

// A flat map, a degree a hundred pixels, whose container hears no clicks.
const map = {
  project: ([lon, lat]: [number, number]) => ({ x: lon * 100, y: -lat * 100 }),
  getContainer: () => document.createElement("div"),
} as unknown as maplibregl.Map;
const pad = { top: 0, bottom: 0, left: 0, right: 0 };
const tappedInSight = () => renderHook(() => useTappedInSight(map, { current: {} as never }, () => pad)).result.current;

describe("useTappedInSight", () => {
  beforeEach(() => {
    pick.mockClear();
    useSheetTop.setState({ up: [] });
  });

  it("leaves a tap taken by its place as the card opens to that place: the card's settle moves nothing", () => {
    const { note, take } = tappedInSight();
    note([-92, 46]);
    const tap = take();
    expect(tap?.at).toEqual([-92, 46]);
    expect(tap?.settled).toBeFalsy();
    act(() => cardSettled("place-card", true));
    expect(pick).not.toHaveBeenCalled();
  });

  // tap-in-sight.spec:146 on CI: the airports' index was read after the
  // card was up, and the place it then gave moved the map a second time.
  it("moves once for a card up before its place is known, and says so to the place that comes after", () => {
    const { note, take } = tappedInSight();
    note([-92, 46]);
    act(() => cardSettled("place-card", true));
    act(() => cardSettled("other-card", true));
    expect(pick).toHaveBeenCalledTimes(1);
    expect(take()).toMatchObject({ at: [-92, 46], settled: true });
    expect(take()).toBeNull();
  });
});

describe("sameSpot", () => {
  it("is the place within a mark's reach of the finger, and no other", () => {
    expect(sameSpot(map, [-92, 46], [-92.1, 46.1])).toBe(true);
    expect(sameSpot(map, [-92, 46], [-92.5, 46])).toBe(false);
  });
});
