import type { ReactNode } from "react";
import { TriangleAlert } from "lucide-react";
import { cn } from "cn";
import { CardHead } from "../../components/CardHead";
import { TEXT } from "../../lib/text";

/**
 * The route from the side, a card of its own over FPL as the Brief and the
 * Nav Log are (CardLayer, PlanPage), opened from its button beside the nav log's, at the owner's ask
 * ("profile view can move next to the navlog button and open like brief
 * and navlog opens instead of the swipe"): the side view (MiniProfile) the
 * card's height, its Dry run at its top right. Its bar's Share where Back was, the route's
 * Share menu, as the Brief's and the nav log's are, at the owner's ask
 * ("Profile needs the share instead of the back button like brief").
 */
export default function ProfileCard({
  name,
  sub,
  rules,
  cautions = [],
  onClose,
  children,
}: {
  name: ReactNode;
  /** Under its name at every size, the smallest too: by how much the
   *  cruise clears the ground (ProfileLine). The Brief's line of the plan
   *  (where from and to, the airplane, the altitude, when) is not said
   *  again under it: it said the cruise twice and the card scrolled over
   *  it under the pinned head. */
  sub?: ReactNode;
  /** The flight rules, VFR or IFR, a segmented control at the top of the
   *  card's content, with no label of its own (the owner's "don't need the
   *  label flight rules"): back here from FPL's first row at the owner's
   *  word (2026-11-17: "No need for vfr/ifr, that can stay somewhere else,
   *  maybe in the profile?"); the head keeps its two buttons. */
  rules?: ReactNode;
  /** What the pilot's own altitude breaks, the engine's words with their
   *  rules (own_altitude_caution: over the airplane's service ceiling, the
   *  oxygen 14 CFR 91.211(a) asks: (a)(1) the crew past 30 minutes over
   *  12,500 ft MSL, (a)(2) the crew over 14,000, (a)(3) every occupant over
   *  15,000): said here under the head, where the
   *  Profile button's mark points, and in sight through a dry run, which
   *  puts the route's box and its altitude away. A warning, never a
   *  limit (the owner, 2026-10-23). */
  cautions?: string[];
  onClose: () => void;
  /** The side view, with its Dry run. */
  children: ReactNode;
}) {
  return (
    // Half way no taller than what is in sight of the card: the card's
    // scroller already ends at the screen's foot at half (CardStack's
    // END_AT_HALF takes the Drawer's snap offset off it), so the graph's
    // max-h-full is the room in sight as it is. Taking the offset off here
    // too took it twice and squashed the graph to a sliver, its slider's
    // knob 79 px off its tag (plan-cards-heads.spec:17, main's run
    // 47092831017).
    <div
      className="flex min-h-0 flex-1 flex-col px-4 pt-[var(--corner-inset,0.75rem)] print:hidden"
      data-testid="profile-card"
    >
      <CardHead name={name} sub={sub} nameTestId="profile-name" onClose={onClose} onShare="profile" closeTestId="profile-close" />
      {rules && <div className="mt-2 flex shrink-0 justify-center">{rules}</div>}
      {cautions.length > 0 && (
        <ul className={cn("mt-2 shrink-0 space-y-1 rounded-lg bg-caution-wash px-2.5 py-2 text-caution-ink", TEXT.detail)}>
          {cautions.map((reason) => (
            <li key={reason} className="flex gap-1.5">
              <TriangleAlert className="mt-0.5 size-3.5 shrink-0" aria-hidden />
              <span>{reason}</span>
            </li>
          ))}
        </ul>
      )}
      {/* As tall as the card has room for over the route's figures, no
          taller: held at 160, it ran under them where the name took two
          lines at the owner's larger text, the graph's foot behind the
          figures (the owner's screenshot); what it holds scrolls. Its
          skeleton as tall while the ground is fetched (MiniProfile). */}
      <div className="mt-3 flex min-h-0 flex-1 flex-col [&_[data-testid=mini-profile-skeleton]]:h-full [&_[data-testid=mini-profile]]:h-full">
        {children}
      </div>
    </div>
  );
}
