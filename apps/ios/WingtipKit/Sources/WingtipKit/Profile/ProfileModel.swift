import Foundation
import Observation

/// The Profile card's view model (MVVM, one per screen): the altitude the
/// slider previews, Auto in flight, the waypoint whose popover is up, and
/// the plan changed only on Set or a row of the Altitude Advisor (the
/// owner's spec of 2026-11-10). The engine answers every figure
/// (ProfileRules); this holds what the pilot is doing with them.
@MainActor
@Observable
public final class ProfileModel {
    public init() {}

    /// The altitude previewed on the slider, feet MSL; nil, the plan's.
    public var previewFt: Double?
    /// In flight, the preview follows the airplane's own altitude.
    public var auto = false
    /// The waypoint tapped in the profile, its popover up.
    public var waypoint: String?
    /// The weather along the route the side view draws (ProfileHazardMarks),
    /// nil till it comes or where it could not be read.
    public private(set) var weather: ProfileWeather?

    /// The weather for the plan's route and time en route, leaving now (the
    /// iPhone's Brief has no later departure), asked again as either changes.
    public func loadWeather(plan: Plan) async {
        guard plan.routed else { weather = nil; return }
        weather = try? await Planner.routeWeather(dep: plan.dep, dest: plan.dest, stops: plan.stops, eteMin: plan.totals?.eteMin)
    }

    /// The altitude the profile colours the ground against: the
    /// airplane's under Auto, else the preview, else the plan's.
    public func shownFt(plan: Plan, airplaneFt: Double?) -> Double? {
        if auto, let airplaneFt { return airplaneFt }
        return previewFt ?? plan.altitudeFt
    }

    /// Whether Set has something to fly: a preview other than the plan's.
    public func changed(plan: Plan) -> Bool {
        guard let previewFt, !auto else { return false }
        return previewFt != plan.altitudeFt
    }

    /// The slider moved by the pilot: a preview, and Auto off.
    public func preview(_ ft: Double) {
        auto = false
        previewFt = ft
    }

    /// Set: the preview flown, as a row of the advisor would be.
    public func set(plan: Plan, rows: [ProfileRules.AdvisorRow]) {
        guard let previewFt else { return }
        fly(previewFt, plan: plan, rows: rows)
    }

    /// An altitude flown: a plan's where it is one's (the planner flies
    /// its steps), else the pilot's own, at each leg's nearest legal
    /// altitude where it is legal and as it stands where it is not (warn,
    /// never limit).
    public func fly(_ ft: Double, plan: Plan, rows: [ProfileRules.AdvisorRow]) {
        if let option = plan.altitude?.options?.first(where: { $0.altitudeFt == ft && !$0.steps.isEmpty }) {
            plan.ownAltitudeFt = nil
            plan.altitudeChoice = option.kind
        } else {
            plan.altitudeChoice = nil
            plan.ownAltitudeFt = ft
            plan.ownAltitudeLegal = rows.first { $0.altitudeFt == ft }?.legal ?? false
        }
        previewFt = nil
        auto = false
        Feel.tap(.altitude)
        plan.plan()
    }

    /// A waypoint's own altitude, with where its climb or descent sits:
    /// begun at the waypoint (Start At) or done by it (Cross At); nil
    /// gives the leg the plan's again.
    public func setLeg(_ ident: String, feet: Int?, mode: LegAltitudeMode, plan: Plan) {
        plan.setAltitude(at: ident, feet: feet, mode: mode)
        Feel.tap(.altitude)
        waypoint = nil
    }
}

/// Where a waypoint's altitude change is flown, as ForeFlight's profile
/// asks it: the climb or descent begins at the waypoint, or is done by it.
public enum LegAltitudeMode: String, CaseIterable, Identifiable, Sendable {
    /// The engine's words for them (`altitude_change`'s mode).
    case startAt = "start_at"
    case crossAt = "cross_at"

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .startAt: "Start At"
        case .crossAt: "Cross At"
        }
    }
}
