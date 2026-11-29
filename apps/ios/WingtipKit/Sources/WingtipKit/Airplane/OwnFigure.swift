import Foundation

/// One of an airplane's figures a pilot may give: the engine's
/// airplane_figures keys (engine/crates/pilot/src/aircraft/figures.rs),
/// which are the gateway record's and the planner's query's in snake case.
/// Each is its own handbook's: the cruise, burn, power and usable fuel
/// from its Section 5 and Section 2, the climb from Section 5's climb
/// chart, the glide from Section 3 (the POH format of GAMA Specification
/// No. 1), the empty weight and moment from its own weight and balance
/// record (FAA-H-8083-1B). None is ever another airplane's (the owner,
/// 2026-11-09).
public enum OwnFigure: String, CaseIterable, Identifiable, Sendable {
    case cruiseTasKt = "cruise_tas_kt"
    case fuelBurnGph = "fuel_burn_gph"
    case cruisePowerPct = "cruise_power_pct"
    case usableFuelGal = "usable_fuel_gal"
    case climbTasKt = "climb_tas_kt"
    case climbFuelBurnGph = "climb_fuel_burn_gph"
    case climbRateFpm = "climb_rate_fpm"
    case descentIasKt = "descent_ias_kt"
    case descentFuelBurnGph = "descent_fuel_burn_gph"
    case serviceCeilingFt = "service_ceiling_ft"
    case taxiFuelGal = "taxi_fuel_gal"
    case glideRatio = "glide_ratio"
    case emptyWeightLb = "empty_weight_lb"
    case emptyMomentLbIn = "empty_moment_lb_in"

    public var id: String { rawValue }

    /// The figures the gateway keeps in the record's `figures` (OwnFigures),
    /// which PUT /api/aircraft/{id}/figures adds one at a time; the rest
    /// are the record's own members, saved with the whole airplane.
    public static let recordFigures: Set<OwnFigure> = [.serviceCeilingFt, .climbRateFpm, .taxiFuelGal, .glideRatio, .emptyWeightLb, .emptyMomentLbIn]

    /// Its row's name, in the airplane form's words.
    public var label: String {
        switch self {
        case .cruiseTasKt: "Cruise Speed (TAS)"
        case .fuelBurnGph: "Cruise Fuel Burn"
        case .cruisePowerPct: Wording.cruisePower
        case .usableFuelGal: Wording.usableFuel
        case .climbTasKt: "Climb Speed (TAS)"
        case .climbFuelBurnGph: "Climb Fuel Burn"
        case .climbRateFpm: Wording.climbRateAtSeaLevel
        case .descentIasKt: "Descent Speed (IAS)"
        case .descentFuelBurnGph: "Descent Fuel Burn"
        case .serviceCeilingFt: Wording.serviceCeiling
        case .taxiFuelGal: Wording.startAndTaxiFuel
        case .glideRatio: Wording.glideRatio
        case .emptyWeightLb: Wording.emptyWeight
        case .emptyMomentLbIn: Wording.emptyMoment
        }
    }

    public var unit: String {
        switch self {
        case .cruiseTasKt, .climbTasKt, .descentIasKt: "kt"
        case .fuelBurnGph, .climbFuelBurnGph, .descentFuelBurnGph: "gal/h"
        case .cruisePowerPct: "%"
        case .usableFuelGal, .taxiFuelGal: "gal"
        case .climbRateFpm: "fpm"
        case .serviceCeilingFt: "ft"
        case .glideRatio: ": 1"
        case .emptyWeightLb: "lb"
        case .emptyMomentLbIn: "lb-in"
        }
    }

    /// The question asked where the figure is needed and missing, of the
    /// airplane by its N-number, else by its type.
    public func question(_ airplane: String) -> String {
        switch self {
        case .cruiseTasKt: "How fast does \(airplane) cruise, true airspeed?"
        case .fuelBurnGph: "How much fuel does \(airplane) burn an hour in cruise?"
        case .cruisePowerPct: "At what power does \(airplane) cruise?"
        case .usableFuelGal: "How much usable fuel does \(airplane) carry?"
        case .climbTasKt: "How fast does \(airplane) climb, true airspeed?"
        case .climbFuelBurnGph: "How much fuel does \(airplane) burn an hour in the climb?"
        case .climbRateFpm: "How fast does \(airplane) climb at sea level?"
        // Indicated, as its POH's Section 5 gives the descent; the engine
        // makes it true at the descent's altitude (FAA-H-8083-25C ch. 8).
        case .descentIasKt: "How fast does \(airplane) descend, indicated airspeed?"
        case .descentFuelBurnGph: "How much fuel does \(airplane) burn an hour in the descent?"
        // The altitude its best rate of climb falls to 100 fpm
        // (FAA-H-8083-25C, chapter 11).
        case .serviceCeilingFt: "What is \(airplane)'s service ceiling?"
        case .taxiFuelGal: "How much fuel does \(airplane) use to start and taxi?"
        // Still air, propeller windmilling, flaps up: its POH's Section 3.
        case .glideRatio: "What is \(airplane)'s glide ratio?"
        case .emptyWeightLb: "What is \(airplane)'s basic empty weight?"
        case .emptyMomentLbIn: "What is \(airplane)'s basic empty moment?"
        }
    }
}

/// What a screen shows that needs the airplane's figures, as the engine's
/// airplane_needs names it: it answers the inputs the airplane lacks.
public enum AirplaneNeed: String, Sendable {
    case legs
    case fuelTotals = "fuel_totals"
    case glide
    case climb
    case descent
    case weightBalance = "weight_balance"
    case takeoffLanding = "takeoff_landing"
}

/// Where a figure comes from, as the profile says it beside the figure.
public enum FigureSource {
    /// The engine's source ("book", "handbook", "pilot") in the app's words.
    public static func words(_ source: String?) -> String {
        switch source {
        case "book": "Book"
        case "handbook": "Handbook Photo"
        case "pilot": "You"
        default: "Not Given"
        }
    }
}
