import Foundation
import Observation
import SwiftUI
import WingtipKit

/// The one search's state (the owner's one-search design, 2026-11-09):
/// what is typed and whether the search is up, and what it found as it
/// was typed, from the planner's existing searches -- fields and named
/// fixes (/api/airports/search with fixes), towns and addresses
/// (/api/places/search), an N-number in the FAA's registry
/// (/api/traffic/find), the planner's airplane types
/// (/api/aircraft-profiles) -- with the pilot's own airplanes
/// (Airplanes) and the Do rows (SearchActions). Nothing typed, the
/// fields nearest the airplane for the Nearest group. One per sheet, as
/// the root view keeps it (RootView), so a link, Siri and the map can
/// bring the search up.
@MainActor
@Observable
final class OneSearchModel {
    /// The field's prompt, the one word Search whatever the search is up
    /// for (the owner, 2026-11-20: "just say Search"; 2026-11-21, also
    /// while it asks for the destination or an airplane): a key so the
    /// string catalog gathers it and a second language translates it
    /// (Localizable.xcstrings).
    static let prompt: LocalizedStringKey = "Search"
    /// The field's prompt while Ask by voice listens, nothing said yet.
    static let speak: LocalizedStringKey = "Speak your question"

    /// What an airplane picked is for, where an Add asked the search for
    /// one (the owner, 2026-11-14; the web's searchPlaceholder): flown as
    /// the pilot's airplane, or kept in the Favorites, not opened.
    enum Keeping: Equatable {
        case yours, favorite
    }

    /// The Add the search is up for; nil for the search itself.
    var keeping: Keeping?
    /// The route's point the search is asked to pick (PointAsk): Add Stop,
    /// Change Stop or an end; nil for the search itself.
    var picking: PointAsk?

    /// The search up to pick a point of the route (Add a Stop, a point's
    /// ident tapped on FPL): its title over the suggestions, a tap on a
    /// field picking it.
    func ask(_ point: PointAsk) {
        text = ""
        clearFound()
        keeping = nil
        picking = point
        presented = true
    }

    var text = "" { didSet { if !text.isEmpty { askingDestination = false } } }
    /// The welcome put away: the field asks for the destination, not
    /// focused, so no keyboard comes up until the pilot taps it.
    var askingDestination = false
    /// The search up: the field focused and its suggestions in sight.
    var presented = false
    /// Why a line sent or said was not done, said under the field.
    var problem: String?
    var busy = false
    /// A route's departure waits on the airplane's position: said under
    /// the field, "Finding where you are…" (FieldRunner.waitForFix).
    var finding = false

    private(set) var airports: [AirportSuggestion] = []
    private(set) var fixes: [AirportSuggestion] = []
    private(set) var towns: [PlaceFound] = []
    private(set) var registered: AircraftRegistration?
    private(set) var types: [AircraftProfile] = []
    private(set) var nearest: [NearestAirport] = []
    /// The planner did not answer the last search: said in its place.
    private(set) var failed: String?
    /// The airports shown are this iPhone's packs', the planner not
    /// answering (PackSearch): said over them.
    private(set) var fromDevice = false
    /// The packs' fields, read once the planner first fails to answer.
    @ObservationIgnored private var keptFields: [AirportPin]?
    /// Every airport kept on this iPhone, read from the packs off the main actor.
    @concurrent
    private nonisolated static func allKept() async -> [AirportPin] { PackSearch.allKept() }
    @ObservationIgnored private var searching: Task<Void, Never>?

    var query: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The airplane types whose name, designator or type matches.
    var matchingTypes: [AircraftProfile] { AirplaneHits.types(query, in: types) }

    /// The pilot's own airplanes whose N-number or type matches.
    func ownMatching(_ records: [OwnAircraftRecord]) -> [OwnAircraftRecord] { AirplaneHits.own(query, in: records) }

    /// The N-number typed, where it is one (the engine's n_number,
    /// 14 CFR 47.15(b)) and not already one of the pilot's own.
    func typedTail(_ records: [OwnAircraftRecord]) -> String? { AirplaneHits.typedTail(query, own: records) }

    /// The Do rows for what is typed (SearchActions): Direct To the first
    /// open field found, never one NASR lists as closed (decision 0043).
    func actions(routed: Bool) -> [SearchAction] {
        SearchActions.list(for: query, routed: routed, firstIdent: airports.first { $0.closed == nil }?.ident ?? fixes.first?.ident)
    }

    /// Asked again as the text changes, once the typing stops: the fields
    /// and fixes, the towns and, for an N-number, the registry, together.
    func typed() {
        searching?.cancel()
        failed = nil
        let q = query
        guard q.count >= 2 else { clearFound(); return }
        let tailTyped = isNNumber(q)
        searching = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            async let found = Self.fields(q)
            // The geocoder is a request a word, not a letter: asked once the
            // typing has stopped, as the fields are.
            async let places = try? Planner.places(q)
            async let tail = tailTyped ? Self.registry(q.uppercased()) : nil
            let (answer, spots, registration) = await (found, places, tail)
            guard !Task.isCancelled, let self else { return }
            switch answer {
            case .success(let list):
                airports = list.filter { $0.kind != "fix" }
                fixes = list.filter { $0.kind == "fix" }
                fromDevice = false
            case .failure(let error):
                // With no planner, the airports kept on this iPhone that
                // match; the fixes, towns and registry need the planner.
                if keptFields == nil { keptFields = await Self.allKept() }
                guard !Task.isCancelled else { return }
                fixes = []
                do {
                    airports = try PackSearch.search(q, in: keptFields ?? [])
                    failed = Self.failedWords(error, kept: !airports.isEmpty)
                } catch let engine {
                    airports = []
                    failed = Self.failedWords(engine, kept: false)
                }
                fromDevice = !airports.isEmpty
            }
            towns = (spots ?? []).filter { $0.kind != "airport" }
            registered = registration
        }
    }

    /// What a failed search says: no connection said as such, with what
    /// the iPhone could still find.
    static func failedWords(_ error: any Error, kept: Bool) -> String {
        guard error is URLError else { return Problems.say("The search could not be done", error) }
        return kept ? "No connection: airports from the chart data on this iPhone only. Waypoints, towns and N-numbers need a connection."
            : "No connection: the search needs one, and no airport kept on this iPhone matches."
    }

    private nonisolated static func fields(_ q: String) async -> Result<[AirportSuggestion], any Error> {
        do { return .success(try await Planner.search(q, fixes: true)) } catch { return .failure(error) }
    }

    private nonisolated static func registry(_ tail: String) async -> AircraftRegistration? {
        (try? await Planner.registered(tail)) ?? nil
    }

    private func clearFound() {
        airports = []; fixes = []; towns = []; registered = nil; fromDevice = false
    }

    /// The planner's airplane types, asked once.
    func loadTypes() async {
        guard types.isEmpty, let all = try? await Planner.aircraftProfiles() else { return }
        types = all
    }

    /// The fields nearest the airplane, for the Nearest group.
    func findNearest(_ fix: OwnShip.Fix?) async {
        guard let at = fix?.coordinate else { return }
        // With no planner, the packs' fields (PackFields), nearest first.
        if let found = try? await Planner.nearestOrPacks(lat: at.latitude, lon: at.longitude, limit: 25) { nearest = found.fields }
    }

    /// The search put away, what was typed with it.
    func close() {
        presented = false
        askingDestination = false
        keeping = nil
        picking = nil
        text = ""
        clearFound()
    }
}
