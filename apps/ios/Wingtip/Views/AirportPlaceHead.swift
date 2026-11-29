import SwiftUI
import WingtipKit

/// The airport card's head, as the place card of Apple's Maps on iOS 27
/// lays one out (the owner's screenshot of 2026-11-09: a screenshot means
/// ours should show this): the field's picture fading into the card's
/// material, its ident on a tile over the fade, the name large and
/// centred with what and where it is under it, a row of four actions --
/// its kind's (design/card-actions.json), Fly Here filled, with the
/// flight's time there when it is the plan's destination -- and a row of
/// four facts. Every figure is the planner's
/// or the engine's, as sent; none is worked out here.
struct AirportPlaceHead: View {
    @Environment(AirportShelf.self) private var shelf
    let place: AirportPlace
    let photos: AirportPhotos?
    @Binding var shown: ShownPicture?
    /// NASR's fuels for sale, for the facts' Fuel; nil until they come.
    var fuel: [String]?
    @Environment(Plan.self) private var plan
    @Environment(OwnShip.self) private var ownShip
    @Environment(Charts.self) private var charts
    @Environment(\.showPlan) private var showPlan
    @Environment(\.dismiss) private var dismiss
    /// The card at its full height (CardDetent): the picture shows then
    /// alone, as Maps' does, and comes in as the sheet is pulled up.
    @Environment(\.cardExpanded) private var expanded
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @Environment(FieldNotams.self) private var notams
    @ScaledMetric(relativeTo: .title) private var tile = 84.0

    var body: some View {
        VStack(spacing: WingtipSpace.md) {
            if expanded {
                picture
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    // The picture fades into the card's material, as Maps' does.
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .bottom) { identTile.offset(y: tile / 2) }
                    .padding(.bottom, tile / 2)
                    .accessibilityHidden(true)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
            titles
            let distance = Result { try AirportDistance.of(lat: place.lat, lon: place.lon, ident: place.ident,
                                                           fix: ownShip.coarseCoordinate, departure: plan.course?.departure) }
            actions(distance: try? distance.get())
            // A failure is said under the facts, so a missing distance is not read as none.
            AirportFacts(place: place, distance: try? distance.get(), fuel: fuel)
            ProblemLine(distance, "The distance").padding(.horizontal, WingtipSpace.lg)
        }
        .padding(.bottom, WingtipSpace.md)
        // Half way the name starts under the bar, no room kept for a
        // large title (IOS-10), so the facts sit above the toolbar.
        .padding(.top, expanded ? 0 : WingtipSpace.sm)
        .animation(.default, value: expanded)
    }

    /// The field from the ground, else from the air; with neither, the
    /// chart round the field, never a stock picture.
    @ViewBuilder private var picture: some View {
        if let path = photos?.photo?.url ?? photos?.aerialUrl {
            RemotePicture(path: path)
        } else if let template = charts.template {
            let at = KeepRoute.tile(lat: place.lat, lon: place.lon, zoom: 10)
            AsyncImage(url: template.url(z: at.z, x: at.x, y: at.y)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                WingtipInk.inactiveFill
            }
        } else {
            WingtipInk.inactiveFill
        }
    }

    /// The field's ident on its own white tile, as Maps' logo tile: the
    /// ident in the sectional's towered blue or untowered magenta (FAA
    /// Chart User's Guide, Airports), its edge in its weather's colour
    /// where it reports (FlightCategory's token colours).
    private var identTile: some View {
        let category = AirportHead.category(place)?.category
        return Text(place.ident)
            .font(.title2.weight(.bold).monospaced())
            .foregroundStyle(Color(uiColor: place.towered ? WingtipColor.Chart.towered : WingtipColor.Chart.untowered))
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(WingtipSpace.sm)
            .frame(width: tile, height: tile)
            .background(.white, in: RoundedRectangle(cornerRadius: WingtipRadius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: WingtipRadius.card, style: .continuous)
                .strokeBorder(category.map { Color(uiColor: FlightCategory.mark($0)) } ?? .clear, lineWidth: 3))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }

    private var titles: some View {
        VStack(spacing: WingtipSpace.xs) {
            // The name grows to the hero size with the picture, as Maps'
            // title does at full height; half way it is a card's.
            Text(place.name)
                .font(expanded ? WingtipType.hero : WingtipType.card)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                // The UI tests' sign the card is up (WingtipUITests/FlowTests).
                .accessibilityIdentifier("airport-card-head")
                .appEntityIdentifier(SiriSaw.airport(place.ident))
            // What it is and where, a tap from Apple's Maps, as Maps'
            // subtitle opens the place's whereabouts.
            Link(destination: AirportCard.mapsLink(place)) {
                HStack(spacing: WingtipSpace.xxs) {
                    Text(Self.subtitle(place))
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .accessibilityHint("Opens it in Maps")
            // Its elevation, and the airspace it lies in.
            let facts = [place.elevationFt.map { "Elev \(Format.altitude($0))" }, place.airspaceClass.map { "Class \($0)" }].compactMap { $0 }
            if !facts.isEmpty {
                Text(facts.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityLabel([place.elevationFt.map { "elevation \(SpokenFigures.feet($0))" }, place.airspaceClass.map { "Class \($0)" }]
                        .compactMap { $0 }.joined(separator: ", "))
            }
            // Closed, from NASR (decision 0043), then who may land here and
            // how far its figures are to be trusted, each the engine's words.
            if let closed = place.closed {
                StatusBadge(.closed, words: closed).accessibilityIdentifier("airport-card-closed")
            }
            let use = FieldUse.cardUse(place)
            if case .success(let words?) = use {
                Text(words).font(.subheadline).foregroundStyle(WingtipInk.caution).accessibilityIdentifier("airport-card-use")
            }
            ProblemLine(use, "Who may land here")
            let data = FieldUse.cardData(place)
            if case .success(let words?) = data { Text(words).font(.subheadline).foregroundStyle(.secondary) }
            ProblemLine(data, "Where its figures come from")
            // A NOTAM in force that closes the field, or a TFR near it, its
            // badge under the name, a tap opening it (the owner, 2026-11-11:
            // "tapping the affected thing should show the notam").
            if let mark = notams.marks.field {
                Button { notams.opened = mark.open } label: { NotamMarkBadge(mark: mark) }
                    .buttonStyle(.plain)
                    .hitArea()
                    .accessibilityHint("Opens its NOTAM")
            }
            KeptAgeLine(kind: .airports, key: place.ident)
        }
        .padding(.horizontal, WingtipSpace.lg)
    }

    /// "Towered airport · Oshkosh, WI": the field's kind and its town.
    static func subtitle(_ place: AirportPlace) -> String {
        let region = place.region.map { $0.hasPrefix("US-") ? String($0.dropFirst(3)) : $0 }
        let town = [place.municipality, region].compactMap { $0 }.joined(separator: ", ")
        let kind = place.towered ? "Towered airport" : "Non-towered airport"
        return town.isEmpty ? kind : "\(kind) · \(town)"
    }

    /// Four equal actions and no more, the first filled, its kind's
    /// (design/card-actions.json, the web's PlaceActions; the owner,
    /// 2026-11-11: "fly here, add stop, call and address ... no need for
    /// other buttons", Favorite in Address's place since): Fly Here, with
    /// the time there -- the planner's where this is the plan's
    /// destination, else the engine's estimate from the airplane's cruise
    /// ("≈ 38m", the owner's C1, 2026-11-14) -- and Depart From held under
    /// it as its menu; Add Stop, Call (the FAA's phone for the field,
    /// greyed where it lists none) and Favorite. Where the field cannot be
    /// a stop now (on the route already, closed), Address, the field in
    /// Maps, is last in Add Stop's place rather than a greyed tile (the
    /// owner, 2026-11-20). A field NASR lists as closed is never offered
    /// to land at (decision 0043): Fly Here is greyed.
    private func actions(distance: AirportDistance?) -> some View {
        let kind = Self.actionKind(stopOff: place.closed != nil || !plan.canAddStop(place.ident))
        return HStack(spacing: WingtipSpace.sm) {
            ForEach(kind.actions, id: \.self) { action in
                tile(action, distance: distance).accessibilityIdentifier(Self.identifier(action))
            }
        }
        .glassGroup(spacing: WingtipSpace.sm)
        .padding(.horizontal, WingtipSpace.lg)
        // Four across the phone, a glyph over a word, to the second
        // accessibility size, where the words would no longer fit.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// The row's kind: Address in Add Stop's place where the field cannot
    /// be a stop now.
    static func actionKind(stopOff: Bool) -> CardKind {
        stopOff ? .airportStopOff : .airport
    }

    /// Each tile's name for the UI tests, the web's test id for the same tile.
    static func identifier(_ action: CardAction) -> String {
        switch action {
        case .flyHere: "fly-here"
        case .addStop: "place-add-stop"
        case .call: "place-call"
        case .favorite: "place-favorite"
        case .address: "place-address-action"
        default: action.rawValue
        }
    }

    /// One tile's wiring: what a tap does, and whether it can be done now.
    @ViewBuilder private func tile(_ action: CardAction, distance: AirportDistance?) -> some View {
        switch action {
        case .flyHere: flyHere(distance: distance)
        case .addStop:
            Button { plan.addStop(place.ident); done() } label: {
                ActionFace(systemImage: action.systemImage, title: action.title)
            }
            .glassButton()
            .accessibilityLabel(action.title)
        case .call:
            Group {
                let face = ActionFace(systemImage: action.systemImage, title: action.title)
                if let call = place.phone.flatMap({ URL(string: "tel:" + $0.filter { !$0.isWhitespace }) }) {
                    Link(destination: call) { face }
                } else {
                    Button {} label: { face }.disabled(true)
                }
            }
            .glassButton()
            .accessibilityLabel(place.phone.map { "\(action.title) \($0)" } ?? "\(action.title): no phone listed")
        case .favorite:
            let kept = shelf.isFavorite(place.ident)
            Toggle(isOn: Binding(get: { kept }, set: { _ in shelf.toggleFavorite(KeptAirport(place), undo: undoManager) })) {
                ActionFace(systemImage: kept ? "\(action.systemImage).fill" : action.systemImage, title: action.title,
                           symbolColour: kept ? Color(uiColor: WingtipColor.Brand.taxiwayYellow) : nil)
            }
            .toggleStyle(.button)
            .glassButton()
            .accessibilityLabel(kept ? Wording.removeFromFavorites : Wording.addToFavorites)
        case .address:
            Link(destination: AirportCard.mapsLink(place)) {
                ActionFace(systemImage: action.systemImage, title: action.title)
            }
            .glassButton()
            .accessibilityLabel("\(action.title) in Maps")
        default: EmptyView()
        }
    }

    /// Fly Here, its time there on it where one is known, Depart From
    /// held under it.
    private func flyHere(distance: AirportDistance?) -> some View {
        let here = plan.dest == place.ident
        let tas = plan.airplaneChosen ? plan.figures.cruiseTasKt ?? plan.altitude?.aircraft?.cruiseTasKt : nil
        let estimate = here ? nil : distance?.minutes(cruiseTasKt: tas)
        let ete = here ? plan.totals?.eteMin.map(Format.duration) : estimate.map { "≈ \(Format.duration($0))" }
        let spoken = here ? ete : estimate.map { minutes in
            "about \(SpokenFigures.minutes(minutes)) at \(SpokenFigures.knots(tas ?? 0)), no wind"
        }
        return Menu {
            Button { plan.departFrom(place.ident); done() } label: {
                Label(CardAction.departFrom.title, systemImage: CardAction.departFrom.systemImage)
            }
        } label: {
            ActionFace(systemImage: CardAction.flyHere.systemImage, title: ete ?? CardAction.flyHere.title)
        } primaryAction: {
            Task { await plan.flyHere(place.ident, near: ownShip.fix); done() }
        }
        .glassProminentButton()
        .disabled(place.closed != nil)
        .accessibilityLabel(spoken.map { "\(CardAction.flyHere.title), \($0)" } ?? CardAction.flyHere.title)
        .accessibilityHint("Hold for Depart From")
    }

    /// The card put away where it is a sheet, and the plan shown.
    private func done() {
        if let showPlan { showPlan() } else { dismiss() }
    }
}

/// An action's face, as Maps draws one: the glyph over its word, the
/// button's whole width.
struct ActionFace: View {
    let systemImage: String
    let title: String
    /// The glyph's own colour, where it says a state (a Favorite's star).
    var symbolColour: Color?

    var body: some View {
        VStack(spacing: WingtipSpace.xxs) {
            Image(systemName: systemImage).font(.title3).foregroundStyle(symbolColour.map(AnyShapeStyle.init) ?? AnyShapeStyle(.foreground))
            // One size for every tile's words, wrapping to a second line at
            // the larger text sizes rather than one tile's shrinking (IOS-18).
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
    }
}

/// The field's facts in the sideways strip under its actions (the owner's
/// C1, 2026-11-14; the web's PlaceFacts), each where the card's data has
/// it, in this order:
/// - Weather: the flight category (the planner's from the report, AIM
///   7-1-7) as its badge, its own or, marked "≈", the model's or a near
///   station's.
/// - Wind: the report's, true, as METAR winds are (FAA JO 7900.5).
/// - Longest: the longest runway open, closed ones (NASR's or a NOTAM's)
///   left out; "Runway" where there is one.
/// - Elevation: NASR's field elevation, feet MSL.
/// - Distance: from the airplane, else from the route's departure, the
///   engine's great circle (AirportDistance).
/// - Fuel: NASR's fuel types for sale, in the engine's names (fuel_names).
struct AirportFacts: View {
    let place: AirportPlace
    let distance: AirportDistance?
    let fuel: [String]?
    @Environment(FieldNotams.self) private var notams

    var body: some View {
        let chip = AirportHead.category(place)
        let wind = place.metar.flatMap { $0.windSpeedKt != nil ? $0 : nil }
        let open = place.runways.enumerated().filter { i, r in !r.closed && notams.marks.runway[i]?.unusable != true && r.lengthFt != nil }.map(\.element)
        let longest = open.compactMap(\.lengthFt).max()
        FactStrip {
            if let chip {
                FactCell(label: "Weather") { CategoryBadge(category: chip.category, approximate: !chip.own) }
            }
            if let wind {
                FactCell("Wind", AirportWords.windLine(dirTrueDeg: wind.windDirTrueDeg, speedKt: wind.windSpeedKt, gustKt: wind.windGustKt))
            }
            if let longest {
                FactCell(open.count > 1 ? "Longest" : "Runway", Format.altitude(Double(longest)), spoken: SpokenFigures.feet(Double(longest)))
            }
            if let elevation = place.elevationFt {
                FactCell("Elevation", Format.altitude(elevation), spoken: SpokenFigures.feet(elevation))
            }
            if let distance {
                FactCell(distance.caption, Format.distance(distance.nm, decimals: 0), spoken: distance.spoken)
            }
            if let fuel, !fuel.isEmpty {
                FactCell("Fuel", AirportWords.fuelNames(fuel))
            }
        }
        .accessibilityIdentifier("place-facts")
    }
}

extension EnvironmentValues {
    /// Whether a card is at its full height: its sheet at the large
    /// detent (CardHost), or a card with no
    /// detents (the iPad's inspector, a page pushed), which is always.
    @Entry var cardExpanded = true
}

/// What the card's head says of a field's weather: its colour -- its own
/// report's, or with none the modelled one or a near station's, marked
/// "≈".
enum AirportHead {
    /// The category the chip shows, and whether it is the field's own.
    static func category(_ place: AirportPlace) -> (category: String, own: Bool)? {
        if let own = place.metar?.flightCategory { return (own, true) }
        if place.metar == nil, let modelled = place.modelledWeather?.flightCategory { return (modelled, false) }
        if place.metar == nil, let near = place.nearbyMetar, near.near, let category = near.metar.flightCategory { return (category, false) }
        return nil
    }
}
