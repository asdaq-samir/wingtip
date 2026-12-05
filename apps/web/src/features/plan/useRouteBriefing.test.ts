// @vitest-environment jsdom
/**
 * Whether the briefing usePlan shows is the flight's own (useRouteBriefing's
 * `final`): asked with the nav log's ETE and legs, not with the course
 * alone. The Go / No-Go reads nothing clear till it is (verdictInput). The
 * planner is a mock; the page's own query client is used as it is.
 */
import { cleanup, renderHook, waitFor } from "@testing-library/react";
import { QueryClientProvider } from "@tanstack/react-query";
import { createElement, type ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import type { NavLogMessage } from "../../lib/api/types";
import { queryClient } from "../../lib/queryClient";
import { usePlan } from "./usePlan";
import { courseFixture } from "../../test/courseFixture";
import { params } from "./usePlan.fixtures";

vi.mock("../../lib/api/client", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../../lib/api/client")>();
  const names = ["course", "checkpoints", "navlog", "briefing", "localFlight", "checkpointNotes", "me", "chart"] as const;
  return { ...actual, api: Object.fromEntries(names.map((name) => [name, vi.fn()])) };
});

const { api, ApiError } = await import("../../lib/api/client");
const briefingFixture = { metars: {}, weather_unavailable: [], vfr_not_recommended: [] } as never;

beforeEach(() => {
  // A route the chart has read, its checkpoints still to come, nobody signed in.
  vi.mocked(api.chart).mockResolvedValue({ chart_cycle: "09-03-2026" } as never);
  vi.mocked(api.course).mockResolvedValue({ ...courseFixture(), checkpoints_ready: true });
  vi.mocked(api.checkpoints).mockReturnValue(new Promise(() => {}));
  vi.mocked(api.checkpointNotes).mockResolvedValue({ departure_ident: "C81", checkpoints: [] });
  vi.mocked(api.me).mockResolvedValue(null);
});

afterEach(() => {
  cleanup();
  queryClient.clear();
  vi.clearAllMocks();
});

function render(plan = params) {
  const wrapper = ({ children }: { children: ReactNode }) => createElement(QueryClientProvider, { client: queryClient }, children);
  return renderHook(() => usePlan(plan), { wrapper });
}

describe("the briefing is the flight's own only once asked with the nav log's ETE", () => {
  // The planner's whole log, its totals with the ETE the briefing is timed by.
  async function* whole(): AsyncGenerator<NavLogMessage> {
    yield { type: "leg", to: "KDLH", ete_min: 95 } as NavLogMessage;
    yield { type: "done", totals: { distance_nm: 140, ete_min: 95 } } as NavLogMessage;
  }
  const timed = () => vi.mocked(api.briefing).mock.calls.filter((call) => call[3] === 95);

  test("the answer asked with the course alone is up, but not final, while the timed one is out", async () => {
    // CI's full run of main (46391659793): the Go / No-Go read "No problems
    // found" on this answer, then "No-go as planned" on the timed one.
    vi.mocked(api.navlog).mockImplementation(whole);
    vi.mocked(api.briefing).mockReset();
    vi.mocked(api.briefing).mockImplementation((...args) => (args[3] === 95 ? new Promise(() => {}) : Promise.resolve(briefingFixture)));
    const { result } = render();
    await waitFor(() => expect(timed()).toHaveLength(1));
    expect(result.current.briefing).toMatchObject({ state: "ready", data: briefingFixture, final: false });
  });

  test("and is final once the timed one is in", async () => {
    vi.mocked(api.navlog).mockImplementation(whole);
    vi.mocked(api.briefing).mockReset();
    vi.mocked(api.briefing).mockResolvedValue(briefingFixture);
    const { result } = render();
    await waitFor(() => expect(result.current.briefing).toMatchObject({ state: "ready", final: true }));
    expect(timed()).toHaveLength(1);
  });

  test("is asked with the route alone, then, once that answer is in, timed: each once, whatever answers first", async () => {
    // The steps are the answers', never the moment's (the browser specs'
    // recordings ask the same in every run: docs/CI.md, "HAR specs").
    vi.mocked(api.navlog).mockImplementation(whole);
    vi.mocked(api.briefing).mockReset();
    let answer!: () => void;
    vi.mocked(api.briefing).mockImplementation((...args) =>
      args[3] === 95 ? Promise.resolve(briefingFixture) : new Promise((resolve) => (answer = () => resolve(briefingFixture))),
    );
    const { result } = render();
    await waitFor(() => expect(api.briefing).toHaveBeenCalledTimes(1));
    // The nav log is in, the route alone's answer not: nothing timed yet.
    await waitFor(() => expect(result.current.legs).toHaveLength(1));
    expect(timed()).toHaveLength(0);
    answer();
    await waitFor(() => expect(result.current.briefing).toMatchObject({ state: "ready", final: true }));
    expect(vi.mocked(api.briefing).mock.calls.map((call) => call[3])).toEqual([undefined, 95]);
  });

  test("a nav log that fails leaves the course's answer final, not checking for ever", async () => {
    vi.mocked(api.navlog).mockImplementation(async function* () {
      yield* [];
      throw new ApiError("No legal VFR altitude", 422);
    });
    vi.mocked(api.briefing).mockReset();
    vi.mocked(api.briefing).mockResolvedValue(briefingFixture);
    const { result } = render();
    await waitFor(() => expect(result.current.planFailed).toBe(true));
    await waitFor(() => expect(result.current.briefing).toMatchObject({ state: "ready", final: true }));
    expect(timed()).toHaveLength(0);
  });

  test("a local flight is timed by its own time aloft", async () => {
    vi.mocked(api.localFlight).mockReturnValue(new Promise(() => {}));
    vi.mocked(api.briefing).mockReset();
    vi.mocked(api.briefing).mockResolvedValue(briefingFixture);
    const { result } = render({ ...params, dest: params.dep, stops: [], localMin: 45 });
    await waitFor(() => expect(result.current.briefing).toMatchObject({ state: "ready", final: true }));
    expect(vi.mocked(api.briefing).mock.calls.every((call) => call[3] === 45)).toBe(true);
  });
});
