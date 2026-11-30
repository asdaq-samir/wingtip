import { Suspense, lazy } from "react";
import { ListRow } from "../../components/GroupedList";

// The section, its toolbar and its menus on a chunk of their own: the
// feature's query (useNotamRanking) is read by what keeps a route for the
// air, in the first load, and the section sharing a chunk with it put its
// menus there too (scripts/first-load.mjs, 2026-11-10). The Brief draws it.
const Section = lazy(() => import("./NotamRankingSection"));
const Count = lazy(() => import("./NotamsCount"));

/** The NOTAMs that matter (NotamRankingSection), on Preflight, loaded when drawn. */
export default function NotamRankingLazy() {
  return (
    <Suspense fallback={null}>
      <Section />
    </Suspense>
  );
}

/** The Brief's NOTAMs row, opening them on Preflight (`onOpen`), drawn
 *  from the first frame and its count (NotamsCount) loaded into it. Only
 *  the count waits on the chunk: a whole row in the Suspense was a
 *  stand-in row swapped for another as the chunk came, so whatever held
 *  the first (a keyboard's focus, a measure of where it was) lost it
 *  (tabs.spec's Brief, a null box on CI's full run of 2026-11-30). */
export function NotamsRow({ onOpen }: { onOpen: () => void }) {
  return (
    <ListRow
      title="NOTAMs"
      value={
        <Suspense fallback={null}>
          <Count />
        </Suspense>
      }
      chevron
      onClick={onOpen}
      data-testid="brief-notams-row"
    />
  );
}
