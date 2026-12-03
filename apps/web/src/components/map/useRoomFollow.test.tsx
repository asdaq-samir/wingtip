// @vitest-environment jsdom
import { act, render } from "@testing-library/react";
import { useLayoutEffect, type RefObject } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { setMapInsets, useMapInsets, type MapInsets } from "../../lib/mapChrome";
import { useRoomFollow } from "./useRoomFollow";

// A desktop's side panel out, then put away: the pill told first with the
// panel's old height (the commit the size changes in), then measured.
const out: MapInsets = { top: 0, bottom: 0, left: 464, out: true, up: false };
const pillUnmeasured: MapInsets = { top: 792, bottom: 0, left: 0, out: false, up: false };
const pill: MapInsets = { top: 108, bottom: 0, left: 0, out: false, up: false };

const map = { name: "map" };
const move = vi.fn();
const givenRef: RefObject<MapInsets | null> = { current: null };
const insetsRef: RefObject<MapInsets> = { current: out };

/** GlMapShell's part: the room kept as it changes, followed once there is a map. */
function Shell({ map: m }: { map: typeof map | null }) {
  useRoomFollow(m, insetsRef, givenRef, move);
  return null;
}
/** MapPanel's part: its insets told in a layout effect, in the commit that changes them. */
function Panel({ room }: { room: MapInsets }) {
  useLayoutEffect(() => setMapInsets(room), [room]);
  return null;
}
/** makeMap's take: the map padded for the room as it loads. */
const load = () => (givenRef.current = insetsRef.current);

describe("useRoomFollow", () => {
  beforeEach(() => {
    move.mockClear();
    givenRef.current = null;
    insetsRef.current = out;
    useMapInsets.setState(out, true);
  });

  // route-fit.spec:45 on CI: the map loaded in the frame the pill was first
  // measured, its state and the panel's measure in one commit, and the
  // map kept the room it loaded with, own ship at the window's foot.
  it("moves the map for a room told in the commit the map comes in", () => {
    const page = render(
      <>
        <Panel room={out} />
        <Shell map={null} />
      </>,
    );
    act(() =>
      page.rerender(
        <>
          <Panel room={pillUnmeasured} />
          <Shell map={null} />
        </>,
      ),
    );
    expect(move).not.toHaveBeenCalled();
    load();
    act(() =>
      page.rerender(
        <>
          <Panel room={pill} />
          <Shell map={map} />
        </>,
      ),
    );
    expect(move).toHaveBeenCalledTimes(1);
    expect(move).toHaveBeenCalledWith(map, pillUnmeasured, pill);
    expect(insetsRef.current).toEqual(pill);
  });

  it("moves nothing for the room the map loaded with, and each change after from the room before", () => {
    const page = render(<Shell map={null} />);
    load();
    act(() => page.rerender(<Shell map={map} />));
    expect(move).not.toHaveBeenCalled();
    act(() => setMapInsets(pill));
    expect(move).toHaveBeenCalledWith(map, out, pill);
    act(() => setMapInsets({ ...pill, card: true }));
    // The same padding: nothing to move, the room kept for the next change.
    expect(move).toHaveBeenCalledTimes(1);
    act(() => setMapInsets(out));
    expect(move).toHaveBeenLastCalledWith(map, { ...pill, card: true }, out);
  });
});
