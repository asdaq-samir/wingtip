import { useEffect, useState, type ComponentProps } from "react";
import { lazyModule } from "../lib/lazyModule";
import { afterRouteDrawn } from "../lib/routeDrawn";
import type SheetDialogBody from "./SheetDialogBody";

/** The dialog itself (SheetDialogBody): Base UI's Drawer, Dialog and
 *  AlertDialog, about 36 KB that the first load does not draw. Drawn once
 *  its module is in, by a store update (lazyModule), never by suspending:
 *  React gives a Suspense boundary's retry the lowest lane, one that never
 *  expires and gives way to any other work, so behind a dry run's update
 *  every frame Ready to fly's prompt, opened at the start, stayed unseen
 *  for 18 s and then rose over the run's own Close (dry-run.spec:30, CI
 *  run 47245756296: its chunk in at 20.25 s, its body first drawn at
 *  38.5 s). Until it is in, nothing is drawn, as the boundary drew. */
const body = lazyModule(() => import("./SheetDialogBody"));
/** The body's module once it is in, else null (asked for where `wanted`);
 *  a hook by name, as popupsChunk's, so the compiler keeps it one. */
const useBody = (wanted: boolean) => body.use(wanted);

/** Asked for once, after the route opened has drawn, so a box opens at once. */
let asked = false;

/**
 * Every box that asks something of the pilot over the page (SheetDialogBody
 * says how it looks): a sign-in, a failure, a confirmation. On its own
 * chunk until one first opens -- nearly every page load opens none, and
 * the error box, the confirmations and the sign-in link's sheet are all
 * mounted from the start -- read ahead two seconds after the route opened
 * has drawn (lib/routeDrawn), as the pilot's console is. Once opened it stays
 * drawn, so it closes with its own motion.
 */
export default function SheetDialog(props: ComponentProps<typeof SheetDialogBody>) {
  const [opened, setOpened] = useState(props.open);
  if (props.open && !opened) setOpened(true);
  const drawn = opened || !!props.trigger;
  const Body = useBody(drawn)?.default;
  useEffect(() => {
    if (asked) return;
    asked = true;
    afterRouteDrawn(() => void body.load().catch(() => {}), 2000);
  }, []);
  if (!drawn || !Body) return null;
  return <Body {...props} />;
}
