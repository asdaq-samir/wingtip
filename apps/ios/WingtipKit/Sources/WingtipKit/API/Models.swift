import Foundation

// The planner's answers the app reads (services/planner/openapi.json,
// app.schemas). Most are generated from the document into
// WingtipAPI/PlannerAPI (scripts/build/api-models-apps.sh, the API
// prefix), as the web's types are, so a field the planner renames fails
// the build rather than a screen; the names the app has always used are
// typealiases of them here, with what the app adds as extensions. Every
// property is the document's in camel case, its key the document's own;
// a field the document marks nullable or leaves out is optional.
//
// Still by hand: ProcedurePick, which is the app's own. AirportPin and
// AheadAlert, which the engine also writes from the cycle packs on the
// phone (Engine/InView.swift, Engine/Ahead.swift), are the planner's
// schemas, read the same way from either.

/// Which chart the map draws and where its tiles are, and each kind of
/// FAA chart with the zooms it has tiles for.
public typealias ChartInfo = APIChartInfo
public typealias ChartLayer = APIChartLayer

/// A field in the map's view (AirportPin): `primaryOf` the class of
/// airspace (B, C or D) it is the primary airport of (O'Hare for Chicago's
/// Class B, not Midway), for which mark to keep where two would collide;
/// `towered` whether it has a control tower (NASR APT_BASE's TWR_TYPE_CODE),
/// blue on the sectional and every other field magenta (FAA Aeronautical
/// Chart User's Guide, VFR Terms and Symbols, Airports), nil where the
/// answer does not say. The map's own list's (/api/airports/in-view), so
/// a reporting field carries its METAR's parts the marks draw (`weather`,
/// PinWeather); the packs' answer has none.
public typealias AirportPin = APIAirportInView

extension AirportPin {
    /// The fields the map draws, as the web app's AirportsLayer does: the
    /// armed services' (NASR's military, landed at only with the
    /// service's permission) only when asked for, the private ones
    /// (APT_BASE's facility use PR, only with the owner's) unless put
    /// away (the owner, 2026-10-27). Joint-use fields always.
    public static func shown(_ pins: [AirportPin], military: Bool, privateFields: Bool) -> [AirportPin] {
        pins.filter { (military || $0.military != "military") && (privateFields || $0.isPrivate != true) }
    }
}

/// A field near a point, nearest first: its distance and bearing from
/// there, worked out by the planner.
public typealias NearestAirport = APINearestAirport

extension NearestAirport: Identifiable {
    public var id: String { ident }
}

/// One airplane the receivers hear, as sent: its transponder's code
/// 7500, 7600 and 7700 said in words on its card (AIM 6-2-2, 6-3-4,
/// 6-4-2); and the answer they come in.
public typealias TrafficAircraft = APITrafficAircraft
public typealias TrafficAnswer = APITraffic

/// A field found by ident or name.
public typealias AirportSuggestion = APIAirportSuggestion

extension AirportSuggestion: Identifiable {
    public var id: String { ident }
}

/// A METAR as the planner reads it, with the report as sent; the
/// forecast model's weather at a field with no report.
public typealias Metar = APIMetar
public typealias ModelledWeather = APIModelledWeather

/// A runway, the wind on its better end, a field's frequencies, and the
/// traffic pattern's altitude: the FAA's where it publishes one, else AC
/// 90-66C's 1,000 ft over the field.
public typealias Runway = APIRunway
public typealias RunwayWind = APIRunwayWind
public typealias Frequency = APIFrequency
public typealias TrafficPattern = APITrafficPattern

/// One of the planner's airplane types and the handbook figures it flies
/// on (data/aircraft/*.json).
public typealias AircraftProfile = APIAircraftProfile

/// A checkpoint off the chart along the route, ranked by the chart model
/// (Candidate): the selected ones are the nav log's fixes.
public typealias Checkpoint = APICandidate

extension Checkpoint: Identifiable {}

/// The ground and the airspace under the route's line; an airspace's
/// `class` (B, C, D) is airspaceClass, the name Swift leaves free.
public typealias RouteProfile = APIRouteProfile
public typealias ProfileGround = APIProfileGround
public typealias ProfileAirspace = APIProfileAirspace

extension ProfileAirspace: Identifiable {
    public var id: String { "\(name)-\(fromNm)" }
}

/// The briefing for a route: what a flight service briefer says, in the
/// planner's order. Every judgment in it is the planner's; the app shows
/// it and computes none. Where and when the flight meets each hazard is
/// its onRoute (BriefLegs.swift).
public typealias Briefing = APIBriefing
public typealias Hazard = APIHazard
public typealias GAirmet = APIGAirmet
public typealias Pirep = APIPirep
public typealias Forecast = APIForecast
/// A TAF station near the route: the worst it forecasts over the whole
/// flight (`ceilingFt`, `visibilitySm`), and when the flight gets there.
public typealias ForecastStation = APIForecastStation
public typealias RouteTfr = APIRouteTfr

extension RouteTfr: Identifiable {
    public var id: String { notamId }
}

/// One thing ahead of the airplane (AheadAlert, wingtip.alerts): airspace, a
/// special-use area or a TFR its track goes into in the next five
/// minutes, or the ground or an obstacle it comes within 500 ft of in the
/// next minute. The planner's judgment; the app says it.
public typealias AheadAlert = APIAheadAlert

extension AheadAlert: Identifiable {}

/// The ways to fly a route, as Maps offers its routes (RouteOptions,
/// wingtip.route_options): the direct line and the ways round what it meets
/// -- storms, weather under minimums, terrain over the ceiling, TFRs --
/// each with its stops, its time, its fuel and what it still crosses.
/// Every judgment in it is the planner's. A way's `crosses` and
/// `marginal` index into the hazards; a chip of the route line, as the
/// planner words and orders it for the web app and the phone alike, has
/// `key` "none" for the route as typed, "fuel" for it with its fuel
/// stops, else the way's kinds.
public typealias RouteOptions = APIRouteOptions
public typealias RouteOption = APIRouteOption
public typealias RouteChip = APIRouteChip
public typealias RouteHazard = APIRouteHazard

extension RouteOption: Identifiable {
    public var id: String { kind + ":" + stops.joined(separator: ",") }
}

extension RouteChip: Identifiable {
    public var id: String { key + ":" + stops.joined(separator: ",") }
}

/// A field's instrument procedures from the FAA's CIFP (wingtip.procedures):
/// departures, arrivals and approaches, each with its transitions, for
/// the pull-downs the route's fields get.
public typealias ProcedureList = APIProcedureList
public typealias ProcedureSummary = APIProcedureSummary

extension ProcedureSummary: Identifiable {}

/// A procedure picked for a field of the route, as the planner takes it
/// (web lib/procedures proceduresParam): `ident:id[:transition]`.
public nonisolated struct ProcedurePick: Codable, Equatable, Sendable, Identifiable {
    public let ident: String
    public let id: String
    public var kind: String
    public var name: String
    public var transition: String?

    /// As the planner reads it, "KORD:WYNDE3:ZZIPR".
    public func param() throws -> String { try Self.text([self]) }

    /// Picks as the planner reads them (PlanQuery.procedures), each fix
    /// flown direct, by "FIELD:PROCEDURE" in `direct`, after a fourth
    /// colon: "KELD:I22::BXCMB". The engine's `procedures_write`, as the
    /// web app writes its address; thrown where it cannot.
    public static func text(_ picks: [ProcedurePick], direct: [String: String] = [:]) throws -> String {
        try Engine.proceduresWrite(picks: picks.map {
            .init(ident: $0.ident, id: $0.id, transition: $0.transition, direct: direct["\($0.ident):\($0.id)"])
        })
    }

    public init(ident: String, id: String, kind: String, name: String, transition: String? = nil) {
        self.ident = ident
        self.id = id
        self.kind = kind
        self.name = name
        self.transition = transition
    }
}

/// A field's card: its weather, runways, frequencies and pattern, where
/// it is on the ground, its FAA pages, its radio's notes, a nearby report
/// (AirportExtras.swift says the rest).
public typealias AirportPlace = APIAirportPlace
