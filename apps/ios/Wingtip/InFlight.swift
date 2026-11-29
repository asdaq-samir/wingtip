import CoreLocation
import Foundation
import Observation
import WingtipKit

/// The flight's instruments in the air (#218, the owner's option A of
/// 2026-11-08), the view model the map's instruments bar, the strip's
/// figures and the glide ring read: each fix -- own ship's, or the dry
/// run's airplane -- asked of the engine once, and the answers kept. The
/// engine works every figure (motion::instruments): where the airplane is
/// on the route and the next waypoint's distance, time and arrival
/// (`in_flight`), the vertical speed from the GPS's altitudes
/// (`vertical_speed`), and the still-air glide ring over the ground under
/// it (`glide_ring`). Nothing is worked out here.
///
/// A planning aid beside the airplane's own instruments: a phone's GPS is
/// not an approved navigation source (AC 120-76D), and the bar says so.
@MainActor
@Observable
final class InFlight {
    /// The airplane against its route, as `in_flight` answers it (the
    /// engine's contract, Engine/Generated).
    typealias Progress = EngineContract.InFlightAnswer
    /// The destination ahead, as `in_flight` answers it.
    typealias Waypoint = EngineContract.InFlightAnswerDestination
    /// The glide ring, as `glide_ring` answers it.
    typealias Glide = EngineContract.GlideRingAnswer

    private(set) var fix: OwnShip.Fix?
    private(set) var progress: Progress?
    private(set) var verticalFpm: Double?
    private(set) var glide: Glide?
    /// At flying speed by the engine's `underway` (Flight.underway), as of
    /// the last fix; false until one is taken.
    private(set) var underway = false
    /// What the engine could not work out at the last fix, for the
    /// instruments bar: the figures it refused are blank, not guessed.
    private(set) var problem: String?
    /// The ground under the airplane from the packs kept on the phone
    /// (the packs' ahead answer, OwnShip), the ring's first ground.
    var terrainFt: Double?
    /// The nearest field's elevation, the ring's ground where no pack
    /// reaches, asked of the planner now and then while moving.
    private(set) var fieldFt: Double?
    private var fieldAskedAt: Date?
    private var fieldAsking: Task<Void, Never>?
    /// The GPS altitudes of the last seconds, for the vertical speed.
    private var altitudes: [(t: Double, ft: Double)] = []
    /// The route's half of in_flight's input, built once per plan change
    /// (its course, checkpoints, legs and totals) rather than at every fix:
    /// waste-phones item 7, the line, the points and the legs made and
    /// RouteShare.points worked out twice a second.
    @ObservationIgnored private var routeKept: (key: RouteKey, route: Route?)?

    /// What the route's half is built from.
    struct RouteKey: Equatable {
        let course: Course?
        let checkpoints: [Checkpoint]
        let legs: [Leg]
        let totals: Totals?
    }

    /// The route as in_flight reads it.
    struct Route {
        let line: [[Double]]
        let points: [EngineContract.InFlightInputPointsItem]
        let legs: [EngineContract.InFlightInputLegsItem]
        let usableGal: Double?
        let taxiGal: Double?
        let refuelAt: [Int]?
    }

    private func route(_ plan: Plan) -> Route? {
        let key = RouteKey(course: plan.course, checkpoints: plan.checkpoints, legs: plan.legs, totals: plan.totals)
        if let kept = routeKept, kept.key == key { return kept.route }
        let built = Self.route(plan)
        routeKept = (key, built)
        return built
    }

    /// How often the nearest field is asked for the ring's ground, s: a
    /// field's elevation changes slowly as an airplane flies.
    static let fieldEveryS: TimeInterval = 60

    /// Flying the route: moving and within the engine's ON_ROUTE_NM of the
    /// line, where the figures count down from the airplane (FiguresStrip,
    /// the strip's flying look).
    var onRoute: Bool { progress?.onRoute == true }

    /// The fix taken: the instruments worked out again from it and the
    /// plan. A nil fix (own ship off, no dry run) clears them.
    func took(_ fix: OwnShip.Fix?, plan: Plan, emergency: Bool = false, underway known: Bool? = nil, now: Date = Date()) {
        guard let fix else {
            self.fix = nil
            progress = nil
            verticalFpm = nil
            glide = nil
            underway = false
            problem = nil
            altitudes = []
            return
        }
        self.fix = fix
        let at = fix.coordinate
        // The altitudes of the last seconds; the engine keeps its own
        // window of them (VS_WINDOW_S), so a little more is kept here.
        let t = fix.at.timeIntervalSince1970
        if let ft = fix.altitudeFt {
            altitudes.removeAll { $0.t >= t || $0.t < t - 15 }
            altitudes.append((t, ft))
        }
        // Each figure the engine refuses is left blank and named in
        // `problem`; the others still show.
        var refused: [String] = []
        func asked<T>(_ what: String, _ body: () throws -> T?) -> T? {
            do { return try body() } catch {
                // The engine's reason to the log; the line names the figure.
                _ = Problems.say("The \(what) could not be worked out", error)
                refused.append(what)
                return nil
            }
        }
        // Own ship's flying speed is OwnShip's, already asked of this fix
        // (`known`); the dry run's is asked here.
        underway = known ?? asked("flying speed") { try Flight.underway(fix.groundspeedKt) } ?? false
        // Where the airplane is on the route only once it moves: parked,
        // the engine's answer is never on the route (ON_ROUTE_NM needs
        // motion), the strip shows the planned totals, and the whole line
        // went to the engine once a second for nothing.
        progress = underway ? asked("route") { try Self.progress(fix, route: route(plan), now: now) } : nil
        verticalFpm = asked("vertical speed") {
            try Engine.verticalSpeed(samples: altitudes.map { .init(tS: $0.t, altitudeFt: $0.ft) })
        }
        // The ring only where it is wanted and the airplane's own glide
        // is known (ringRatio): none is drawn on any other airplane's.
        let ratio = Self.ringRatio(plan: plan, emergency: emergency)
        glide = ratio == nil ? nil : asked("glide ring") {
            try Engine.glideRing(lat: at.latitude, lon: at.longitude, altitudeFt: fix.altitudeFt, speedKt: fix.groundspeedKt,
                                 terrainFt: terrainFt, fieldFt: fieldFt, glideRatio: ratio)
        }
        problem = refused.isEmpty ? nil : "Not worked out: " + refused.joined(separator: ", ") + "."
        if underway { askField(at, now: now) }
    }

    /// The pilot's own switch for the glide ring outside an emergency,
    /// kept on the phone; off by default (the owner, 2026-11-09).
    static let ringKey = "wingtip.glideRing"

    /// The glide ratio the ring is drawn at, or nil for no ring: off by
    /// default, on by itself while the emergency assistant is open (or
    /// where the pilot switched it on, the Map's Glide Ring), and only with
    /// an airplane picked whose figures give its glide ratio (its POH's
    /// Section 3: the pilot's own over its type's book, airplane_figures)
    /// -- never another airplane's.
    static func ringRatio(plan: Plan, emergency: Bool = false, defaults: UserDefaults = .standard, airplanes: Airplanes = .shared) -> Double? {
        guard plan.airplaneChosen, emergency || defaults.bool(forKey: ringKey) else { return nil }
        return airplanes.value(.glideRatio, plan: plan)
    }

    /// The route's half of the engine's `in_flight`; nil with no route.
    static func route(_ plan: Plan) -> Route? {
        guard let course = plan.course, course.coordinates.count >= 2 else { return nil }
        let points = RouteShare.points(plan)
        return Route(line: course.coordinates.map { [$0.latitude, $0.longitude] },
                     points: points.map { .init(name: $0.name, lat: $0.lat, lon: $0.lon) },
                     legs: plan.legs.map { .init(distanceNm: $0.distanceNm, fuelGal: $0.fuelGal) },
                     usableGal: plan.totals?.usableFuelGal, taxiGal: plan.totals?.taxiGal,
                     refuelAt: refuelAt(plan, points: points))
    }

    /// The engine's `in_flight` for a fix on the plan's route; nil with no
    /// route, thrown where the engine refuses.
    static func progress(_ fix: OwnShip.Fix, plan: Plan, now: Date = Date()) throws -> Progress? {
        try progress(fix, route: route(plan), now: now)
    }

    static func progress(_ fix: OwnShip.Fix, route: Route?, now: Date = Date()) throws -> Progress? {
        guard let route else { return nil }
        return try Engine.inFlight(
            fix: .init(lat: fix.coordinate.latitude, lon: fix.coordinate.longitude, trackDeg: fix.trackDeg, speedKt: fix.groundspeedKt),
            line: route.line,
            points: route.points,
            legs: route.legs,
            fuelStartGal: route.usableGal,
            // The tanks filled again at each stop, less the profile's start
            // and taxi allowance there and at the start, by the engine
            // (AV-4); with no allowance given none is taken off.
            fuelFullGal: route.usableGal,
            taxiFuelGal: route.taxiGal,
            refuelAt: route.refuelAt,
            nowS: now.timeIntervalSince1970)
    }

    /// The points (indices into RouteShare.points) the plan refuels at:
    /// each stop, where the planner's hops begin (the tanks filled at each,
    /// wingtip.route_join.route_totals); none on a route without stops.
    static func refuelAt(_ plan: Plan, points: [(name: String, lat: Double, lon: Double, checkpoint: Checkpoint?)]) -> [Int]? {
        guard (plan.totals?.hops ?? []).count > 1 else { return nil }
        let ends = points.indices.filter { points[$0].checkpoint == nil }
        return ends.count > 2 ? Array(ends.dropFirst().dropLast()) : nil
    }

    /// The nearest field's elevation for the ring's ground, asked at most
    /// once a minute; the planner may be out of reach in the air, and the
    /// last answer stands then.
    private func askField(_ at: CLLocationCoordinate2D, now: Date) {
        if let asked = fieldAskedAt, now.timeIntervalSince(asked) < Self.fieldEveryS { return }
        fieldAskedAt = now
        fieldAsking?.cancel()
        fieldAsking = Task { [weak self] in
            guard let field = try? await Planner.nearestOrPacks(lat: at.latitude, lon: at.longitude, limit: 1).fields.first,
                  !Task.isCancelled else { return }
            // A pack's field has no elevation: the last one stands then.
            if let ft = field.elevationFt { self?.fieldFt = ft }
        }
    }
}

extension EngineContract.GlideRingAnswer {
    /// The ring as points on the map.
    var coordinates: [CLLocationCoordinate2D] {
        ring.compactMap { $0.count == 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil }
    }
}
