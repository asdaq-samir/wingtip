import { useEffect, useRef, useState } from "react";
import { useAddress } from "../../lib/address";
import { closeAirplaneProfile } from "../../lib/airplane/profileStore";
import { useTailLookup } from "../../lib/airplane/lookup";
import { profileOfRegistered } from "../../lib/aircraftChoice";
import { reported, track, useTracking } from "../../lib/map/position/tracking";
import { usePreferences } from "../../lib/preferences";
import { NO_CONNECTION } from "../../lib/problems";
import { shareOrCopy } from "../../lib/share";
import { liveFacts, useFlightLive } from "../traffic/lazy";
import { useAirplaneProfile } from "./useAirplaneProfile";
import { useCardTabs } from "../../lib/cardTab";
import { planeLink } from "../../lib/flightLink";

/** The airplane card's tabs, in the bar's order. */
export type AirplaneTab = "info" | "flights";

/**
 * The one airplane card's view model (MVVM; the owner's design of
 * 2026-11-26, which merged the airplane card and the traffic card): opened
 * by its N-number (`tail`: the one search, a link's `airplane=`, any
 * N-number's ⓘ) or by its ICAO address (`hex`: traffic on the map, a
 * link's `flight=`), each finding the other -- the registry gives an
 * N-number's address, adsb.lol's detail an address's US registration -- so
 * an airplane is one card however it is opened. Its flight in the air is
 * useFlightLive's, its record, flights and figures useAirplaneProfile's.
 */
export function useAirplaneCardModel({
  tail: openTail,
  hex: openHex,
  figures,
}: {
  tail: string | null;
  hex: string | null;
  /** Opened on Figures (lib/airplane/profileStore). */
  figures: boolean;
}) {
  const [, setAddress] = useAddress();
  // Its ICAO address: the one it was opened by, else the registry's for its N-number.
  const registry = useTailLookup(openTail, false);
  const hex = openHex ?? registry.hex;
  const live = useFlightLive(hex);
  // Its N-number: the one it was opened by, else its US registration from the flight's detail.
  const tail = openTail ?? live.tail;
  const profile = useAirplaneProfile(tail ?? "", hex);
  const { card } = profile;
  // Opened by its N-number while the live find has it in the air: tracked,
  // as traffic tapped on the map is, so the card shows its flight -- without
  // the map moving to it, which Track asks for. Once a card, so a Track let
  // go or a tap elsewhere on the map is not undone.
  const tracked = useRef(false);
  const flyingPlane = card.flyingPlane;
  const trackedHex = useTracking((s) => s.hex);
  useEffect(() => {
    if (!flyingPlane) return;
    // Tracked already (opened by its address: traffic, a link, a search's
    // hit) and not in the map's traffic -- an airliner out of its range --
    // the live find's report is its latest (an older one is let go,
    // `reported`): Track can then bring it into view and follow it, the
    // map's poll asked where it is (TrafficGl; the planner watches an open
    // card's airplane its trace has lost), and its call sign asks its
    // route. N237AK at FL373 had "In the air" and a Track that did nothing
    // (the owner's iPhone, 2026-11-28).
    if (trackedHex === flyingPlane.hex) {
      reported({ plane: flyingPlane, at: Date.now() - (flyingPlane.seen_s ?? 0) * 1000 });
      return;
    }
    if (openHex || tracked.current) return;
    tracked.current = true;
    track(flyingPlane.hex, flyingPlane);
    useTracking.setState({ follow: false });
    void setAddress({ flight: flyingPlane.hex, past: null });
  }, [openHex, flyingPlane, setAddress, trackedHex]);
  const airborne = !!live.plane || !!flyingPlane;
  const following = useTracking((s) => s.follow) && !!live.plane;
  // Fly This only for an airplane the planner can fly: one whose make and
  // model the engine has a handbook for (registered_profile), or the
  // pilot's own (their list, the plan's airplane) -- not any the registry
  // holds, which offered an A321's Fly This and Figures (the owner's
  // screenshot, 2026-11-26, N606FR).
  const flyable = !!tail && ((!!card.record && profileOfRegistered(card.record) !== null) || profile.owned || profile.flying);
  // Its Figures, a card of their own over this one from the fourth button
  // (the owner, 2026-11-26: "we don't need a tab bar"; "It should be the
  // fourth button above"), open from the start where they were asked for:
  // the plan's N-number's ⓘ, a figure asked for.
  const [figuresAsked, setFiguresOpen] = useState(figures);
  const figuresOpen = figuresAsked && flyable;
  // Its two tabs, Info first (the owner, 2026-11-27: "let's have two tabs,
  // info and flights. by default info opens, and then flights are fetched
  // in the background": useAirplaneCard asks for its flights as the card
  // opens), each opening at its own top (useTabScroll).
  // Kept for the airplane while the page is open (useCardTabs), so back
  // from Figures, a card over it, it is on the tab it was left on.
  const { tab, pick, top: setTop } = useCardTabs<AirplaneTab>(`airplane:${openHex ?? openTail ?? ""}`, "info");
  const kept = card.kept ?? live.kept;
  const starred = usePreferences((s) => !!kept && s.favoriteAircraft.some((a) => a.hex === kept.hex));
  const title = tail ?? live.name;
  const callsign = live.plane?.callsign?.trim() || null;
  const registration = live.detail?.registration ?? live.plane?.registration ?? null;
  const close = () => {
    closeAirplaneProfile();
    track(null);
    void setAddress({ flight: null, past: null });
  };
  // Its slices, each read by the parts that need it (AirplaneSlices): the
  // head's, the actions', and the tabs' and the cards over it.
  const head = {
    title,
    /** Under its name: its call sign while it flies, what it is, and a foreign registration. */
    sub:
      [
        airborne && callsign !== title ? callsign : null,
        card.line ?? live.model ?? profile.type,
        !tail && registration !== title ? registration : null,
      ]
        .filter(Boolean)
        .join(" · ") || "Type not known",
    /** The card's link, its N-number's where it has one, shared where the device can, copied where not. */
    share: () =>
      void shareOrCopy(planeLink({ hex, tail, name: title ?? hex ?? "" })).catch(() => {
        /* put away, or not allowed: nothing to say */
      }),
    close,
  };
  const actions = {
    airborne,
    following,
    /** A position known now, the map's traffic's or the live find's: Track can keep it in sight. */
    trackable: !!live.plane,
    /** Its flight's ends, for Alerts' takes-off and lands. */
    from: live.fromField,
    to: live.toField,
    follow: (on: boolean) => useTracking.setState({ follow: on }),
    flyable,
    /** The plan's airplane already. */
    flying: profile.flying,
    fly: () => {
      profile.fly();
      close();
    },
    kept,
    starred,
    toggleFavorite: () => {
      if (kept) usePreferences.getState().toggleFavoriteAircraft(kept);
    },
    openFigures: () => setFiguresOpen(true),
  };
  const nav = {
    tab,
    pick,
    setTop,
    figuresOpen,
    closeFigures: () => setFiguresOpen(false),
    /** One of its past flights' cards, its replay and debrief, over this one (PastFlightCard, `?flight=&past=`). */
    openPast: (id: number) => {
      if (hex) void setAddress({ flight: hex, past: id, place: null, at: null, near: null, nearAt: null, nearName: null });
    },
    /** A field's card over this one: an end of its flight tapped. */
    openAirport: (ident: string) => void setAddress({ place: ident, at: null }),
  };
  // What the facts strip and the pictures draw of its flight, each part
  // apart: handed the whole flight (`live`, a new object at each 5-second
  // report), the strip, its carousel and the pictures were drawn again at
  // every report for as long as the card was open.
  const facts = liveFacts(hex, { detail: live.detail, planeType: live.plane?.type ?? null, registered: live.registered }, !tail);
  const pictures = {
    name: live.name,
    trail: live.trail,
    latest: live.latest,
    trackDeg: live.plane?.track_deg ?? null,
    from: live.fromField,
    to: live.toField,
    note: live.sketchNote,
  };
  // Opened by its N-number and its record could not be had, nor is it
  // heard in the air: the card says why where its tabs would be, with Try
  // again (CardUnhad), as the airport card does; it had no such state.
  const unhad =
    openTail && !openHex && registry.failed && !live.plane
      ? {
          line: registry.offline ? NO_CONNECTION : "Could not be looked up",
          retry: { fetching: registry.fetching, onRetry: registry.retry, testId: "airplane-retry" },
        }
      : null;
  return {
    unhad,
    /** Its record, flights and figures (useAirplaneProfile). */
    profile,
    card,
    live,
    hex,
    tail,
    /** The model its POH may be linked for (features/documents' PohRow): the
     *  registry's make and model, else its profile's type. */
    pohModel: [card.record?.manufacturer, card.record?.model].filter(Boolean).join(" ") || profile.type,
    head,
    actions,
    nav,
    facts,
    pictures,
  };
}

type AirplaneCardModel = ReturnType<typeof useAirplaneCardModel>;

/** The slices of the airplane card's view model a part reads, by name, as
 *  FPL's PlanSlices: `m: AirplaneSlices<"head" | "nav">`. */
export type AirplaneSlices<K extends keyof AirplaneCardModel> = Pick<AirplaneCardModel, K>;
