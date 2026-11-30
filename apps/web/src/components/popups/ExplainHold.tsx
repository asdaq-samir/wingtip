import { useRef, useState, type ComponentProps } from "react";
import { mergeProps } from "react-aria/mergeProps";
import { useLongPress } from "react-aria/useLongPress";
import { Button } from "../ui/button";
import { Popover } from "../ui/popover";
import { ExplainWords } from "./ExplainPopover";
import type { ExplainedTerm } from "../../lib/explain";

/** ExplainHold's button with its popover, from the popups' chunk
 *  (popupsChunk): held, the figure says what it is in Explain's popover, as
 *  iOS answers a hold, by React Aria's stock long press (its half a second,
 *  and the release after it not a tap); a tap stays the button's own. */
export function ExplainHold({ term, onClick, ...props }: ComponentProps<typeof Button> & { term: ExplainedTerm }) {
  const [open, setOpen] = useState(false);
  const button = useRef<HTMLButtonElement>(null);
  const shown = useRef(false);
  const { longPressProps } = useLongPress({
    onLongPressStart: () => {
      shown.current = false;
    },
    onLongPress: () => {
      shown.current = true;
      setOpen(true);
    },
  });
  // A hold alone, as IconTip's: usePress under it takes Enter and Space
  // too, and the keys stay the button's own.
  const { onKeyDown: _keyDown, onKeyUp: _keyUp, ...holdProps } = longPressProps;
  return (
    <Popover open={open} onOpenChange={setOpen}>
      <Button
        ref={button}
        {...mergeProps(props, holdProps)}
        onClick={(e) => {
          // The release of a hold opened the words; it is not a tap.
          if (shown.current) {
            shown.current = false;
            e.preventDefault();
            return;
          }
          onClick?.(e);
        }}
      />
      <ExplainWords term={term} anchor={button} />
    </Popover>
  );
}
