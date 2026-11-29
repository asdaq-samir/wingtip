import Foundation

/// The route as the pilot set it, without what the planner said of it:
/// the points, the picks at its fields, its own edits and its altitude.
/// What an Undo puts back, as the web app's lib/planHistory keeps the
/// same keys of its address.
public struct RouteState: Equatable, Sendable {
    public var dep = ""
    public var dest = ""
    public var stops: [String] = []
    public var procedures: [ProcedurePick] = []
    public var extras = RouteExtras()
    public var ownAltitudeFt: Double?
    public var ownAltitudeLegal = false
    public var altitudeChoice: String?

    public var hasPoints: Bool { !dep.isEmpty || !dest.isEmpty || !stops.isEmpty }

    public nonisolated init(dep: String = "", dest: String = "", stops: [String] = [], procedures: [ProcedurePick] = [], extras: RouteExtras = RouteExtras(), ownAltitudeFt: Double? = nil, ownAltitudeLegal: Bool = false, altitudeChoice: String? = nil) {
        self.dep = dep
        self.dest = dest
        self.stops = stops
        self.procedures = procedures
        self.extras = extras
        self.ownAltitudeFt = ownAltitudeFt
        self.ownAltitudeLegal = ownAltitudeLegal
        self.altitudeChoice = altitudeChoice
    }
}

/// Undo and redo for the route: the owner's rule is to make the pilot
/// aware and never stop them, so a Direct to, a route replaced, a stop
/// removed or the route cleared goes through at once and can be taken
/// back, with no question asked first. The steps themselves are the
/// window's UndoManager's (Plan.remember registers each with the route
/// as it was); this keeps their limit and their words, the web app's
/// (lib/planHistory).
public enum PlanHistory {
    /// As many steps back as a pilot would take; the oldest go first.
    public static let limit = 50

    /// What a change took away, the Undo's name ("Route Cleared", "KMSN
    /// Removed"); nil for one that only added or changed a figure, which
    /// shake and the Edit menu still undo.
    public static func note(from before: RouteState, to after: RouteState) -> String? {
        if before.hasPoints && !after.hasPoints { return "Route Cleared" }
        if let direct = after.extras.direct, direct != before.extras.direct { return "Direct To \(direct)" }
        if !before.dep.isEmpty, !before.dest.isEmpty, after.dep != before.dep || after.dest != before.dest { return "Route Replaced" }
        let gone = before.stops.filter { !after.stops.contains($0) }
        if gone.count == 1 { return "\(gone[0]) Removed" }
        if gone.count > 1 { return "Stops Removed" }
        if after.procedures.count < before.procedures.count { return "Procedure Removed" }
        if after.extras.holds.count < before.extras.holds.count { return "Hold Removed" }
        return nil
    }
}

extension Plan {
    /// The route as the pilot has set it now.
    public var routeState: RouteState {
        RouteState(dep: dep, dest: dest, stops: stops, procedures: procedures, extras: extras,
                   ownAltitudeFt: ownAltitudeFt, ownAltitudeLegal: ownAltitudeLegal, altitudeChoice: altitudeChoice)
    }
}

/// Where a route planned is kept for the pilot's devices: the app's
/// SwiftData records (PlannedRoute, synced by CloudKit), a test's own.
public protocol PlanKeeper {
    func planned(_ state: RouteState, at: Date)
}

public extension PlanHistory {
    /// The app's keeper, named at launch (WingtipApp); none keeps nothing.
    static var keeper: (any PlanKeeper)?
}
