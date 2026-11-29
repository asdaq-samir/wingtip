import CoreLocation
import Foundation
import Testing
@testable import Wingtip
import WingtipKit

private final class AutoLogFixtureBundle {}

/// The shared fixture's flight (apps/web/src/lib/fixtures/logbookTrack.json:
/// C81 to KDLH, a hold, a touch-and-go and a full stop) as the phone
/// records it: its points, the airplane and the pilot's clock.
private struct TrackFixture: Decodable {
    let points: [EngineContract.TrackPoint]
}

private func trackFixture() throws -> TrackFixture {
    let url = try #require(Bundle(for: AutoLogFixtureBundle.self).url(forResource: "logbookTrack", withExtension: "json"))
    return try JSONDecoder().decode(TrackFixture.self, from: Data(contentsOf: url))
}

/// The automatic logbook (FlightRecorder, AutoLogbook): when a recorded
/// flight has ended, what is kept before flying speed, and the entry sent.
@MainActor
struct AutoLogbookTests {
    @Test func aFlightEndsWhereTheEngineFindsItLandedAndAtRest() throws {
        let points = try trackFixture().points
        let answer = try Engine.logbookFromTrack(points: points)
        let ended = try #require(FlightRecorder.flightEnded(answer, points: points, askedTo: nil))
        #expect(ended == answer.block.to)
        // Offered once and let go: not again until a later landing.
        #expect(FlightRecorder.flightEnded(answer, points: points, askedTo: ended) == nil)
        // Half way, still in the air: no flight ended.
        let half = Array(points.prefix(points.count / 2))
        #expect(FlightRecorder.flightEnded(try Engine.logbookFromTrack(points: half), points: half, askedTo: nil) == nil)
    }

    @Test func onlyTheLastTenMinutesAreKeptBeforeFlyingSpeed() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "recorder-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let recorder = FlightRecorder(file: file)
        let start = Date(timeIntervalSince1970: 1_794_254_240)
        func fix(_ s: Double, kt: Double) -> OwnShip.Fix {
            OwnShip.Fix(coordinate: CLLocationCoordinate2D(latitude: 42.32, longitude: -88.07), altitudeFt: 788, trackDeg: 0,
                        groundspeedKt: kt, accuracyM: 5, at: start.addingTimeInterval(s))
        }
        // Fifteen minutes on the ground, a fix a second: one point each 5 s, the last ten minutes kept.
        for s in stride(from: 0.0, through: 900, by: 1) { #expect(recorder.took(fix(s, kt: 0)) == false) }
        #expect(recorder.points.count == 121 && recorder.points.first?.t == (start.timeIntervalSince1970 + 300) * 1000)
        // At flying speed: every point kept, and the phone keeps reading in the background.
        #expect(recorder.took(fix(905, kt: 80)) == true)
        #expect(recorder.kept.flown)
        recorder.forget()
        #expect(recorder.points.isEmpty && !recorder.kept.flown)
    }

    /// The track kept from before is read after the first frame: points
    /// taken while it was being read go on after it, none twice, and
    /// nothing is written over it before it has been read.
    @Test func theTrackReadAfterLaunchKeepsThePointsTakenMeanwhile() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "recorder-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let before = [FlightRecorder.Point(t: 1_000, lat: 42, lon: -88, altFt: 3_000), FlightRecorder.Point(t: 6_000, lat: 42.01, lon: -88, altFt: 3_000)]
        try JSONEncoder().encode(FlightRecorder.Kept(points: before, askedTo: nil, flown: true)).write(to: file)
        let now = FlightRecorder.Kept(points: [before[1], FlightRecorder.Point(t: 11_000, lat: 42.02, lon: -88, altFt: 3_000)], askedTo: nil, flown: false)
        let joined = FlightRecorder.joined(FlightRecorder.Kept(points: before, askedTo: nil, flown: true), now)
        #expect(joined.points.map(\.t) == [1_000, 6_000, 11_000] && joined.flown)
        let recorder = FlightRecorder(file: file)
        #expect(recorder.points.isEmpty)
        await recorder.load()
        #expect(recorder.points.map(\.t) == [1_000, 6_000] && recorder.kept.flown)
    }

    @Test func theEntrySentIsTheDraftWithThePilotsChanges() throws {
        let points = try trackFixture().points
        let answer = try Engine.logbookFromTrack(points: points, aircraft: "N3429J", aircraftType: "C150", utcOffsetMin: -360)
        // The engine's answer is the planner's /api/logbook-draft as it sends it.
        let draft = try Planner.json.decode(AutoLogbook.Draft.self, from: Engine.encoder.encode(answer))
        var edits = AutoLogbook.Edits()
        edits.totalHours = 2.5
        let sent = AutoLogbook.entryRequest(draft, edits: edits, byInstruments: false, flightId: 40)
        #expect(sent.totalHours == 2.5 && sent.nightHours == draft.entry.nightHours && sent.aircraft == "N3429J")
        #expect(sent.fromTrack && sent.flightId == 40 && sent.airHours == draft.entry.airHours && sent.touchAndGoes == draft.entry.touchAndGoes)
        // 61.57(c)'s items only where flown by instruments (61.51(g)(1)).
        #expect(sent.approaches == 0 && !sent.holding)
        let flown = AutoLogbook.entryRequest(draft, edits: edits, byInstruments: true, flightId: nil)
        #expect(flown.approaches == draft.instrument.approaches && flown.holding == draft.instrument.holding && flown.flightId == nil)
        // Its full stops the track's (61.57(b)), its airplane's kind where
        // the logbook says it, none where not (61.57(a)(1)(ii)).
        #expect(sent.fullStopLandings == draft.landings.count { $0.kind == "full_stop" })
        #expect(sent.category == nil && sent.aircraftClass == nil && sent.tailwheel == nil)
        let kind = AirplaneKind(category: "airplane", aircraftClass: "single-engine land", tailwheel: false)
        let known = AutoLogbook.entryRequest(draft, edits: edits, byInstruments: false, flightId: nil, kind: kind)
        #expect(known.category == "airplane" && known.aircraftClass == "single-engine land" && known.tailwheel == false)
        // Landings changed by hand no longer match the track's: none.
        edits.dayLandings = 3
        #expect(AutoLogbook.entryRequest(draft, edits: edits, byInstruments: false, flightId: nil).fullStopLandings == nil)
    }

    /// No signal after landing: the entry is logged, the track's upload
    /// fails, and the track is kept on the phone -- on the disk, said where
    /// the logged flight shows -- until a later send goes through (IOS-1).
    @Test func aTrackThatCouldNotBeSentIsKeptUntilItIs() async throws {
        let points = try trackFixture().points
        let file = FileManager.default.temporaryDirectory.appending(path: "recorder-\(UUID().uuidString).json")
        let unsentFile = file.deletingPathExtension().appendingPathExtension("unsent.json")
        defer { for f in [file, unsentFile] { try? FileManager.default.removeItem(at: f) } }
        try JSONEncoder().encode(FlightRecorder.Kept(points: points, askedTo: nil, flown: true)).write(to: file)
        let recorder = FlightRecorder(file: file)
        await recorder.load()
        #expect(recorder.points.count == points.count)
        let gateway = FakeGateway()
        let logbook = AutoLogbook(recorder: recorder, addEntry: { gateway.entries.append($0) },
                                  saveTrack: { flight, track in try gateway.save(flight, track) })
        let draft = try Planner.json.decode(AutoLogbook.Draft.self, from: Engine.encoder.encode(Engine.logbookFromTrack(points: points)))
        var changed = 0
        await logbook.log(AutoLogbook.entryRequest(draft, edits: .init(), byInstruments: false, flightId: 40)) { changed += 1 }
        #expect(gateway.entries.count == 1 && changed == 1 && logbook.logged != nil)
        // The recorder let its copy go only once the track was kept.
        #expect(recorder.points.isEmpty)
        #expect(recorder.unsent.tracks.map(\.flight) == [40] && recorder.unsent.tracks.first?.track.points.count == points.count)
        #expect(logbook.trackProblem != nil)
        // Kept on the disk: a relaunch still has it.
        let relaunched = FlightRecorder(file: file)
        await relaunched.load()
        #expect(relaunched.unsent.tracks.count == 1)
        // A later send with a network goes through, and the track is let go.
        gateway.online = true
        await logbook.sendUnsent()
        #expect(gateway.saved.map(\.0) == [40] && gateway.saved.first?.1.points.count == points.count)
        #expect(recorder.unsent.tracks.isEmpty && logbook.trackProblem == nil)
    }

    @Test func theLikelySavedFlightIsTheNewestWithTheRoutesEnds() {
        func flight(_ id: Int, _ from: String, _ to: String) -> SavedFlight {
            SavedFlight(aircraftTailNumber: nil, altitudes: nil, createdAt: "2026-11-09T12:00:00Z", cruiseAltitudeFt: nil, departureIdent: from,
                        destinationIdent: to, id: id, picks: nil, plannedFor: nil, risk: nil, stops: [], totalDistanceNm: nil, totalEteMin: nil, totalFuelGal: nil)
        }
        let flights = [flight(3, "KMSN", "KDLH"), flight(2, "C81", "KDLH"), flight(1, "C81", "KDLH")]
        #expect(AutoLogbook.likelyFlight(flights, route: "C81 KRFD KDLH")?.id == 2)
        #expect(AutoLogbook.likelyFlight(flights, route: "C81 KUGN") == nil && AutoLogbook.likelyFlight(flights, route: "") == nil)
    }
}

/// The gateway's two writes as the logbook makes them, with no signal
/// until `online`.
@MainActor
private final class FakeGateway {
    var online = false
    var entries: [LogbookEntryRequest] = []
    var saved: [(Int, SavedTrack)] = []

    func save(_ flight: Int, _ track: SavedTrack) throws {
        guard online else { throw URLError(.notConnectedToInternet) }
        saved.append((flight, track))
    }
}
