import type { ComponentProps } from "react";
import { Button } from "./ui/button";
import { EXPLAINED, type ExplainedTerm } from "../lib/explain";
import { usePopups } from "./popupsChunk";

/**
 * A figure's button that explains the figure when held (#601, the owner,
 * 2026-11-30): its tap stays its own (the time en route's switch to the
 * arrival), and a hold opens Explain's popover, the same words and source,
 * where its name above it was a second button whose 44-point area lay over
 * the figure's. A screen reader hears the words as the button's
 * description (aria-description, no text in the figure's own). The popover
 * is on the popups' chunk (popupsChunk): until that is in, the button
 * alone, described the same.
 */
export default function ExplainHold({ term, ...props }: ComponentProps<typeof Button> & { term: ExplainedTerm }) {
  const popups = usePopups();
  const what = EXPLAINED[term];
  const words = `${what.name}. ${what.sentence} ${what.source}`;
  return popups ? <popups.ExplainHold term={term} aria-description={words} {...props} /> : <Button aria-description={words} {...props} />;
}
