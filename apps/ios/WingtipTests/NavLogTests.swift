import CoreLocation
import Foundation
import Testing
@testable import Wingtip
import WingtipKit

/// The nav log's stream decoded line by line, as the planner sends it.
struct NavLogTests {
    @Test func eachKindOfLineIsRead() throws {
        let stage = #"{"type":"stage","detail":"Planning altitudes…"}"#
        let leg = #"{"type":"leg","from":"C81","to":"KDLH","distance_nm":30.0,"altitude_ft":4500.0,"true_course_deg":330.0,"wind":{"wind_dir_true_deg":250.0,"wind_speed_kt":12.0},"magnetic_course_deg":333.0,"wca_deg":-4.0,"true_heading_deg":326.0,"magnetic_variation_deg":-3.0,"magnetic_heading_deg":329.0,"groundspeed_kt":104.0,"ete_min":17.3,"fuel_gal":2.4,"tas_kt":110.0,"fuel_burn_gph":8.5,"power_pct":75.0,"density_altitude_ft":5200.0}"#
        let done = #"{"type":"done","totals":{"distance_nm":323.5,"ete_min":165.0,"fuel_gal":29.1,"fuel_margin_gal":12.2,"reserve_min":30.0,"night":false,"unflyable_legs":0,"legs_without_wind":0}}"#
        let error = #"{"type":"error","detail":"No legal VFR cruising altitude","brief":"Ceiling 11,700 ft","reasons":["The terrain needs 12,500 ft."],"advice":"Route around it.","retry":false}"#
        #expect(try NavLog.decode(line: Data(stage.utf8)) == .stage("Planning altitudes…"))
        guard case .leg(let l)? = try NavLog.decode(line: Data(leg.utf8)) else { Issue.record("not a leg"); return }
        #expect(l.to == "KDLH" && l.magneticHeadingDeg == 329 && l.eteMin == 17.3 && l.wind?.windSpeedKt == 12)
        guard case .done(let t)? = try NavLog.decode(line: Data(done.utf8)) else { Issue.record("not done"); return }
        #expect(t.fuelMarginGal == 12.2 && t.night == false)
        guard case .error(let e)? = try NavLog.decode(line: Data(error.utf8)) else { Issue.record("not an error"); return }
        #expect(e.brief == "Ceiling 11,700 ft" && e.reasons?.count == 1)
    }

    @MainActor @Test func theNavLogSaysWhenItWasPlannedAndWhoseWindsItFlies() throws {
        let done = #"{"type":"done","totals":{"distance_nm":80.0,"unflyable_legs":0,"legs_without_wind":0,"planned_at":"2026-11-12T12:12:00+00:00","winds":{"label":"AWC winds, 12Z","source":"awc","use_from":"2026-11-12T12:00:00Z","use_to":"2026-11-12T14:00:00Z","valid_at":"2026-11-12T13:00:00Z"}}}"#
        guard case .done(let t)? = try NavLog.decode(line: Data(done.utf8)) else { Issue.record("not done"); return }
        #expect(NavLogPage.plannedWords(t) == "Planned 1212Z · AWC winds, 12Z · for use 1200–1400Z")
        var unnamed = t
        unnamed.winds?.label = nil
        #expect(NavLogPage.plannedWords(unnamed) == "Planned 1212Z · winds for use 1200–1400Z")
        unnamed.winds = nil
        #expect(NavLogPage.plannedWords(unnamed) == "Planned 1212Z")
        unnamed.plannedAt = nil
        #expect(NavLogPage.plannedWords(unnamed) == nil)
    }

    @Test func aLineOfAKindNotYetUsedIsSkipped() throws {
        #expect(try NavLog.decode(line: Data(#"{"type":"checkpoint","ident":"X"}"#.utf8)) == nil)
    }

    @Test func theCourseLineBecomesCoordinates() throws {
        let json = #"{"departure":{"ident":"C81","name":"Campbell","lat":42.32,"lon":-88.07},"destination":{"ident":"KDLH","name":"Duluth","lat":46.84,"lon":-92.19},"distance_nm":323.5,"bearing_deg":325.0,"course_line":[[42.32,-88.07],[44.5,-90.0],[46.84,-92.19]],"chart_cycle":"09-03-2026","chart_layers":[],"min_zoom":5,"max_zoom":12}"#
        let course = try Planner.json.decode(Course.self, from: Data(json.utf8))
        #expect(course.coordinates.count == 3 && course.coordinates[1].latitude == 44.5 && (course.stops ?? []).isEmpty)
    }

    @Test func minutesReadAsHoursAndMinutes() throws {
        #expect(Format.duration(165) == "2h 45m")
        #expect(Format.duration(5.4) == "5m")
    }
}

/// The altitude line whole, and the owner's FL-style figure.
struct AltitudeTests {
    @Test func theAltitudeLineCarriesThePlansFiguresAndCautions() throws {
        let json = #"{"type":"altitude","flown":"custom","altitude_ft":15500.0,"options":[{"kind":"fastest","steps":[{"from":"KLAX","to":"KBDL","altitude_ft":9500.0,"distance_nm":2100.0}],"ete_min":1100.0,"fuel_gal":150.0,"climb_penalty_min":2.0,"tailwind_kt":5.0,"unflyable_legs":0,"legs_without_wind":0,"needs_oxygen":false}],"altitude_figures":[{"altitude_ft":9500.0,"ete_min":1100.0,"fuel_gal":150.0,"tailwind_kt":5.0,"everywhere":true}],"cautions":[{"from_ident":"KLAX","to_ident":"KBDL","altitude_ft":15500.0,"reasons":["Over the aircraft's 10,950 ft service ceiling"]}],"altitude_selection":{"recommended_ft":null,"candidates_ft":[],"floor_ft":13600.0,"service_ceiling_ft":10950.0,"rules":"vfr","course_magnetic_deg":60.0,"eastbound":true,"airspace_transits":[],"hazards":[]},"aircraft":{"name":"pa28140","cruise_tas_kt":110.0,"fuel_burn_gph":8.5,"service_ceiling_ft":10950.0}}"#
        guard case .altitude(let a)? = try NavLog.decode(line: Data(json.utf8)) else { Issue.record("not an altitude"); return }
        #expect(a.altitudeFt == 15500 && a.options?[0].altitudeFt == 9500 && a.cautions?[0].reasons.count == 1)
        #expect(a.altitudeSelection.serviceCeilingFt == 10950 && a.altitudeFigures?.count == 1)
    }

    @Test func altitudesReadAsTheOwnersFlightLevels() throws {
        #expect(Format.cruiseAltitude(6500) == "FL-065")
        #expect(Format.cruiseAltitude(15500) == "FL-155")
    }
}

/// The planner's ways round, put into the route.
struct RouteEditTests {
    @MainActor @Test func theWayRoundGoesInBeforeTheStopItIsFor() throws {
        let plan = Plan()
        plan.dep = "KELP"; plan.dest = "KBDL"; plan.stops = ["KPPA", "KFSK", "KUCP"]
        plan.goRound(Detour(addedNm: 157, ident: "KWHP", kind: "Around the high ground", stopIndex: 0, via: ["KWHP", "KGCN"]))
        #expect(plan.stops == ["KWHP", "KGCN", "KPPA", "KFSK", "KUCP"])
    }
}

/// The last plan kept on the device and read back whole.
struct KeptTests {
    @Test func aPlanKeptComesBackAsItWas() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "kept-\(UUID().uuidString).json")
        let course = try Planner.json.decode(Course.self, from: Data(#"{"departure":{"ident":"C81","name":"Campbell","lat":42.32,"lon":-88.07},"destination":{"ident":"KDLH","name":"Duluth","lat":46.84,"lon":-92.19},"distance_nm":323.5,"bearing_deg":325.0,"course_line":[[42.32,-88.07],[46.84,-92.19]],"chart_cycle":"09-03-2026","chart_layers":[],"min_zoom":5,"max_zoom":12}"#.utf8))
        let kept = Kept(dep: "C81", dest: "KDLH", stops: [], aircraft: "c172", course: course, totals: Totals.preview(distanceNm: 323.5, eteMin: 165), plannedAt: Date(timeIntervalSince1970: 1_800_000_000))
        kept.save(to: file)
        #expect(Kept.load(from: file) == kept)
        Kept.forget(at: file)
        #expect(Kept.load(from: file) == nil)
    }
}

/// Flying the route from where the airplane is: along the line, what is
/// left, and the fuel burnt.
struct FlightTests {
    @Test func aPositionHalfWayAlongALegIsHalfWayAlong() throws {
        let line = [CLLocationCoordinate2D(latitude: 42.0, longitude: -88.0), CLLocationCoordinate2D(latitude: 43.0, longitude: -88.0)]
        let at = try Flight.position(CLLocationCoordinate2D(latitude: 42.5, longitude: -88.05), line: line)!
        #expect(abs(at.alongNm - 30) < 0.5 && abs(at.totalNm - 60) < 0.5 && abs(at.leftNm - 30) < 0.5)
        #expect(at.offNm < 2.5 && at.onRoute)
        #expect(try Flight.position(CLLocationCoordinate2D(latitude: 42.5, longitude: -88.0), line: [line[0]]) == nil)
    }

    @Test func fuelBurntIsEachLegsShareOfItsMiles() throws {
        let leg = { (to: String, nm: Double, gal: Double) in Leg.preview(from: "A", to: to, distanceNm: nm, altitudeFt: 4500, trueCourseDeg: 0, magneticHeadingDeg: 0, groundspeedKt: 100, eteMin: nm / 100 * 60, fuelGal: gal, tasKt: 100) }
        let legs = [leg("B", 10, 2.0), leg("C", 20, 4.0)]
        // Due north, a degree of latitude as the engine measures it on WGS-84
        // (59.98 nm from 42 N, pyproj's Geod(ellps="WGS84") in geodesic.json).
        let line = [CLLocationCoordinate2D(latitude: 42.0, longitude: -88.0), CLLocationCoordinate2D(latitude: 43.0, longitude: -88.0)]
        let degree = try Engine.distanceNm(lat1: 42.0, lon1: -88.0, lat2: 43.0, lon2: -88.0)
        let fifth = try Flight.position(CLLocationCoordinate2D(latitude: 42.0 + 5 / degree, longitude: -88.0), line: line, legs: legs)!
        #expect(abs(fifth.burntGal - 1.0) < 0.01)
        let twentieth = try Flight.position(CLLocationCoordinate2D(latitude: 42.0 + 20 / degree, longitude: -88.0), line: line, legs: legs)!
        #expect(abs(twentieth.burntGal - 4.0) < 0.01 && twentieth.leg == 1)
    }
}

/// A procedure picked, as the planner's query takes it.
struct ProcedureTests {
    @Test func aPickIsIdentIdAndItsTransition() throws {
        #expect(try ProcedurePick(ident: "KDLH", id: "I09", kind: "approach", name: "ILS 09").param() == "KDLH:I09")
        #expect(try ProcedurePick(ident: "KORD", id: "WYNDE3", kind: "arrival", name: "WYNDE THREE", transition: "ZZIPR").param() == "KORD:WYNDE3:ZZIPR")
    }

    @MainActor @Test func onePickPerFieldAndKind() throws {
        let plan = Plan()
        plan.dep = "C81"; plan.dest = "KDLH"
        plan.procedures = [ProcedurePick(ident: "KDLH", id: "I09", kind: "approach", name: "ILS 09")]
        plan.procedures.removeAll { $0.ident == "KDLH" && $0.kind == "approach" }
        plan.procedures.append(ProcedurePick(ident: "KDLH", id: "R27", kind: "approach", name: "RNAV 27"))
        #expect(plan.procedures.map(\.id) == ["R27"])
    }
}

/// The dry run's airplane along the plan, flown by the engine's `dry_run`.
struct DryRunTests {
    @MainActor @Test func theAirplaneFliesTheLegInItsMinutes() throws {
        let a = CourseEnd(elevationFt: 700, ident: "A", lat: 42.0, lon: -88.0, name: "A")
        let b = CourseEnd(elevationFt: 700, ident: "B", lat: 43.0, lon: -88.0, name: "B")
        let course = Course(bearingDeg: 0, chartCycle: "", chartLayers: [], courseLine: [[42.0, -88.0], [43.0, -88.0]], departure: a, destination: b, distanceNm: 60, maxZoom: 0, minZoom: 0)
        let leg = Leg.preview(from: "A", to: "B", distanceNm: 60, altitudeFt: 4500, trueCourseDeg: 0, magneticHeadingDeg: 0, groundspeedKt: 120, eteMin: 30, fuelGal: 4, tasKt: 110)
        // Its 30 minutes, at its 120 kt, from A to B, landed there; no
        // height where the plan has no climb in it.
        let points = try #require(try DryRun.run(course: course, checkpoints: [], legs: [leg]))
        #expect(points.count >= 2 && abs((points.last?.t ?? 0) - 1800) < 1)
        #expect(points.dropLast().allSatisfy { $0.gsKt == 120 } && points.last?.gsKt == 0)
        #expect(abs((points.last?.lat ?? 0) - 43.0) < 0.01 && points.allSatisfy { $0.altFt == nil })
        // With its top of climb and of descent, the climb at the climb's
        // speed to 4,500 ft, cruise, and down to the pattern and the field.
        var climbing = leg
        climbing.climbMin = 6
        climbing.toc = APITopOfClimb(alongNm: 10, altitudeFt: 4500, eteMin: 6, fuelGal: 1.2, groundspeedKt: 85, lat: 42.1667, lon: -88, tasKt: 80)
        climbing.tod = APITopOfDescent(alongNm: 50, altitudeFt: 4500, eteMin: 25, fix: nil, fpm: 500, fuelGal: 3.4, lat: 42.8333, lon: -88, pattern: true, toFt: 1700)
        let rows = try #require(DryRun.rows(course: course, checkpoints: [], legs: [climbing]))
        #expect(rows.map(\.kind) == ["departure", "toc", "tod", "destination"])
        #expect(rows[1].part?.distanceNm == 10 && rows[1].part?.groundspeedKt == 85 && rows[3].part?.eteMin == 5)
        let flown = try #require(try DryRun.run(course: course, checkpoints: [], legs: [climbing]))
        #expect(flown.first?.altFt == 700 && flown.first?.gsKt == 85)
        #expect(flown.contains { $0.altFt == 4500 && $0.gsKt == 120 } && flown.last?.altFt == 700)
        // A row a leg, or no run: a checkpoint with no leg to it is not one.
        let stray = Checkpoint(alongTrackNm: 30, category: "lake", id: "x", lat: 42.5, lon: -88.0, predictedScore: 1, selected: false)
        #expect(try DryRun.run(course: course, checkpoints: [stray], legs: [leg]) == nil)
        let run = DryRun()
        run.start(course: course, checkpoints: [], legs: [leg])
        #expect(run.running && abs((run.fix?.coordinate.latitude ?? 0) - 42.0) < 0.01)
        run.stop()
        #expect(!run.running && run.fix == nil)
    }
}
