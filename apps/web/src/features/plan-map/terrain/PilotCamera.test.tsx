// @vitest-environment jsdom
import { render } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { usePastFlight, type ReplayPoint } from "../../../lib/replay/clock";
import { M_PER_FT } from "../../../lib/geo";
import PilotCamera from "./PilotCamera";

// A map that answers what the pilot's view asks of it, counting its moves.
const map = vi.hoisted(() => {
  const el = document.createElement("div");
  return {
    getContainer: () => el,
    getLayer: () => true,
    addLayer: vi.fn(),
    removeLayer: vi.fn(),
    setPaintProperty: vi.fn(),
    getMaxZoom: () => 12,
    setMaxZoom: vi.fn(),
    getBearing: () => 0,
    ground: 0,
    queryTerrainElevation(): number {
      return this.ground;
    },
    on: vi.fn(),
    off: vi.fn(),
    calculateCameraOptionsFromCameraLngLatAltRotation: () => ({}),
    jumpTo: vi.fn(),
    style: {},
  };
});
vi.mock("../../../lib/map/gl/glLayer", () => ({ useGlMap: () => ({ map }), slotId: (s: string) => `slot:${s}` }));

const point = (t: number): ReplayPoint => ({ t, lat: 42, lon: -88, alt_ft: 3500, track_deg: 90 }) as unknown as ReplayPoint;

afterEach(() => {
  vi.useRealTimers();
  map.ground = 0;
  map.jumpTo.mockClear();
  // The frame spy off, so the next test's fake frames are the ones asked.
  vi.restoreAllMocks();
  usePastFlight.setState({ points: [], at: null });
});

describe("PilotCamera", () => {
  it("moves the camera as the run's clock moves, and asks for no frame while it stands still", () => {
    vi.useFakeTimers({ toFake: ["requestAnimationFrame", "cancelAnimationFrame"] });
    usePastFlight.setState({ points: [point(0), point(60)], at: 0 });
    const raf = vi.spyOn(window, "requestAnimationFrame");
    render(<PilotCamera />);
    vi.advanceTimersToNextFrame();
    expect(map.jumpTo).toHaveBeenCalledTimes(1);
    // Paused: no frame asked, none drawn.
    const asked = raf.mock.calls.length;
    vi.advanceTimersToNextFrame();
    vi.advanceTimersToNextFrame();
    expect(raf.mock.calls.length).toBe(asked);
    expect(map.jumpTo).toHaveBeenCalledTimes(1);
    // The clock moves: one frame, one move.
    usePastFlight.setState({ at: 30 });
    vi.advanceTimersToNextFrame();
    expect(map.jumpTo).toHaveBeenCalledTimes(2);
  });

  it("stands again over the ground once its tiles come in, the run held still", () => {
    vi.useFakeTimers({ toFake: ["requestAnimationFrame", "cancelAnimationFrame"] });
    // Held on the runway at C81 (788 ft), no height of its own.
    usePastFlight.setState({ points: [{ ...point(0), alt_ft: null }, point(60)], at: 0 });
    render(<PilotCamera />);
    vi.advanceTimersToNextFrame();
    const el = map.getContainer();
    expect(el.dataset.pilotAltFt).toBe("50");
    const onData = map.on.mock.calls.find(([name]) => name === "sourcedata")![1] as (e: { sourceId: string }) => void;
    // Another source's tile, or the ground's with no new height: no move.
    onData({ sourceId: "chart" });
    onData({ sourceId: "terrain-dem" });
    vi.advanceTimersToNextFrame();
    expect(map.jumpTo).toHaveBeenCalledTimes(1);
    // The field's ground in: the camera 15 m over it.
    map.ground = 788 * M_PER_FT;
    onData({ sourceId: "terrain-dem" });
    vi.advanceTimersToNextFrame();
    expect(map.jumpTo).toHaveBeenCalledTimes(2);
    expect(el.dataset.pilotAltFt).toBe("850");
  });
});
