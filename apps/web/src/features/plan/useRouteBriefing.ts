import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { api, describeError, isUnknownPlace } from "../../lib/api/client";
import type { Candidate, Course, Leg, Totals } from "../../lib/api/types";
import { useSaved } from "../../lib/fromCache";
import { NO_CONNECTION, noConnection } from "../../lib/problems";
import { briefingLegs } from "./briefingLegs";
import { sameRoute } from "./planMessages";
import type { BriefingState } from "./planQuery";

interface RouteBriefingInputs {
  dep: string;
  dest: string;
  stops: string[];
  depart: string;
  load: number;
  /** A local flight: briefed for the time aloft the pilot set (localMin). */
  local: boolean;
  localMin: number;
  briefable: boolean;
  course: Course | null;
  /** The checkpoints the nav log's own rows are at. */
  logSelected: Candidate[];
  /** The log on screen is the route as entered, the checkpoints' to come. */
  pointToPoint: boolean;
  /** The nav log failed: the log there is, is all there will be. */
  logFailed: boolean;
  /** What the nav log's legs are placed by is still to come (the route's
   *  own course, the checkpoints its rows are at): legs that cannot be
   *  placed now may be soon. */
  legsPending: boolean;
  totals: Totals | null;
  legs: Leg[];
}

/** The route's briefing (usePlan's), and whether it is the flight's own. */
export function useRouteBriefing({
  dep,
  dest,
  stops,
  depart,
  load,
  local,
  localMin,
  briefable,
  course,
  logSelected,
  pointToPoint,
  logFailed,
  legsPending,
  totals,
  legs,
}: RouteBriefingInputs): BriefingState {
  const via = stops.join(",");
  // The briefing's own data -- hazards, METAR, forecast, runways and
  // frequencies. Fetched as soon as the course is, not only once a
  // pilot opens the drawer that shows it -- the map's own departure
  // and destination markers read its METARs too, the same as a Class
  // B airport reads one, so it can't wait on that drawer opening.
  //
  // And asked again every five minutes while the page is open and in
  // front of the pilot. Being always enabled took away the refetch the
  // drawer used to get each time it opened; with refetch-on-focus off
  // app-wide, the briefing then stayed whatever it was when the route
  // loaded, for as long as the page stayed up. `load` is in the key for
  // the same reason as the nav log's: Load again means fresh weather.
  //
  // Its forecast is for the flight -- from the departure time to past
  // arrival -- so it is asked again once the nav log's totals give the
  // ETE; the previous answer stays up meanwhile, so the map's chips do
  // not flash back to "checking".
  //
  // Only the log the checkpoints' own make, not the route as entered's on
  // the way to it: that one asked for the briefing again a second or two
  // before the checkpoints' log asked once more, three briefings for every
  // route where one waited on the chart's read (the requests of a route's
  // load, 2026-10-28) -- the first, with the course, has the METARs the map
  // wants at once. Unless the checkpoints' log failed: then the route as
  // entered's is the log there is.
  const finalLog = !pointToPoint || logFailed;
  const eteMin = (local ? localMin : finalLog ? totals?.ete_min : undefined) ?? undefined;
  // And with the nav log's legs once they are all in, for the planner to
  // place each hazard on the legs the pilot sees and time it by their
  // ETEs (briefingLegs): the planner's own legs of the route until then.
  const logLegs = useMemo(
    () => (totals && !local && finalLog ? briefingLegs(course, logSelected, legs) : null),
    [totals, local, finalLog, course, logSelected, legs],
  );
  // Asked for in steps the answers decide, never the moment (each step's
  // own ask, the same in every run: the browser specs' recordings, docs/
  // CI.md "HAR specs"): first with the route alone, for the METARs the map
  // wants at once, unless the flight's ETE and legs are already in (its
  // nav log kept); then, once that answer is in, with the ETE and the legs
  // as soon as they are whole -- or will not be (the checkpoints failed,
  // a leg that cannot be flown), the ETE alone. Not the ETE alone on the
  // way to the legs: the briefing went with the ETE, then again with the
  // legs a moment later, or not, as the checkpoints' answer fell. And the
  // last ones kept while the same route is planned again: the runway
  // picked into the wind re-plans it as the first briefing lands, its log
  // empty till the new one is in, and the briefing went back to the route
  // alone, then on with the ETE alone, then with the legs -- four briefings
  // for one route's load, one abandoned half way (KOSH-KGRB on the phone
  // project, 2026-10-28).
  const briefRoute = [dep, dest, via, depart, load].join("|");
  const timed = eteMin !== undefined && (local || logLegs !== null || !legsPending);
  const briefWanted = JSON.stringify([timed ? eteMin : null, timed ? logLegs : null]);
  const [briefAsked, setBriefAsked] = useState<{ route: string; key: string; eteMin: number | undefined; legs: typeof logLegs } | null>(
    null,
  );
  const sameBriefRoute = briefAsked?.route === briefRoute;
  const briefEte = sameBriefRoute ? briefAsked?.eteMin : undefined;
  const briefLegs = sameBriefRoute ? (briefAsked?.legs ?? null) : null;
  const briefing = useQuery({
    queryKey: [
      "briefing",
      dep,
      dest,
      via,
      depart,
      briefEte ?? null,
      load,
      briefLegs?.fixes ?? null,
      briefLegs?.legMin ?? null,
      briefLegs?.groundMin ?? null,
    ],
    // Given up when the route changes, as the checkpoints are (checkpointsQuery).
    queryFn: ({ signal }) => api.briefing(dep, dest, depart || undefined, briefEte, stops, signal, briefLegs),
    // Not on the previous route's placeholder course once the route is
    // closed: asked for two empty idents, it toasted "Airport identifier
    // '' not found".
    enabled: briefable && !!course,
    staleTime: 5 * 60_000,
    refetchInterval: 5 * 60_000,
    // The answer before kept up only while the route is the same -- a new
    // departure time, ETE or Load again -- not under a new route, where the
    // old route's hazards and TFRs showed for a moment.
    placeholderData: (previous, previousQuery) =>
      previousQuery && sameRoute(previousQuery.queryKey, [dep, dest, via]) ? previous : undefined,
    // A point not known, the route box's to say (courseQuery); the Brief
    // says its own failure in place.
    meta: { silent: isUnknownPlace },
  });

  // The next step once the last one's answer is in (or failed): asked
  // while it was out, the answer it was waiting on was given up. Set as the
  // page draws, as the plan's held log is (usePlan).
  const lastAnswered = !briefing.isPlaceholderData && !briefing.isFetching && (briefing.isSuccess || briefing.isError);
  if (!sameBriefRoute)
    setBriefAsked({ route: briefRoute, key: briefWanted, eteMin: timed ? eteMin : undefined, legs: timed ? logLegs : null });
  else if (timed && briefAsked?.key !== briefWanted && lastAnswered)
    setBriefAsked({ route: briefRoute, key: briefWanted, eteMin, legs: logLegs });

  // Whether the briefing shown is the flight's own: asked with the ETE and
  // legs the nav log now gives, not the answer asked with the course alone
  // (its forecast not timed to the flight) nor one kept up from an earlier
  // key. The Go / No-Go reads the weather from it, and a pilot in command
  // decides on what it says (14 CFR 91.103, 91.3), so it says nothing is
  // clear from one that is not (verdictInput). A nav log that failed gives
  // no ETE, and none will come: the briefing asked with the route as it is
  // is then the one there is, and final.
  const final = !!briefing.data && !briefing.isPlaceholderData && sameBriefRoute && briefAsked?.key === briefWanted && (timed || logFailed);

  // The same object while the briefing is: a new one at every render drew
  // every tab of the panel again with it.
  const hasCourse = !!course;
  // A kept briefing's time is the network's, not the reload's (lib/fromCache).
  const briefingSavedAt = useSaved((v) => v.saved["/api/planner/briefing"] ?? NaN);
  const offline = noConnection(briefing);
  const briefingState = useMemo((): BriefingState => {
    if (!briefable || !hasCourse) return { state: "waiting" };
    if (briefing.data) {
      return {
        state: "ready",
        data: briefing.data,
        fetchedAt: Number.isFinite(briefingSavedAt) ? briefingSavedAt : briefing.dataUpdatedAt,
        refreshError: briefing.error ? describeError(briefing.error, "could not refresh the briefing") : null,
        final,
      };
    }
    if (briefing.error) return { state: "failed", detail: describeError(briefing.error, "could not load the briefing") };
    // Its last ask found no connection: said so in place, not "Fetching
    // Weather…" for as long as TanStack asks again, every half minute
    // the whole flight out of coverage (lib/queryRetry; ios/audit's route
    // box with stops, whose briefing is dropped, run 47277037047).
    if (offline) return { state: "failed", detail: NO_CONNECTION };
    return { state: "loading" };
  }, [briefable, hasCourse, briefing.data, briefing.dataUpdatedAt, briefing.error, briefingSavedAt, final, offline]);
  return briefingState;
}
