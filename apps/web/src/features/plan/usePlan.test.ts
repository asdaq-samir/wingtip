// @vitest-environment jsdom
/**
 * The network never runs here -- `api` is replaced with a mock, and the
 * page's own query client (with its one rule for which failures are
 * said) is used as it is. What each test proves is which query the page
 * reads a state from and whether a failure reaches the pilot as a system
 * problem (lib/problems), not that the real planner agrees.
 */
import { act, cleanup, renderHook, waitFor } from "@testing-library/react";
import { QueryClientProvider } from "@tanstack/react-query";
import { createElement, type ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import type { NavLogMessage } from "../../lib/api/types";
import { useSystemProblems } from "../../lib/problems";
import { queryClient } from "../../lib/queryClient";
import { keptStore } from "../../lib/storage";
import type { PlanParams } from "./planQuery";
import { usePlan } from "./usePlan";
import { courseFixture } from "../../test/courseFixture";
import { params, signedIn } from "./usePlan.fixtures";

vi.mock("../../lib/api/client", async (importOriginal) => ({
  ...(await importOriginal<typeof import("../../lib/api/client")>()),
  api: {
    course: vi.fn(),
    checkpoints: vi.fn(),
    navlog: vi.fn(),
    briefing: vi.fn(),
    localFlight: vi.fn(),
    saveCheckpointNote: vi.fn(),
    checkpointNotes: vi.fn(),
    me: vi.fn(),
    // The chart's cycle (chartCycle): unanswered but where a test sets it.
    chart: vi.fn(),
  },
}));

const { api, ApiError } = await import("../../lib/api/client");

const wrapper = ({ children }: { children: ReactNode }) => createElement(QueryClientProvider, { client: queryClient }, children);

beforeEach(() => {
  vi.mocked(api.course).mockResolvedValue(courseFixture());
  vi.mocked(api.briefing).mockReturnValue(new Promise(() => {})); // never answers; not what these tests are about
  vi.mocked(api.checkpoints).mockReturnValue(new Promise(() => {}));
  vi.mocked(api.me).mockResolvedValue(null);
  // The chart answers at once, as it does (about a millisecond): the course
  // waits on its cycle.
  vi.mocked(api.chart).mockResolvedValue({ chart_cycle: "09-03-2026" } as never);
  vi.mocked(api.checkpointNotes).mockResolvedValue({ departure_ident: "C81", checkpoints: [] });
});

afterEach(() => {
  // Each test's hook unmounted before the next (no vitest globals, so
  // Testing Library does not do it itself): one left mounted re-rendered
  // after the file's jsdom had gone, "window is not defined" (CI, 0a7aa8ee).
  cleanup();
  queryClient.clear();
  // The chart kept from a test's answer is not the next test's first visit's.
  keptStore("wingtip.chart", null).setState({ value: null });
  vi.clearAllMocks();
  vi.useRealTimers();
});

describe("checkpoint notes", () => {
  const key = "43.00000,-89.00000";

  test("a note typed shows at once, saved to the planner", async () => {
    vi.mocked(api.saveCheckpointNote).mockResolvedValue(undefined as never);
    const { result } = renderHook(() => usePlan(params), { wrapper });

    // Written into the notes' own cache (an optimistic update), which the
    // query hands on at its next notification.
    await act(() => result.current.saveDescription(43, -89, "the water tower"));
    await waitFor(() => expect(result.current.descriptions[key]).toEqual({ text: "the water tower" }));
    expect(api.saveCheckpointNote).toHaveBeenCalledTimes(1);
  });

  test("a failed first save leaves nothing kept", async () => {
    vi.mocked(api.saveCheckpointNote).mockRejectedValue(new ApiError("planner down", 502));
    const { result } = renderHook(() => usePlan(params), { wrapper });

    // The failure reaches the caller (the note's field says it), not
    // swallowed: then nothing is kept.
    await act(async () => {
      await expect(result.current.saveDescription(43, -89, "lost?")).rejects.toThrow("planner down");
    });
    expect(result.current.descriptions[key]).toBeUndefined();
  });

  test("an earlier save that fails does not undo a later one that saved", async () => {
    let failFirst!: (e: Error) => void;
    vi.mocked(api.saveCheckpointNote)
      .mockImplementationOnce(
        () =>
          new Promise((_, reject) => {
            failFirst = reject;
          }),
      )
      .mockResolvedValueOnce(undefined as never);
    const { result } = renderHook(() => usePlan(params), { wrapper });

    let first!: Promise<unknown>;
    act(() => {
      first = result.current.saveDescription(43, -89, "A").catch(() => {});
    });
    await act(() => result.current.saveDescription(43, -89, "B"));
    await act(async () => {
      failFirst(new ApiError("timed out", 504));
      await first;
    });

    await waitFor(() => expect(result.current.descriptions[key]).toEqual({ text: "B" }));
  });

  test("changing the altitude keeps the notes", async () => {
    vi.mocked(api.saveCheckpointNote).mockResolvedValue(undefined as never);
    const { result, rerender } = renderHook((p: PlanParams) => usePlan(p), { wrapper, initialProps: params });
    await act(() => result.current.saveDescription(43, -89, "the river bend"));
    await waitFor(() => expect(result.current.descriptions[key]?.text).toBe("the river bend"));

    rerender({ ...params, altitudeFt: "5500" });

    expect(result.current.descriptions[key]?.text).toBe("the river bend");
  });

  test("signed in, the notes kept for the route show, the pilot's own among them", async () => {
    vi.mocked(api.me).mockResolvedValue(signedIn);
    vi.mocked(api.checkpointNotes).mockResolvedValue({
      departure_ident: "C81",
      checkpoints: [
        { lat: 43, lon: -89, id: "cp1", name: null, category: "town", along_track_nm: 12, hop_key: "h", saved: "the water tower" },
        { lat: 44, lon: -90, id: "cp2", name: null, category: "lake", along_track_nm: 30, hop_key: "h", saved: null },
      ],
    });
    const { result } = renderHook(() => usePlan(params), { wrapper });

    await waitFor(() => expect(result.current.descriptions[key]).toEqual({ text: "the water tower" }));
    expect(result.current.descriptions["44.00000,-90.00000"]).toBeUndefined();
  });

  test("after Log out the last pilot's notes are gone", async () => {
    vi.mocked(api.me).mockResolvedValue(signedIn);
    vi.mocked(api.saveCheckpointNote).mockResolvedValue(undefined as never);
    const { result } = renderHook(() => usePlan(params), { wrapper });
    await waitFor(() => expect(queryClient.getQueryData(["pilot"])).toBeTruthy());
    await act(() => result.current.saveDescription(43, -89, "mine alone"));
    await waitFor(() => expect(result.current.descriptions[key]?.text).toBe("mine alone"));

    act(() => queryClient.setQueryData(["pilot"], null)); // what Log out does

    await waitFor(() => expect(result.current.descriptions[key]).toBeUndefined());
  });
});

describe("with Checkpoints off", () => {
  // Finding checkpoints is the pilot's to ask for once the route is drawn
  // (the owner, 2026-11-18): until then no request finds any.
  test("nothing asks the planner for them: not the checkpoints, the nav log's, or their notes", async () => {
    vi.mocked(api.me).mockResolvedValue(signedIn);
    vi.mocked(api.navlog).mockImplementation(async function* () {
      yield* await new Promise<never[]>(() => {});
    });
    const { checkpoints: _on, ...off } = params;
    renderHook(() => usePlan(off), { wrapper });
    await waitFor(() => expect(queryClient.getQueryData(["pilot"])).toBeTruthy());
    await waitFor(() => expect(api.navlog).toHaveBeenCalled());
    await new Promise((done) => setTimeout(done, 100));
    expect(api.checkpoints).not.toHaveBeenCalled();
    expect(api.checkpointNotes).not.toHaveBeenCalled();
    expect(vi.mocked(api.navlog).mock.calls.every((call) => call[9] === false)).toBe(true);
  });
});

describe("the briefing", () => {
  const briefingFixture = { metars: {}, weather_unavailable: [], vfr_not_recommended: [] } as never;

  test("with no course to brief, it is waiting, not loading for ever", async () => {
    vi.mocked(api.course).mockRejectedValue(new ApiError("planner service unreachable", 502));
    const { result } = renderHook(() => usePlan(params), { wrapper });

    // Said as a system problem, the line by the map's buttons.
    await waitFor(() =>
      expect(useSystemProblems.getState().problems).toContainEqual(expect.objectContaining({ title: "planner service unreachable" })),
    );
    expect(result.current.briefing).toEqual({ state: "waiting" });
    expect(api.briefing).not.toHaveBeenCalled();
  });

  test("a place the planner does not know is the route box's, on its pill, not a system problem", async () => {
    // The FPL audit's A2 (2026-11-08): KZZZ's 404 was the map's line.
    vi.mocked(api.course).mockRejectedValue(new ApiError("No airport goes by 'KZZZ'.", 404));
    const { result } = renderHook(() => usePlan(params), { wrapper });

    await waitFor(() => expect(result.current.unknownPlace).toEqual({ ident: "KZZZ", outside: false }));
    expect(useSystemProblems.getState().problems.filter((p) => p.title.includes("KZZZ"))).toEqual([]);
    expect(result.current.briefing).toEqual({ state: "waiting" });
  });

  test("a field abroad is the route box's too, said to be outside the US charts", async () => {
    // KORD-KIGN was planned to Indagen, Papua New Guinea (2026-11-17); a
    // real field abroad is now the planner's 404 in its own words.
    vi.mocked(api.course).mockRejectedValue(new ApiError("'AYID' is outside the US charts: Indagen Airport, PG.", 404));
    const { result } = renderHook(() => usePlan(params), { wrapper });

    await waitFor(() => expect(result.current.unknownPlace).toEqual({ ident: "AYID", outside: true }));
    expect(useSystemProblems.getState().problems.filter((p) => p.title.includes("AYID"))).toEqual([]);
  });

  test("a refresh that fails keeps the last briefing up, and says the refresh failed", async () => {
    vi.mocked(api.briefing).mockReset();
    vi.mocked(api.briefing)
      .mockResolvedValueOnce(briefingFixture)
      .mockRejectedValue(new ApiError("aviationweather.gov did not answer", 502));
    const { result } = renderHook(() => usePlan(params), { wrapper });
    await waitFor(() => expect(result.current.briefing.state).toBe("ready"));

    await act(() => queryClient.refetchQueries({ queryKey: ["briefing"] }));

    await waitFor(() =>
      expect(result.current.briefing).toMatchObject({
        state: "ready",
        data: briefingFixture,
        refreshError: "aviationweather.gov did not answer",
      }),
    );
  });

  test("a first fetch that fails is failed, with the planner's reason", async () => {
    vi.mocked(api.briefing).mockReset();
    vi.mocked(api.briefing).mockRejectedValue(new ApiError("aviationweather.gov did not answer", 502));
    const { result } = renderHook(() => usePlan(params), { wrapper });

    await waitFor(() => expect(result.current.briefing).toEqual({ state: "failed", detail: "aviationweather.gov did not answer" }));
  });
});

describe("the route as entered", () => {
  // A nav log that never answers: the checkpoints' one still waiting on
  // the chart, as a new route's does.
  async function* waiting(): AsyncGenerator<never> {
    yield* await new Promise<never[]>(() => {});
  }
  const asEntered = () => vi.mocked(api.navlog).mock.calls.filter((call) => call[9] === false);

  test("is asked for at once where the course says the chart is still to be read", async () => {
    vi.mocked(api.navlog).mockImplementation(waiting);
    renderHook(() => usePlan(params), { wrapper });
    // Well inside the 0.6 s it waited before.
    await waitFor(() => expect(asEntered()).toHaveLength(1), { timeout: 400 });
  });

  test("is said to be the log on screen until the checkpoints' own comes (Save waits for that)", async () => {
    // A leg of the route as entered, and the checkpoints' log still on the chart.
    async function* oneLeg(): AsyncGenerator<NavLogMessage> {
      yield { type: "leg", to: "KDLH" } as NavLogMessage;
      yield* await new Promise<never[]>(() => {});
    }
    vi.mocked(api.navlog).mockImplementation((...args: Parameters<typeof api.navlog>) => (args[9] === false ? oneLeg() : waiting()));
    const { result } = renderHook(() => usePlan(params), { wrapper });
    await waitFor(() => expect(result.current.pointToPoint).toBe(true));
    expect(result.current.legs).toHaveLength(1);
  });

  // Neither the chart read already, nor KZZZ (the course's 404), nor a
  // course still on its way: the route as entered was asked 0.6 s on in the
  // last two all the same (sweep run 47180544264); the course decides.
  test.each([
    ["the course has not answered yet", () => vi.mocked(api.course).mockReturnValue(new Promise(() => {}))],
    ["the course says the chart is read", () => vi.mocked(api.course).mockResolvedValue({ ...courseFixture(), checkpoints_ready: true })],
    ["the planner does not know a place", () => vi.mocked(api.course).mockRejectedValue(new ApiError("No airport goes by 'KZZZ'.", 404))],
  ])("is not asked for where %s", async (_, course) => {
    course();
    vi.mocked(api.navlog).mockImplementation(waiting);
    vi.useFakeTimers({ shouldAdvanceTime: true });
    renderHook(() => usePlan(params), { wrapper });
    await waitFor(() => expect(api.navlog).toHaveBeenCalled());
    await act(() => vi.advanceTimersByTimeAsync(2000));
    expect(asEntered()).toHaveLength(0);
  });

  test("is asked for a moment on where the course failed for another reason", async () => {
    vi.mocked(api.course).mockRejectedValue(new ApiError("the course could not be drawn", 422));
    vi.mocked(api.navlog).mockImplementation(waiting);
    renderHook(() => usePlan(params), { wrapper });
    await waitFor(() => expect(asEntered()).toHaveLength(1), { timeout: 1500 });
  });
});

describe("an altitude asked for", () => {
  // The planner's whole log at an altitude, and one that never answers.
  async function* whole(feet: number): AsyncGenerator<NavLogMessage> {
    yield {
      type: "altitude",
      flown: "custom",
      altitude_ft: feet,
      options: [],
      aircraft: { name: "Cessna 172" },
    } as unknown as NavLogMessage;
    yield { type: "leg", to: "KDLH", altitude_ft: feet } as NavLogMessage;
    yield { type: "done", totals: { distance_nm: 323.4 } } as NavLogMessage;
  }
  async function* waiting(): AsyncGenerator<never> {
    yield* await new Promise<never[]>(() => {});
  }

  test("keeps the log before it on the page, with nothing said to wait on, till its own is in", async () => {
    vi.mocked(api.course).mockResolvedValue({ ...courseFixture(), checkpoints_ready: true });
    vi.mocked(api.navlog).mockImplementation((...args: Parameters<typeof api.navlog>) => (args[2] === "6500" ? waiting() : whole(4500)));
    const { result, rerender } = renderHook((plan: PlanParams) => usePlan(plan), {
      wrapper,
      initialProps: { ...params, altitudeFt: "4500" },
    });
    await waitFor(() => expect(result.current.totals).not.toBeNull());
    rerender({ ...params, altitudeFt: "6500" });
    await waitFor(() => expect(vi.mocked(api.navlog).mock.calls.some((call) => call[2] === "6500")).toBe(true));
    expect(result.current.replanning).toBe(true);
    expect(result.current.legs.map((leg) => leg.altitude_ft)).toEqual([4500]);
    // No "Planning altitudes…" over it (the checkpoints never answer here).
    expect(result.current.navStage).toBeNull();
    expect(result.current.stage).not.toBe("navlog");
  });

  test("as a runway is picked into the wind, keeps the log before it too, said to be planned again", async () => {
    // The departure's runway (runways, arg 17) and the destination's
    // pattern (patterns, arg 18) as ProceduresRoute writes them.
    vi.mocked(api.course).mockResolvedValue({ ...courseFixture(), checkpoints_ready: true });
    vi.mocked(api.navlog).mockImplementation((...args: Parameters<typeof api.navlog>) => (args[17] || args[18] ? waiting() : whole(4500)));
    const { result, rerender } = renderHook((plan: PlanParams) => usePlan(plan), { wrapper, initialProps: params });
    await waitFor(() => expect(result.current.totals).not.toBeNull());
    rerender({ ...params, runways: "C81:9", patterns: "KDLH:27" });
    await waitFor(() => expect(vi.mocked(api.navlog).mock.calls.some((call) => call[17] === "C81:9")).toBe(true));
    expect(result.current.totals).not.toBeNull();
    expect(result.current.legs).toHaveLength(1);
    expect(result.current.replanning).toBe(true);
  });

  test("as the fuel in the tanks is set, keeps the legs before it, for the gauges to be walked from at once", async () => {
    vi.mocked(api.course).mockResolvedValue({ ...courseFixture(), checkpoints_ready: true });
    // The tanks are arg 21, as an address's `tanks` gives them.
    vi.mocked(api.navlog).mockImplementation((...args: Parameters<typeof api.navlog>) => (args[21] ? waiting() : whole(4500)));
    const { result, rerender } = renderHook((plan: PlanParams) => usePlan(plan), { wrapper, initialProps: params });
    await waitFor(() => expect(result.current.totals).not.toBeNull());
    rerender({ ...params, tanks: "C81:30" });
    await waitFor(() => expect(vi.mocked(api.navlog).mock.calls.some((call) => call[21] === "C81:30")).toBe(true));
    expect(result.current.legs).toHaveLength(1);
    expect(result.current.replanning).toBe(true);
  });

  test("on another route, is not held over it", async () => {
    vi.mocked(api.course).mockResolvedValue({ ...courseFixture(), checkpoints_ready: true });
    vi.mocked(api.navlog).mockImplementation((...args: Parameters<typeof api.navlog>) => (args[1] === "KMSP" ? waiting() : whole(4500)));
    const { result, rerender } = renderHook((plan: PlanParams) => usePlan(plan), { wrapper, initialProps: params });
    await waitFor(() => expect(result.current.totals).not.toBeNull());
    rerender({ ...params, dest: "KMSP", altitudeFt: "6500" });
    await waitFor(() => expect(result.current.legs).toEqual([]));
    expect(result.current.replanning).toBe(false);
  });
});

describe("the chart cycle", () => {
  test("the course and checkpoints are asked once, in the chart's cycle, as the tiles are", async () => {
    vi.mocked(api.chart).mockResolvedValue({ ...courseFixture(), chart_cycle: "11-27-2026" } as never);
    renderHook(() => usePlan(params), { wrapper });

    await waitFor(() => expect(api.course).toHaveBeenCalledWith("C81", "KDLH", [], expect.anything(), "11-27-2026"));
    await waitFor(() => expect(api.checkpoints).toHaveBeenCalledWith("C81", "KDLH", [], expect.anything(), false, "11-27-2026"));
    expect(api.course).toHaveBeenCalledTimes(1); // not first without it (a first visit, none kept)
    expect(api.checkpoints).toHaveBeenCalledTimes(1);
  });

  test("a chart that does not answer holds the course a second at most", async () => {
    vi.mocked(api.chart).mockReturnValue(new Promise(() => {}));
    renderHook(() => usePlan(params), { wrapper });

    await waitFor(() => expect(api.course).toHaveBeenCalledWith("C81", "KDLH", [], expect.anything(), undefined), { timeout: 2000 });
  });
});

describe("a local flight", () => {
  test("is not asked again as the page mounts again; Load asks again", async () => {
    vi.mocked(api.localFlight).mockResolvedValue({ ete_min: 60 } as never);
    const local = { ...params, dest: "C81" };
    renderHook(() => usePlan(local), { wrapper }).unmount();
    await waitFor(() => expect(api.localFlight).toHaveBeenCalledTimes(1));
    const { rerender } = renderHook((p) => usePlan(p), { wrapper, initialProps: local });
    await act(async () => {});
    expect(api.localFlight).toHaveBeenCalledTimes(1);
    rerender({ ...local, load: 1 });
    await waitFor(() => expect(api.localFlight).toHaveBeenCalledTimes(2));
  });
});
