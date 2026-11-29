import { LB_PER_SHORT_TON } from "../../lib/geo";

/** A weight's figure and unit written compactly (the owner, 2026-11-28:
 *  "use 12.5k lbs or 250 tons for weight"): under 10,000 lb in full
 *  ("2,450"), up to 199,999 lb in thousands to a tenth ("12.5k", "20k"),
 *  and from 200,000 lb in short tons ("250 tons"). */
function figureOf(lb: number): [figure: string, unit: string] {
  if (lb < 10_000) return [Math.round(lb).toLocaleString("en-US"), "lb"];
  if (lb < 200_000) return [`${(lb / 1000).toFixed(1).replace(/\.0$/, "")}k`, "lb"];
  return [Math.round(lb / LB_PER_SHORT_TON).toLocaleString("en-US"), "tons"];
}

/** A weight in pounds written compactly: "2,450 lb", "12.5k lb", "250 tons". */
export const compactWeight = (lb: number) => figureOf(lb).join(" ");

const pounds = (words: string) => (words.match(/\d[\d,]*/g) ?? []).map((n) => Number(n.replaceAll(",", "")));

/** The registry's weight class (ACFTREF's AC-WEIGHT) written short for the
 *  strip, its figures compactly: "Up to 12,499 lb" is "≤12.5k lb", "12,500
 *  to 19,999 lb" "12.5k–20k lb", "20,000 lb and over" "≥20k lb"; the whole
 *  of it in the Airplane section. */
export function shortWeight(words: string | null | undefined): string | null {
  if (!words) return null;
  const [low, high] = pounds(words);
  if (low == null) return words;
  if (/up to /i.test(words)) return `≤${compactWeight(low)}`;
  if (/ and over$/i.test(words)) return `≥${compactWeight(low)}`;
  if (high == null) return compactWeight(low);
  const [a, aUnit] = figureOf(low);
  const [b, bUnit] = figureOf(high);
  return aUnit === bUnit ? `${a}–${b} ${bUnit}` : `${a} ${aUnit}–${b} ${bUnit}`;
}
