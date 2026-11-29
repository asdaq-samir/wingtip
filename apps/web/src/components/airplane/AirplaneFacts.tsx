import { cn } from "cn";
import { CardFact, CardFacts } from "../CardFacts";
import { compactWeight, shortWeight } from "./shortWeight";
import { callEngine } from "../../lib/engine/engine";
import type { AirplaneRequirementLine } from "../../lib/engine/contract";
import { useEngineReady } from "../../lib/engine/useEngineReady";
import { TEXT } from "../../lib/text";
import type { AircraftRegistration, AirplaneDetails } from "../../lib/api/types";

/** What a fact means for flying it, the engine's airplane_requirements
 *  lines, each its few words and its section small and grey after them
 *  ("Multi-engine rating to fly it · §61.31(d)"); none, no tip. */
function Means({ lines, head, testId }: { lines: readonly AirplaneRequirementLine[]; head?: string; testId: string }) {
  if (!lines.length) return null;
  return (
    <ul className="flex flex-col gap-1" data-testid={testId}>
      {head && <li className={cn("text-muted-foreground", TEXT.detail)}>{head}</li>}
      {lines.map((l) => (
        <li key={l.text} className={cn("text-foreground", TEXT.detail)}>
          {l.lb == null ? l.text : l.text.replace("{lb}", compactWeight(l.lb))}
          <span className={cn("whitespace-nowrap text-muted-foreground", TEXT.caption)}> · {l.cite}</span>
        </li>
      ))}
    </ul>
  );
}

/**
 * An airplane's facts in the sideways strip under its card's actions, as
 * the airport card has its own (PlaceFacts; the owner, 2026-11-14: "make
 * sure the airplane card looks similar to airport card"): the N-number's
 * card (AirplaneCard's Info). From
 * the FAA aircraft registry's record (wingtip.registry), its reference
 * model's figures over the record's own where the card has them, each only
 * where there is one:
 *  - Its maker as the name, its model as the value ("Airbus" over "A321",
 *    the planner's make_short and model_short), else traffic's own description split
 *    at its first space.
 *  - Year: the year it was built.
 *  - Seats and Engines: the FAA's reference record (ACFTREF), else the
 *    registration's; Engines with its type in the engine's one word
 *    ("2 Jet", the owner, 2026-11-29), the count alone where it has none.
 *  Its registration's status and owner are its Registration section's,
 *  not the strip's (the owner, 2026-11-27: "Registration and owner can be
 *  removed from the strip").
 *  - Weight: the FAA's weight class for its model (ACFTREF's AC-WEIGHT,
 *    "Up to 12,499 lb"), written short ("≤12.5k lb") under "Weight Class",
 *    its tip opening on the FAA's words ("FAA weight class: up to 12,499 lb").
 *  Seats, Engines and Weight each open, at a tap, what that figure means
 *  for flying it -- its ratings, medical and operating rules, a few lines
 *  with their 14 CFR sections (the engine's airplane_requirements; the
 *  owner, 2026-11-28: "display the info concisely so it's not too boring"),
 *  their names in the tint to say so.
 *  Spread across the card with no sideways scroll, as the airport card's
 *  are (`fit`; the owner, 2026-11-27: "keep the strip non-scrollable like
 *  airport card"), and in one row (`oneRow`), its make and model giving
 *  way where larger text leaves the rest no room.
 *  - Operator: who flies it now, where adsb.lol's detail names one (an
 *    airline is often not the registered owner).
 *  - For traffic the FAA's registry does not hold, its ICAO address, the
 *    card having no record's sections (`traffic`); its registration mark
 *    and call sign are the line under its title's. The strip took the place of the flight's "Now"
 *    section (the owner, 2026-11-27).
 */
export function AirplaneFacts({
  record,
  model,
  type,
  year,
  operator,
  traffic,
  testId,
}: {
  record: AircraftRegistration | null | undefined;
  model?: AirplaneDetails["model"];
  /** What it is where the registry has no record (the traffic's type). */
  type?: string | null;
  year?: string | number | null;
  operator?: string | null;
  /** Traffic the FAA's registry does not hold: its own identifiers. */
  traffic?: { address: string } | null;
  /** The strip's; each fact's is this and its name, "airplane-facts-make". */
  testId: string;
}) {
  // Its maker as the first fact's small grey name and its model as its
  // value, "Airbus" over "A321" (the owner, 2026-11-27: "replace the title
  // "Make" with like Airbus in small grey font and then model A321 as the
  // value"): the registry's, else traffic's own description split at its
  // first space ("Airbus" over "A-350-1000"); a bare type code its value
  // under "Model".
  const words = type?.trim().split(/\s+/) ?? [];
  const maker = record?.make_short ?? (words.length > 1 ? words[0]! : null);
  const made = record ? (record.model_short ?? null) : words.length ? (words.length > 1 ? words.slice(1).join(" ") : words[0]!) : null;
  const built = record?.year ?? year ?? null;
  const seats = model?.seats ?? record?.seats ?? null;
  const engines = model?.engines ?? record?.engines ?? null;
  const weight = shortWeight(model?.weight_class);
  // What each means for flying it, once the engine is in; only what the
  // registry's own figures decide (no airplane assumed).
  const engine = useEngineReady();
  const means = engine
    ? callEngine("airplane_requirements", {
        seats,
        engines,
        aircraft_type: model?.aircraft_type ?? record?.aircraft_type ?? null,
        engine_type: model?.engine_type ?? record?.engine_type ?? null,
        horsepower: record?.horsepower ?? null,
        weight_class: model?.weight_class ?? null,
      })
    : null;
  const tip = (lines: readonly AirplaneRequirementLine[] | undefined, id: string, head?: string) =>
    lines?.length ? <Means lines={lines} head={head} testId={`${testId}-${id}-means`} /> : undefined;
  // The weight's tip opens on the class as the FAA's own, so a class ACFTREF
  // has wrong (the Learjet 60's, N722BD) reads as theirs, not a figure of ours.
  const weightHead = model?.weight_class ? `FAA weight class: ${model.weight_class.replace(/^Up/, "up")}` : undefined;
  // No strip where there is nothing to say: its room is the pictures'.
  if (!record && !traffic && !maker && !made && (built == null || built === "")) return null;
  return (
    <CardFacts testId={testId} fit oneRow>
      {(maker || made) && (
        // The one to give way, so the strip is always one row (the owner,
        // 2026-11-27: "Airbus Helicopters" over "EC 130 T2" sent Weight under it).
        <CardFact label={made ? (maker ?? "Model") : "Make"} testId={`${testId}-make`} shrink>
          {made ?? maker}
        </CardFact>
      )}
      {built != null && built !== "" && (
        <CardFact label="Year" testId={`${testId}-year`}>
          {built}
        </CardFact>
      )}
      {seats != null && (
        <CardFact label="Seats" testId={`${testId}-seats`} tip={tip(means?.seats, "seats")}>
          {seats}
        </CardFact>
      )}
      {/* Engines gives way to who flies it, five facts at the most as the
          airport card's (the Engine section says them). */}
      {engines != null && !operator && (
        <CardFact label="Engines" testId={`${testId}-engines`} tip={tip(means?.engines, "engines")}>
          {means?.engine_kind ? `${engines} ${means.engine_kind}` : engines}
        </CardFact>
      )}
      {weight && (
        <CardFact label="Weight Class" testId={`${testId}-weight`} tip={tip(means?.weight, "weight", weightHead)}>
          {weight}
        </CardFact>
      )}
      {operator && (
        <CardFact label="Operator" testId={`${testId}-operator`} className="line-clamp-2 max-w-28 whitespace-normal">
          {operator}
        </CardFact>
      )}
      {traffic && (
        <CardFact label="ICAO Address" testId={`${testId}-address`} className="uppercase">
          {traffic.address}
        </CardFact>
      )}
    </CardFacts>
  );
}
