import { useEffect, useMemo, useState } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { ApiError, api, isUnknownPlace, plannerUnreachable, unknownPlaceIn } from "../../lib/api/client";
import { chartQuery, checkpointsQuery, courseQuery } from "../../lib/queryClient";
import { noConnection } from "../../lib/problems";
import { identOf, routeOf } from "../../lib/identSchema";
import type { Candidate, Leg, NavLogAltitude, NavLogMessage, Totals } from "../../lib/api/types";
import { useCheckpointNotes } from "./useCheckpointNotes";
import { useRouteBriefing } from "./useRouteBriefing";
import { useDirectHere } from "./directOnDevice";
import { stripType } from "./planMessages";
import { navlogQuery, PLAN_KEY_RUNWAYS, PLAN_KEY_TANKS, type PlanParams, planKeyOf, type Unflyable } from "./planQuery";

/**
 * The plan as TanStack Query sees it: one query per stage, keyed on
 * what that stage depends on, so a change re-runs exactly the stages
 * it touches and nothing else. The course and its scored checkpoints
 * are chart-reading and a model inference over a fixed corridor --
 * the same answer today as an hour ago -- and are kept for the
 * session; the nav log is live winds and streams in leg by leg, keyed
 * on the airplane, the altitude and the departure time as well. The
 * briefing is asked for when a pilot opens it. Every failure is
 * the query client's to report (queryClient.ts). A route had first to
 * be collected, which the page offered; its checkpoints come off the
 * chart now, for any route it covers.
 *
 * The pilot's checkpoint notes are a hook of their own
 * (useCheckpointNotes), which this one composes into the page's one plan: each changes for
 * its own reasons, and this file used to change for all of them.
 */

/** How long the checkpoints' nav log may go without legs before the
 *  route as entered is asked for beside it: longer than a planned route
 *  takes to answer (0.1 s), much shorter than a new one's chart read (3
 *  to 6 s) -- which no longer slows the planner's other answers, being
 *  read in a process of its own (app.chart_model). */
const AS_ENTERED_AFTER_MS = 600;
/** How long the course waits on the chart's cycle for its key, at most, ms. */
const CHART_WAIT_MS = 1000;

// No checkpoints, one array for good: a new [] at every render was a new
// list to everything drawn from it, the nav log's rows and its profile
// chart drawn again at every render of the page.
const NONE: Candidate[] = [];

export function usePlan({
  dep,
  dest,
  stops,
  altitudeFt,
  altitudeChoice,
  depart,
  aircraft,
  load,
  altitudes = "",
  checkpoints: withCheckpoints = false,
  localMin = 60,
  rules = "vfr",
  alternate = "",
  procedures = "",
  runways = "",
  crossings = "",
  ground = "",
  holds = "",
  altitudeNearest = false,
  patterns = "",
  settling = false,
  tanks = "",
}: PlanParams) {
  const routeKnown = routeOf(dep, dest, stops) !== null;
  // An airport to itself with no stop between: a local flight (the pattern,
  // practice approaches), no course or legs to plan; the field's briefing,
  // and the time aloft with its fuel check (localFlight).
  const local = !!identOf(dep) && dep === dest && stops.length === 0;
  const briefable = routeKnown || local;

  // The previous route's course stays on the map until the new one is
  // charted, so the map is never taken down between routes.
  // Asked once the chart's cycle is known (kept from the last visit, or
  // the chart's answer, about a millisecond), which is in their keys: on a
  // first visit the course and the checkpoints were asked without it and
  // again with it, and the first draw rendered twice. A chart that fails, or has not answered in a second,
  // lets them go without it.
  const chartCycleQuery = useQuery({ ...chartQuery, select: (chart) => chart.chart_cycle });
  const cycle = chartCycleQuery.data;
  const chartPending = chartCycleQuery.isPending;
  const [chartWaited, setChartWaited] = useState(false);
  useEffect(() => {
    if (!chartPending) return;
    const timer = window.setTimeout(() => setChartWaited(true), CHART_WAIT_MS);
    return () => window.clearTimeout(timer);
  }, [chartPending]);
  const cycleKnown = !chartPending || chartWaited;
  const course = useQuery({ ...courseQuery(dep, dest, stops, cycle), enabled: briefable && cycleKnown, placeholderData: keepPreviousData });
  // Kept as the nav log is (navlogQuery's staleTime): planned again by
  // Load (`load`, in the key) or a change of what it is of, not at every
  // return to the window and every mount of the page, which asked the
  // planner for the same local flight each time.
  const localFlight = useQuery({
    queryKey: [
      "localFlight",
      dep,
      localMin,
      depart,
      aircraft.profile,
      aircraft.fuelBurnGph ?? null,
      aircraft.usableFuelGal ?? null,
      rules,
      load,
    ],
    queryFn: () => api.localFlight(dep, localMin, aircraft, depart || undefined, rules),
    enabled: local,
    staleTime: Infinity,
    placeholderData: keepPreviousData,
  });

  // Asked for with the course, not after it, and the nav log with them
  // both, at the pilot's ask for a fast route to nav log: each waited on
  // the one before, three round trips in a row, where the planner works
  // out the checkpoints for the nav log itself (and once for both:
  // app.checkpoint_scoring) -- and starts on the chart's read and the ground under
  // the route as the course is asked for (app.prefetch).
  const checkpoints = useQuery({ ...checkpointsQuery(dep, dest, stops, cycle), enabled: routeKnown && withCheckpoints && cycleKnown });
  const plan = {
    dep,
    dest,
    stops,
    altitudeFt,
    altitudeChoice,
    depart,
    aircraft,
    load,
    altitudes,
    checkpoints: withCheckpoints,
    rules,
    alternate,
    procedures,
    runways,
    crossings,
    ground,
    holds,
    altitudeNearest,
    patterns,
    tanks,
  };
  const planKey = planKeyOf(plan);
  const navlog = useQuery({ ...navlogQuery(plan, withCheckpoints), enabled: routeKnown && !settling });
  const fullIn = (navlog.data ?? []).some((m) => m.type === "leg" || m.type === "done") || !!navlog.error;
  // The route as entered first, point to point, at the pilot's ask for a
  // fast route to nav log: no chart read before it, so its legs are in a
  // second or two -- and the checkpoints' nav log in its place as soon as
  // its own legs come. Asked for only once the checkpoints' has been a
  // moment without legs (a route new to the planner): one it has planned
  // before answers in a tenth of a second, and asking for both doubled
  // the planner's work on every route. And once the course has answered,
  // as it says (Course.checkpoints_ready): at once where the chart along
  // the route is still to be read, not at all where it is -- the wait
  // was 0.6 s on every new route, and a planned one asked for both all
  // the same when the course came after it (measured at a phone's speed,
  // 2026-10-07). The course's answer decides, not the moment: KUGN-KZZZ
  // was asked as entered 0.6 s on while the course and the checkpoints'
  // log were both still to say KZZZ is no place (sweep run 47180544264),
  // a wasted plan of the pilot's typo. A place the course does not know is
  // asked as entered never; only a course failed for another reason (the
  // planner's own) leaves it to the moment.
  const routeId = planKey.join("|");
  const [slowFor, setSlowFor] = useState<string | null>(null);
  useEffect(() => {
    if (!routeKnown || !withCheckpoints || fullIn || !course.isError) return;
    const timer = window.setTimeout(() => setSlowFor(routeId), AS_ENTERED_AFTER_MS);
    return () => window.clearTimeout(timer);
  }, [routeId, routeKnown, withCheckpoints, fullIn, course.isError]);
  const ready = course.isPlaceholderData ? undefined : course.data?.checkpoints_ready;
  const courseSays = ready !== undefined ? !ready : course.isError && !isUnknownPlace(course.error) && slowFor === routeId;
  const asEntered = useQuery({ ...navlogQuery(plan, false), enabled: routeKnown && withCheckpoints && !fullIn && courseSays });
  const pointToPoint = withCheckpoints && !fullIn && !!asEntered.data?.some((m) => m.type === "leg");
  // A Direct To worked out on the device while the planner cannot be had (directOnDevice).
  const here = useDirectHere(dep, course, navlog, asEntered);
  const log = here.messages ?? (pointToPoint ? asEntered.data : navlog.data);
  const streamed = useMemo(() => log ?? [], [log]);
  // The log before an altitude is asked for, kept on the page till the new
  // one is in whole: the pilot commanded the altitude, and is not to wait
  // on it (the owner, 2026-10-20) -- the stream starts over, and the log,
  // its figures and the altitude beside the airplane went blank, "Planning
  // altitudes…" over them, for the half second to seconds a re-plan takes.
  // Only over the same flight with another altitude (typed, picked on the
  // wheel, or one of the four plans): a new route, airplane or time is a
  // log of its own; nor once the planner says no altitude is legal, but kept while it cannot be reached (FL-___ in a restart, 2026-11-23). And
  // over another runway, left from (`runways`) as landed on (`patterns`,
  // the key's last): the runways picked into the wind as the field's report
  // comes in are the ones the first plan already flew (the planner's
  // wind_picks), and the figures went to ≈ and back to the same for the
  // re-plan's second or so. And over the fuel set in the tanks (`tanks`),
  // which changes no leg, only the fuel checks: FPL's gauges are walked on
  // the device from the legs on screen and the figure just set (the
  // engine's fuel_in_tanks, routeTanks), so the gauge shows the new gallons
  // at Done, where the legs went and it waited 543 ms on the re-plan.
  const holdKey = planKey
    .filter((_, i) => i < 3 || (i >= 5 && i !== PLAN_KEY_RUNWAYS && i !== PLAN_KEY_TANKS && i < planKey.length - 1))
    .join("|");
  const whole = streamed.some((m) => m.type === "done");
  const [held, setHeld] = useState<{ key: string; messages: NavLogMessage[] } | null>(null);
  if (whole && !pointToPoint && (held?.messages !== streamed || held.key !== holdKey)) {
    setHeld({ key: holdKey, messages: streamed });
  }
  const holding = !whole && held?.key === holdKey && (plannerUnreachable(navlog.error) || (!navlog.error && navlog.isFetching));
  const messages = holding ? held.messages : streamed;
  // Each message narrowed by its own `type`, not cast: the "altitude" line was cast to a hand-written
  // copy of its shape, whose comments had gone stale while the cast kept compiling.
  const legs = useMemo(() => messages.flatMap((m): Leg[] => (m.type === "leg" ? [stripType(m)] : [])), [messages]);
  const nav = useMemo<NavLogAltitude | null>(() => {
    const altitude = messages.find((m): m is Extract<NavLogMessage, { type: "altitude" }> => m.type === "altitude");
    return altitude ? stripType(altitude) : null;
  }, [messages]);
  const totals = useMemo<Totals | null>(() => {
    const done = messages.find((m) => m.type === "done");
    return done && done.type === "done" ? done.totals : null;
  }, [messages]);
  const unflyable = useMemo<Unflyable | null>(() => {
    const error = navlog.error;
    return error instanceof ApiError && error.advice !== null
      ? {
          title: error.message,
          brief: error.brief ?? "No legal altitude",
          reasons: error.reasons,
          advice: error.advice,
          detours: error.detours,
        }
      : null;
  }, [navlog.error]);
  // What the checkpoints' nav log is working on, while it is, over the
  // route as entered too.
  const stages = (navlog.data ?? []).filter((m) => m.type === "stage");
  const navStage = navlog.isFetching && !holding ? ((stages.at(-1) as { detail?: string } | undefined)?.detail ?? null) : null;

  // Which stage is outstanding, for the progress toast. Not the
  // checkpoints while their last ask found no connection: TanStack asks
  // again every half minute for as long as the route is open (lib/
  // queryRetry), and the toast said "Finding Checkpoints…" all that time,
  // the whole flight out of coverage (ios/audit's route box with stops,
  // whose checkpoints are dropped, run 47277037047); the route shows what
  // it has, the Status page what is missing.
  const stage: "course" | "checkpoints" | "navlog" | null = here.courseLoading
    ? "course"
    : checkpoints.isLoading && !noConnection(checkpoints)
      ? "checkpoints"
      : navlog.isFetching && !holding
        ? "navlog"
        : null;

  // The briefing, asked for with the course and again once the nav log
  // gives the flight's ETE and legs (useRouteBriefing).
  const logSelected = withCheckpoints && !pointToPoint ? (checkpoints.data?.selected ?? NONE) : NONE;
  const briefingState = useRouteBriefing({
    dep,
    dest,
    stops,
    depart,
    load,
    local,
    localMin,
    briefable,
    course: here.courseData ?? null,
    logSelected,
    pointToPoint,
    logFailed: !!navlog.error,
    // The course still the last route's (kept on the map till this one's
    // comes), or the checkpoints the log's rows are at still to come.
    legsPending:
      course.isPlaceholderData || (withCheckpoints && !pointToPoint && checkpoints.isPending && (checkpoints.isFetching || !cycleKnown)),
    totals,
    legs,
  });

  // A point of the route the planner does not know (a typo, KZZZ): which
  // one, for its pill in the route box, and only for this route -- not a
  // query's left from one before it.
  const unknownError = course.error ?? checkpoints.error ?? navlog.error;
  // A real field abroad (outside the US charts) is said as that, where KIGN
  // had been planned 7,191 nm to Indagen, Papua New Guinea (2026-11-17).
  const unknownPlace = useMemo(() => (briefable ? unknownPlaceIn(unknownError) : null), [briefable, unknownError]);

  const notes = useCheckpointNotes(dep, dest, stops, withCheckpoints);

  return {
    // Not the previous route's, kept as a placeholder, once the route is
    // closed (the capsule's X): the map is the chart alone then.
    course: briefable ? (here.courseData ?? null) : null,
    candidates: withCheckpoints ? (checkpoints.data?.candidates ?? NONE) : NONE,
    selected: withCheckpoints ? (checkpoints.data?.selected ?? NONE) : NONE,
    // The nav log's own rows' checkpoints: none while it is the route as
    // entered, whose legs run point to point.
    logSelected,
    legs,
    nav,
    navStage,
    stage,
    unflyable,
    unknownPlace,
    unreachable: briefable && [course.error, checkpoints.error, navlog.error].some(plannerUnreachable),
    // The nav log failed (no legal altitude, the winds, the planner down):
    // what waits on the plan asks without it (usePlanAnswer's Routes).
    planFailed: !!navlog.error,
    // The log on screen is the one before the altitude asked for, whose
    // own is still coming.
    replanning: holding,
    // The nav log on screen is the route as entered, its checkpoints' own
    // still to come in its place.
    pointToPoint,
    directOnDevice: here.onDevice,
    totals: local ? (localFlight.data ?? null) : totals,
    local,
    briefing: briefingState,
    ...notes,
  };
}
