import Foundation
import PlannerAPI

/// An ATC clearance as the phone heard it, read into its items by the
/// engine (wingtip_engine::clearance, `read_clearance`) -- the web app's
/// lib/clearance, both held to the same fixture (clearances.json, the
/// engine's tests/clearance.rs and SharedFixturesTests): its limit, its
/// departure procedure, the route, the altitudes, the frequency and the
/// beacon code, as AIM 4-4-3 lists what a clearance holds. The places it
/// names are found by the planner (/api/clearance/places, the engine's
/// clearance_places rule), or
/// with no signal by the engine in the kept packs, and the route goes in
/// only from the sheet, the pilot having read it (ClearanceSheet).
public struct Clearance: Codable, Equatable, Sendable {
    /// The clearance limit as said ("duluth airport").
    public var limit: String?
    public var route: [ClearedItem] = []
    /// "...then as filed" (AIM 5-2-6): the filed route after what was
    /// said, which leaves out the filed altitude.
    public var asFiled = false
    public var maintainFt: Int?
    /// "at or below" or "at or above".
    public var maintainLimit: String?
    public var vfr = false
    public var expectFt: Int?
    /// Minutes after departure the expected altitude comes.
    public var expectMin: Int?
    public var frequency: String?
    /// Whose frequency: "departure", "center", "approach".
    public var facility: String?
    public var squawk: String?
    /// "Cleared into the Class Bravo airspace" (14 CFR 91.131(a)(1)).
    public var classB = false

    public nonisolated init() {}

    /// Whether anything of a clearance was heard at all.
    public var heardAny: Bool {
        limit != nil || !route.isEmpty || asFiled || maintainFt != nil || expectFt != nil || frequency != nil || squawk != nil || classB
    }
}

/// A part of the route, in the order it was said: "vectors", "heading",
/// "airway", "departure", "arrival", or "places" (words naming one place
/// or more, for the planner to find).
public struct ClearedItem: Codable, Equatable, Sendable {
    public var kind: String
    public var degrees: Int?
    public var ident: String?
    public var name: String?
    public var number: String?
    public var transition: String?
    public var said: String?

    public init(kind: String, degrees: Int? = nil, ident: String? = nil, name: String? = nil, number: String? = nil, transition: String? = nil, said: String? = nil) {
        self.kind = kind
        self.degrees = degrees
        self.ident = ident
        self.name = name
        self.number = number
        self.transition = transition
        self.said = said
    }
}

extension Clearance {
    /// The clearance in what was heard, read by the engine
    /// (`read_clearance`, the web's lib/clearance), with no signal
    /// needed; thrown where the engine cannot answer. The contract leaves
    /// the route's items open, so the answer is read again as the app's
    /// Clearance, the same members by name.
    public static func read(_ text: String) throws -> Clearance {
        try Engine.recoded(try Engine.readClearance(text: text))
    }
}

/// What the planner found of a clearance's places (ClearancePlaces, generated).
public typealias ClearancePlaces = APIClearancePlaces

extension ClearancePlaces {
    public typealias Place = APISpokenPlace
    public typealias Procedure = APISpokenProcedure
}

extension ClearancePlaces.Place {
    public init(said: String, ident: String?, sure: Bool?) {
        self.init(ident: ident, kind: nil, lat: nil, lon: nil, name: nil, said: said, sure: sure)
    }
}

/// What the planner is asked to find (ClearanceAsk, generated).
public typealias ClearanceAsk = APIClearanceAsk

extension ClearanceAsk {
    public typealias Procedure = APISpokenProcedureAsk

    public init(near: String, dep: String? = nil, dest: String? = nil, limit: String? = nil, route: [String] = [],
                departure: Procedure? = nil, arrival: Procedure? = nil) {
        self.init(arrival: arrival, dep: dep, departure: departure, dest: dest, limit: limit, near: near, route: route)
    }
}

extension Clearance {
    /// The planner's question for the clearance's places.
    public func asked(near: String, dep: String, dest: String) -> ClearanceAsk {
        func named(_ kind: String) -> ClearanceAsk.Procedure? {
            route.first { $0.kind == kind }.map { ClearanceAsk.Procedure(name: $0.name ?? "", number: $0.number ?? "", transition: $0.transition) }
        }
        return ClearanceAsk(near: near, dep: dep.isEmpty ? nil : dep, dest: dest.isEmpty ? nil : dest, limit: limit,
                            route: route.compactMap { $0.kind == "places" ? $0.said : nil },
                            departure: named("departure"), arrival: named("arrival"))
    }

    /// A procedure to pick, as the web's typed one: its name and the
    /// points either side of it.
    public typealias Typed = EngineContract.ClearedRouteAnswerTypedItem

    /// The route a clearance heard gives, from the one planned: its
    /// destination the limit where that is an airport; its stops the
    /// places and airways said in order, the SID's transition after the
    /// departure and the STAR's before the destination; with "then as
    /// filed" the filed stops after the last one said that is among them,
    /// or all of them where none is (AIM 5-2-6). The engine's
    /// `cleared_route`, the web's clearedRoute, from the words heard and
    /// the places found for them; thrown where the engine cannot answer,
    /// which the sheet says. The planner's places are the contract's found
    /// ones by name.
    public static func clearedRoute(_ heard: String, _ found: ClearancePlaces, dep: String, stops planned: [String],
                                    dest plannedDest: String) throws -> (dep: String, stops: [String], dest: String, typed: [Typed]) {
        let answer = try Engine.clearedRoute(text: heard, found: try Engine.recoded(found),
                                             planned: .init(dep: dep, stops: planned, dest: plannedDest))
        return (answer.route.dep, answer.route.stops, answer.route.dest, answer.typed)
    }
}

/// A part of a readback checked (the app's ReadbackCheck.Item), one row.
extension EngineContract.ReadbackCheckAnswerItemsItem: Identifiable {
    public var id: String { item + cleared }
}
