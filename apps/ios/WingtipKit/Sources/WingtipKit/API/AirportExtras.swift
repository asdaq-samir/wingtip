import Foundation
import PlannerAPI

// The planner's answers an airport's card and the map read beyond the
// card itself, generated from services/planner/openapi.json
// (WingtipAPI/PlannerAPI): the names the app uses are typealiases
// here, with what it adds as extensions.

/// The nearest station's report, for a field with none of its own
/// (NearbyMetar, wingtip.weather.nearest_report): within 30 nm, `near` where
/// within the ten statute miles a report is said of.
public typealias NearbyMetar = APINearbyMetar

/// One of a field's charts in the d-TPP (TerminalChart, wingtip.publications):
/// `kind` the FAA's chart code -- APD the airport diagram, HOT its hot
/// spots, LAH land and hold short, IAP an approach, DP and ODP a
/// departure, STR an arrival, MIN the takeoff or alternate minimums --
/// `name` its title as the FAA prints it, `url` its PDF.
public typealias TerminalChart = APITerminalChart

extension TerminalChart: Identifiable {
    public var id: String { url }
}

/// A runway's end (RunwayEnd): its true heading, and the side its traffic
/// pattern turns to.
public typealias RunwayEnd = APIRunwayEnd

/// The pictures behind the card's diagram (AirportPhotos): the USGS's
/// aerial of every field, and a free photo from the ground where
/// Wikipedia has one, with its photographer and licence.
public typealias GroundPhoto = APIGroundPhoto
public typealias AirportPhotos = APIAirportPhotos

/// A place to eat, sleep or hire a car near a field (NearbyPlace,
/// Overture Maps via wingtip.nearby).
public typealias NearbyPlace = APINearbyPlace

extension NearbyPlace: Identifiable {
    public var id: String { "\(name)-\(lat)-\(lon)" }
}

/// What a field offers a pilot who lands there (AirportServices): from
/// its Chart Supplement entry the fuel, fees, parking, repair and oxygen,
/// and from Overture the places within five miles. `nearbyUnavailable`
/// where Overture could not be read, which is not the same as nothing near.
public typealias AirportServices = APIAirportServices

/// 91.155's VFR weather minimums for a band, by day or by night
/// (VfrMinimums), as the planner reads them for the class and height.
public typealias VfrMinimums = APIVfrMinimums
public typealias DayNightMinimums = APIDayNightMinimums

/// One class of airspace over a point, floor to ceiling in feet MSL
/// (AirspaceBand), with what it takes to go in, in the planner's words;
/// its `class`, A to G, is airspaceClass.
public typealias AirspaceBand = APIAirspaceBand

extension AirspaceBand: Identifiable {
    public var id: String { "\(floorFt)-\(airspaceClass)" }
}

/// A Class B's Mode C veil the point is in (ModeCVeil).
public typealias ModeCVeil = APIModeCVeil

/// The point named off its nearest fix, "VPBNG/095/14.2" (PointOffFix,
/// wingtip.fixes.frd_near).
public typealias PointOffFix = APIPointOffFix

/// A special-use area over the point (SpecialUse), as the FAA's file has it.
public typealias SpecialUse = APISpecialUse

extension SpecialUse: Identifiable {
    public var id: String { name }
}

/// A TFR over the point now or to come (TfrHere).
public typealias TfrHere = APITfrHere

extension TfrHere: Identifiable {
    public var id: String { notamId }
}

/// The airspace over a point the pilot held a finger on (AirspaceAt).
public typealias AirspaceAt = APIAirspaceAt

/// A town, a street address or an airport found by what was typed
/// (PlaceFound, the Census geocoder through the planner).
public typealias PlaceFound = APIPlaceFound

extension PlaceFound: Identifiable {
    public var id: String { "\(label)-\(lat)-\(lon)" }
}

/// A VFR waypoint in the map's view (WaypointPin).
public typealias WaypointPin = APIWaypointPin

/// A Class B airport and what it reports now (ClassBAirport).
public typealias ClassBAirport = APIClassBAirport

/// Where the planner places an approach plate's plan view on the chart,
/// by the FAA's own georeference in it (PlateOverlay, wingtip.plates).
public typealias PlateOverlay = APIPlateOverlay

/// One page of an FAA chart, drawn by the planner as a picture
/// (ChartPage): a plate, the airport diagram, a Chart Supplement page.
public typealias ChartPage = APIChartPage

nonisolated extension ChartPage {
    /// The page's picture, through the gateway (web lib/diagram chartPagePicture).
    public var path: String {
        let parts = [source, edition, pdf].map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? $0 }
        return "/api/faa-chart/page/\(parts[0])/\(parts[1])/\(parts[2])/\(page).png"
    }
}

extension Planner {
    /// The address of a picture the planner serves: its own paths
    /// (`/api/…`) through the gateway's proxy, and the ones it already
    /// gives as the gateway's (`/api/planner/…`, the photos') as they are.
    public nonisolated static func address(of path: String) -> URL {
        if let absolute = URL(string: path), absolute.scheme != nil { return absolute }
        if path.hasPrefix(Config.plannerPrefix + "/") {
            return URL(string: path, relativeTo: Config.gateway)?.absoluteURL ?? Config.gateway
        }
        return URL(string: Config.plannerPath(path), relativeTo: Config.gateway)?.absoluteURL ?? Config.gateway
    }

    /// The field from the air and from the ground (/api/airport/{ident}/photos).
    public static func photos(_ ident: String) async throws -> AirportPhotos {
        try await call { try await $0.airportPhotosOf(path: .init(ident: ident)).ok.body.json }
    }

    /// The field's own NOTAMs and the TFRs within 5 nm of it, the engine's
    /// ranking (/api/airport/{ident}/notams, notams_ranked).
    public static func notams(_ ident: String) async throws -> APINotamsRanked {
        try await call { try await $0.airportNotams(path: .init(ident: ident)).ok.body.json }
    }

    /// What the field offers on the ground (/api/airport/{ident}/services).
    public static func services(_ ident: String) async throws -> AirportServices {
        try await call { try await $0.airportServices(path: .init(ident: ident)).ok.body.json }
    }

    /// The airspace over a point, from the ground up (/api/airspace/at).
    public static func airspaceAt(lat: Double, lon: Double) async throws -> AirspaceAt {
        // To five places (about a metre), so a point held twice is one cached answer.
        let five = { (x: Double) in (x * 1e5).rounded() / 1e5 }
        return try await call { try await $0.airspaceAtPoint(query: .init(lat: five(lat), lon: five(lon))).ok.body.json }
    }

    /// Towns, addresses and airports by what was typed (/api/places/search).
    public static func places(_ q: String) async throws -> [PlaceFound] {
        try await call(.read) { try await $0.placesSearch(query: .init(q: q)).ok.body.json.places }
    }

    /// The VFR waypoints in a box (/api/waypoints/in-view).
    public static func waypoints(south: Double, west: Double, north: Double, east: Double) async throws -> [WaypointPin] {
        try await call { try await $0.waypointsInView(query: .init(south: south, west: west, north: north, east: east)).ok.body.json.waypoints }
    }

    /// Every Class B airport and its weather now (/api/class-b).
    public static func classB() async throws -> [ClassBAirport] {
        try await call { try await $0.classBAirports().ok.body.json.airports }
    }

    /// Where an approach's plate lies on the chart (/api/airport/{ident}/procedures/{id}/plate).
    public static func plate(_ ident: String, procedure: String) async throws -> PlateOverlay {
        try await call { try await $0.airportProcedurePlate(path: .init(ident: ident, procedure: procedure)).ok.body.json }
    }

    /// The plate's plan view as a picture (/api/approach-plate/{cycle}/{ident}/{id}.png).
    public nonisolated static func platePicturePath(cycle: String, ident: String, procedure: String) -> String {
        "/api/approach-plate/\(cycle)/\(ident)/\(procedure).png"
    }

    /// The plate's whole page as a picture, greyscale on white
    /// (/api/approach-plate-page/{cycle}/{ident}/{id}.png; PlateOverlay.page).
    public nonisolated static func platePagePath(cycle: String, ident: String, procedure: String) -> String {
        "/api/approach-plate-page/\(cycle)/\(ident)/\(procedure).png"
    }

    /// One of the FAA's charts as the planner draws its pages
    /// (/api/faa-chart): of a region's booklet, the field's pages alone.
    public static func faaChart(url: String, airport: String) async throws -> [ChartPage] {
        try await call { try await $0.faaChart(query: .init(url: url, airport: airport)).ok.body.json.pages }
    }

    /// The airport diagram for the cycle, whole or cropped to its runways
    /// (/api/airport-diagram/{cycle}/…).
    public static func diagramPath(ident: String, cycle: String, runwaysOnly: Bool = false) -> String {
        "/api/airport-diagram/\(cycle)/\(runwaysOnly ? "runways/" : "")\(ident).png"
    }
}
