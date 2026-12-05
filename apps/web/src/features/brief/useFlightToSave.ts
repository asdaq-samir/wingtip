import { useCallback, useEffect, useMemo } from "react";
import { FILING_OFFERED } from "./filing";
import { addressParams, type Address, type SetAddress } from "../../lib/address";
import type { AircraftChoice } from "../../lib/api/types";
import { NO_PLAN, useBriefPlan } from "../../lib/briefPlan";
import { picksOf } from "../../lib/flightLink";
import { identOf } from "../../lib/identSchema";
import { usePreferences } from "../../lib/preferences";
import { useWindPicks, useTabAsk, briefingLegs, type PlannedRoute, type PlanAnswer, type PlanCourse } from "../plan";

/**
 * The plan as a flight to save and file (usePlanWorkspace): Save's, the
 * solo cross-country review's and the Brief's Flight Plan; and the flight
 * as the Brief reads it (lib/briefPlan) for its NOTAMs and its watch.
 */
export function useFlightToSave({
  s,
  planned,
  routed,
  course,
  aircraft,
  depart,
  altitudes,
  localMin,
  address,
  setAddress,
}: {
  s: PlanAnswer;
  planned: PlannedRoute;
  routed: boolean;
  course: PlanCourse | null;
  aircraft: AircraftChoice;
  depart: string;
  /** Points' own altitudes, as the address has them (`altitudes`). */
  altitudes: string;
  /** A local flight's time aloft, in minutes. */
  localMin: number;
  address: Address;
  setAddress: SetAddress;
}) {
  // The flight plan filed: the Brief's Flight Plan, where the FAA's form
  // is filled in from the plan and sent where Flight Service is connected
  // -- all the way up, the panel the form's room. Only where the Brief has
  // one: a route from an airport, its nav log in.
  const fileable = !!identOf(planned.dep) && !!s.totals;
  const fileFlightPlan = useCallback(() => {
    void setAddress({ brief: true });
    // The Brief's own card all the way up for the form (PanelTabs).
    useTabAsk.getState().go("preflight", "Flight Plan", true);
  }, [setAddress]);

  // The plan as a flight to save: Save's, and the solo cross-country
  // review's, which saves it as it asks.
  // A route from a present position too: the gateway files one (V17), as
  // Fly Here's Direct-To in the air starts. Not the route as entered,
  // whose checkpoints' log comes in its place: saved then, it filed a
  // flight with none, and Save was offered again as the log changed under it.
  // Offered once the plan has settled: no stage still being planned, and
  // the runways into the wind picked -- they plan the route again with
  // their patterns flown, and a Save before them filed the plan before
  // them (the owner's yes, 2026-10-28; features/plan/windPicks). Nor while the log
  // on screen is the one before a new runway or altitude, held there till
  // its own is in (usePlan's `replanning`): its stage is not said, and a
  // Save then filed the plan being replaced.
  const windPending = useWindPicks((w) => w.pending);
  const settledPlan = s.stage === null && !s.replanning && !windPending;
  const saveCourse = routed && settledPlan ? course : null;
  const saveTotals = s.pointToPoint ? null : s.totals;
  const aircraftId = aircraft.aircraftId ?? null;
  // Its rules with its picks, the app's own setting (lib/address PICK_KEYS),
  // so the flight reopens VFR or IFR as it was saved.
  const rules = usePreferences((p) => p.flightRules);
  const flightToSave = useMemo(
    () => ({
      course: saveCourse,
      totals: saveTotals,
      nav: s.nav,
      legs: s.legs,
      selected: s.logSelected,
      aircraftId,
      depart,
      altitudes,
      picks: picksOf(addressParams({ ...address, rules })),
    }),
    [saveCourse, saveTotals, s.nav, s.legs, s.logSelected, aircraftId, depart, altitudes, address, rules],
  );
  // The flight as the Brief reads it (lib/briefPlan), for its Ask, its
  // words and its watch, which draw outside the route's props: the
  // route and its time, the airplane, the nav log's altitude, time en
  // route and legs (as the briefing is asked with them), and the plan as
  // Save files it. Cleared as the workspace goes.
  const briefLegs = useMemo(() => briefingLegs(course, s.logSelected, s.legs), [course, s.logSelected, s.legs]);
  const eteMin = s.local ? localMin : (s.totals?.ete_min ?? null);
  // The altitude flown, the nav log's (the address's `altitude_ft` is the
  // pilot's own as typed, a string).
  const flownFt = s.nav?.altitude_ft ?? null;
  useEffect(() => {
    useBriefPlan.getState().set({
      dep: planned.dep,
      dest: planned.dest,
      stops: planned.stops,
      aircraft: aircraft.profile || null,
      altitudeFt: flownFt,
      depart,
      eteMin,
      legs: briefLegs ? { fixes: briefLegs.fixes, legMin: briefLegs.legMin } : null,
      routed,
      settled: routed && settledPlan,
      local: !!s.local,
      // The plan as Save files it, the one object (kept by the compiler
      // while what it is made of is the same).
      flight: flightToSave,
    });
  }, [
    planned.dep,
    planned.dest,
    planned.stops,
    aircraft.profile,
    flownFt,
    depart,
    eteMin,
    briefLegs,
    routed,
    settledPlan,
    s.local,
    flightToSave,
  ]);
  useEffect(() => () => useBriefPlan.getState().set(NO_PLAN), []);
  // No File button while filing is not offered (FILING_OFFERED).
  return { fileable, fileFlightPlan: FILING_OFFERED ? fileFlightPlan : undefined, flightToSave };
}
