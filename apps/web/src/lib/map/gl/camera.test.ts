import { beforeEach, describe, expect, it } from "vitest";
import type { Map as GlMap } from "maplibre-gl";
import { useOwnShip } from "../position/ownShip";
import { useTracking } from "../position/tracking";
import { byRoom, fit, follow, northUp, pick, pilotMoved, room, watchCamera } from "./camera";

type Listener = (e: { originalEvent?: unknown }) => void;

/** A map 400 by 800 with no padding, a degree a hundred pixels, that keeps
 *  the moves made of it and is moving from an animated one to its moveend. */
function fakeMap() {
  const listeners = new Map<string, Set<Listener>>();
  const calls: { name: string; options: Record<string, unknown> }[] = [];
  const state = { center: { lng: 0, lat: 0 }, moving: false };
  const fire = (type: string, e: { originalEvent?: unknown } = {}) => listeners.get(type)?.forEach((f) => f(e));
  const record = (name: string, animated: boolean) => (a: unknown, b?: unknown) => {
    calls.push({ name, options: (b ?? a ?? {}) as Record<string, unknown> });
    state.moving = animated;
  };
  const map = {
    on: (type: string, f: Listener) => listeners.set(type, (listeners.get(type) ?? new Set()).add(f)),
    getContainer: () => ({ clientWidth: 400, clientHeight: 800 }),
    getPadding: () => ({ top: 0, bottom: 0, left: 0, right: 0 }),
    getCenter: () => ({ toArray: () => [state.center.lng, state.center.lat] }),
    getZoom: () => 8,
    getBearing: () => 30,
    getTerrain: () => null,
    isMoving: () => state.moving,
    project: ([lng, lat]: [number, number]) => ({ x: 200 + (lng - state.center.lng) * 100, y: 400 - (lat - state.center.lat) * 100 }),
    easeTo: record("easeTo", true),
    flyTo: record("flyTo", true),
    jumpTo: record("jumpTo", false),
    fitBounds: record("fitBounds", true),
    setPadding: record("setPadding", false),
    resetNorthPitch: record("resetNorthPitch", true),
  } as unknown as GlMap;
  watchCamera(map);
  const end = () => {
    state.moving = false;
    fire("moveend");
  };
  return { map, calls, fire, end };
}

beforeEach(() => {
  useOwnShip.setState({ enabled: true, follow: true });
  useTracking.setState({ follow: true });
});

describe("the map's stock moves", () => {
  it("lets a pick land before a follow's next step moves the map (FL-7)", () => {
    const { map, calls, end } = fakeMap();
    pick(map, [1, 1], { zoom: 9, keeps: "track" });
    expect(useTracking.getState().follow).toBe(true);
    expect(useOwnShip.getState().follow).toBe(false);
    follow(map, [1.5, 1]);
    expect(calls.map((c) => c.name)).toEqual(["easeTo"]);
    end();
    follow(map, [2, 1]);
    expect(calls.map((c) => c.name)).toEqual(["easeTo", "easeTo"]);
  });

  it("fits at the bearing the pilot turned the map to, and lets the fit land as the compass's turn does", () => {
    const { map, calls, end } = fakeMap();
    fit(map, [
      [0, 0],
      [1, 1],
    ]);
    expect(calls[0]!.options.bearing).toBe(30);
    follow(map, [3, 0]);
    expect(calls).toHaveLength(1);
    end();
    northUp(map);
    follow(map, [3, 0]);
    expect(calls.map((c) => c.name)).toEqual(["fitBounds", "resetNorthPitch"]);
  });

  it("brings a point into sight only when it is out of the room, and a fit of one point likewise (FL-8, FL-20)", () => {
    const { map, calls } = fakeMap();
    expect(pick(map, [0.5, 0.5], { onlyIfHidden: true })).toBe(false);
    fit(map, [
      [0.5, 0.5],
      [0.5, 0.5],
    ]);
    expect(calls).toEqual([]);
    // Under where a card at half would be: moved, eased as it is on the screen.
    expect(pick(map, [0, -3.5], { onlyIfHidden: true, pad: { top: 0, bottom: 400, left: 0, right: 0 } })).toBe(true);
    expect(calls.map((c) => c.name)).toEqual(["easeTo"]);
  });

  it("flies to a point off the screen, and eases to one on it", () => {
    const { map, calls } = fakeMap();
    pick(map, [10, 0]);
    expect(calls.map((c) => c.name)).toEqual(["flyTo"]);
  });

  it("follows with one linear ease, and moves a point kept in place by its own move", () => {
    const { map, calls } = fakeMap();
    follow(map, [1, 0]);
    expect(calls[0]!.options).toMatchObject({ center: [1, 0], duration: 250 });
    expect((calls[0]!.options.easing as (t: number) => number)(0.3)).toBe(0.3);
    const tracked = fakeMap();
    follow(tracked.map, [5, 5], { keep: "place" });
    follow(tracked.map, [5.5, 5], { keep: "place" });
    expect(tracked.calls.map((c) => c.options.center)).toEqual([[0.5, 0]]);
  });

  it("ends every follow at the pilot's drag, not at a pinch, and hears the hand on any move", () => {
    const { fire } = fakeMap();
    fire("movestart", { originalEvent: {} });
    expect(pilotMoved()).toBe(true);
    expect(useOwnShip.getState().follow).toBe(true);
    fire("dragstart", { originalEvent: {} });
    expect(useOwnShip.getState().follow).toBe(false);
    expect(useTracking.getState().follow).toBe(false);
  });
});

describe("the sheet's room", () => {
  it("is taken by moves marked as the room's, eased or not, which the map's middle leaves (lib/map/mapCentre)", () => {
    const marks: object[] = [];
    const map = {
      getContainer: () => ({ clientWidth: 400, clientHeight: 800 }),
      unproject: () => ({ lng: 0, lat: 0 }),
      easeTo: (_: unknown, mark: object) => marks.push(mark),
      jumpTo: (_: unknown, mark: object) => marks.push(mark),
    } as unknown as GlMap;
    const pad = { top: 0, bottom: 400, left: 0, right: 0 };
    room(map, pad, { duration: 300, easing: (t) => t });
    room(map, pad, null);
    expect(marks.map(byRoom)).toEqual([true, true]);
    expect(byRoom({ originalEvent: {} })).toBe(false);
  });
});
