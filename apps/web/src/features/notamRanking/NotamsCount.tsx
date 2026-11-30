import { useArrangedNotams } from "./useArrangedNotams";

/** How many of the NOTAMs matter, the Brief's NOTAMs row's figure (option
 *  A, the owner 2026-11-19): "3 that matter, 10 more". */
export default function NotamsCount() {
  return useArrangedNotams().count;
}
