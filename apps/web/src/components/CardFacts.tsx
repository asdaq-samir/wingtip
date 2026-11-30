import type { ReactNode } from "react";
import { cn } from "cn";
import { TEXT } from "../lib/text";
import { Button } from "./ui/button";
import { Popover, PopoverContent, PopoverTrigger } from "./ui/popover";

/** One fact: its name small and grey over its value, as Maps' Hours,
 *  Yelp, Accepts and Distance are, and a `note` small and grey under it
 *  where it has one, at the caption's size. A long value (an owner's name)
 *  may be capped to a width with `className`, the whole of it in the
 *  card's Info. With `onPick` the value is in the tint and a tap on the
 *  fact opens what it sums up (the airport's Airspace, its hours), as
 *  Maps' Hours fact does, a 44-point area round it. With `tip` its name is
 *  in the tint and a tap on the fact opens the tip in a popover over it
 *  (the airplane card's Seats, Engines and Weight, the owner, 2026-11-28),
 *  the value as wide as the fact's column and a 44-point band over it
 *  taking in the name above, as wide as 44 on a narrower column but never
 *  past the last fact's side (it would overflow the strip, which never
 *  scrolls), so nothing grows and no ⓘ is added. */
export function CardFact({
  label,
  testId,
  className,
  note,
  onPick,
  shrink = false,
  tip,
  children,
}: {
  label: string;
  testId: string;
  className?: string;
  note?: string | null;
  onPick?: () => void;
  /** What the fact means, shown in a popover at a tap on it. */
  tip?: ReactNode;
  /** The one fact that gives way in a row that never wraps (CardFacts'
   *  `oneRow`): only the room the others leave, its name cut short with
   *  an ellipsis and its value on two lines at the most. */
  shrink?: boolean;
  children: ReactNode;
}) {
  return (
    <div
      className={cn(
        "flex flex-col gap-0.5",
        shrink ? "min-w-0 shrink" : "shrink-0",
        // A tip's area at least 44 wide on a column narrower (Seats' "4" under
        // its name, 33), reaching into the gap on each side just as far as it
        // needs, as the slim pills' (SLIM_PILL); never the last fact's, whose
        // side is the strip's own (#601).
        tip && "not-last:[--hit-x:min(0px,calc((100%_-_44px)/2))]",
      )}
      data-testid={testId}
    >
      <dt className={cn(tip ? "text-tint" : "text-muted-foreground", shrink && "truncate", TEXT.note)}>{label}</dt>
      <dd
        className={cn(
          "font-semibold text-foreground tabular-nums",
          shrink ? "line-clamp-2 break-words" : "whitespace-nowrap",
          TEXT.row,
          className,
        )}
      >
        {tip ? (
          <Popover>
            <PopoverTrigger
              render={
                <Button
                  variant="link"
                  size="inline"
                  // Over what follows (the card's next section title, whose
                  // own area reaches up to the strip): where the two meet
                  // under the fact the tip's square is the fact's (#601).
                  className="relative z-1 w-full justify-start font-semibold text-foreground no-underline hit-y-5"
                  data-testid={`${testId}-open`}
                />
              }
            >
              {children}
            </PopoverTrigger>
            <PopoverContent className="w-auto max-w-72 gap-1.5 p-3" data-testid={`${testId}-tip`}>
              {tip}
            </PopoverContent>
          </Popover>
        ) : onPick ? (
          <Button
            variant="link"
            size="inline"
            className="relative font-semibold no-underline hit-x-2 hit-y-5"
            onClick={onPick}
            data-testid={`${testId}-open`}
          >
            {children}
          </Button>
        ) : (
          children
        )}
      </dd>
      {note && (
        <dd className={cn("whitespace-nowrap text-muted-foreground", TEXT.caption)} data-testid={`${testId}-note`}>
          {note}
        </dd>
      )}
    </div>
  );
}

/**
 * A card's facts in a row under its actions, a sideways scroller as Apple
 * Maps' place card's (the owner, 2026-11-14; C1 on the canvas
 * V1d9RDbmY1aczc4LfXed7a, "Airport card after Apple Maps"): the airport
 * card's (PlaceFacts) and the airplane cards' (AirplaneFacts, the owner
 * the same day: "make sure the airplane card looks similar to airport
 * card"). Each fact a CardFact, only where the card's data has it. With
 * `fit`, the airport card's five, spread across the card's width with no
 * sideways scroll (the owner, 2026-11-14: "keep the info strip compact
 * enough so pilot doesn't have to scroll"), the last of them wrapping to a
 * second row where larger text leaves no room. With `oneRow` as well, never
 * a second row (the airplane card's; the owner, 2026-11-27, a Weight
 * wrapped under "Airbus Helicopters"): the fact marked `shrink` gives way.
 */
export function CardFacts({ testId, fit, oneRow, children }: { testId: string; fit?: boolean; oneRow?: boolean; children: ReactNode }) {
  return (
    <dl
      // A sideways drag the row's, an up or down one the sheet's (rules.md, Sideways rows).
      data-base-ui-swipe-ignore={fit ? undefined : "x"}
      className={cn(
        "flex pt-4",
        fit
          ? cn("justify-between gap-x-2 gap-y-3", oneRow ? "flex-nowrap" : "flex-wrap")
          : "-mx-4 gap-6 overflow-x-auto overscroll-x-contain px-4",
      )}
      data-testid={testId}
    >
      {children}
    </dl>
  );
}

/** A card's terms and their values in two columns, the term small and
 *  grey at the left (the airspace card, a special-use area's, a
 *  checkpoint's leg). `className` sets the table's text, `ddClassName`
 *  the values'. */
export function TermTable({
  rows,
  testId,
  className,
  ddClassName,
}: {
  rows: readonly (readonly [string, ReactNode])[];
  testId?: string;
  className?: string;
  ddClassName?: string;
}) {
  return (
    <dl className={cn("grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-left", className)} data-testid={testId}>
      {rows.map(([term, value]) => (
        <div key={term} className="contents">
          <dt className="text-muted-foreground">{term}</dt>
          <dd className={ddClassName}>{value}</dd>
        </div>
      ))}
    </dl>
  );
}
