import Foundation
import Testing
@testable import WingtipKit

/// The UI tests' recorded answers (RecordedAnswers, WingtipKit/Recorded,
/// scripts/dev/record-ios.py): a request finds its recording by method,
/// path and the query members that say what is asked, and each recorded
/// body still decodes as the generated model it was recorded as, so a
/// server's change of shape fails here, in seconds, before a UI test.
struct RecordedAnswersTests {
    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Recorded")

    static let book = RecordedAnswers.Book(dir: folder, misses: nil)

    private static func url(_ text: String) -> URL { URL(string: "https://wingtipmaps.app\(text)")! }

    @Test func aRequestFindsItsRecordingWhateverTheBoxOrTime() {
        let book = RecordedAnswers.Book(dir: Self.folder, answers: [
            .init(method: "GET", path: "/api/planner/airports/in-view", query: ["reporting": "true"], status: 200, body: "world.json"),
            .init(method: "GET", path: "/api/planner/airports/in-view", status: 200, body: "box.json"),
            .init(method: "GET", path: "/api/planner/course", query: ["dep": "KATW", "dest": "KOSH"], status: 200, body: "course.json"),
        ])
        #expect(book.answer(method: "GET", url: Self.url("/api/planner/airports/in-view?south=-90&reporting=true"))?.body == "world.json")
        #expect(book.answer(method: "GET", url: Self.url("/api/planner/airports/in-view?south=42.9&west=-89.2"))?.body == "box.json")
        #expect(book.answer(method: "GET", url: Self.url("/api/planner/course?dep=KATW&dest=KOSH&depart=2026-11-30T12:00:00Z"))?.body == "course.json")
        #expect(book.answer(method: "GET", url: Self.url("/api/planner/course?dep=KATW&dest=KMSN")) == nil)
        #expect(book.answer(method: "POST", url: Self.url("/api/planner/course?dep=KATW&dest=KOSH")) == nil)
    }

    @Test func everyChartTileFindsTheOneTile() {
        let book = RecordedAnswers.Book(dir: Self.folder, answers: [
            .init(method: "GET", path: "/api/planner/chart-tile/", status: 200, body: "tile.jpg", prefix: true),
        ])
        #expect(book.answer(method: "GET", url: Self.url("/api/planner/chart-tile/sec/9/128/189@2x.png?c=10-29-2026&r=10"))?.body == "tile.jpg")
        #expect(book.answer(method: "GET", url: Self.url("/api/planner/chart-tile/tac/11/520/760@3x.png"))?.body == "tile.jpg")
        #expect(book.answer(method: "GET", url: Self.url("/api/planner/chart")) == nil)
    }

    @Test func chartTilesAndOtherSitesAreQuiet() {
        #expect(RecordedAnswers.quiet("/api/planner/chart-tile/sec/9/128/189@2x.png"))
        #expect(RecordedAnswers.quiet("/wiki/Oshkosh.jpg"))
        #expect(!RecordedAnswers.quiet("/api/planner/course"))
        #expect(!RecordedAnswers.quiet("/api/planner/airport-diagram/KOSH/36.png"))
    }

    @Test func everyRecordingIsThere() throws {
        #expect(!Self.book.answers.isEmpty, "no recordings in \(Self.folder.path)")
        for answer in Self.book.answers {
            if let body = answer.body {
                #expect(FileManager.default.fileExists(atPath: Self.folder.appendingPathComponent(body).path), "\(body) is missing")
            }
        }
    }

    /// Each typed body decoded as its model, with the planner's decoder.
    @Test func everyTypedBodyDecodesAsItsModel() throws {
        for answer in Self.book.answers {
            guard let type = answer.type, let body = answer.body else { continue }
            let data = try Data(contentsOf: Self.folder.appendingPathComponent(body))
            guard let decode = Self.models[type] else {
                Issue.record("\(answer.path) is recorded as \(type), which RecordedAnswersTests.models does not list")
                continue
            }
            do {
                try decode(data)
            } catch {
                Issue.record("\(answer.path) no longer decodes as \(type): \(error)")
            }
        }
    }

    private static func model<T: Decodable & SendableMetatype>(_: T.Type) -> @Sendable (Data) throws -> Void {
        { _ = try Planner.json.decode(T.self, from: $0) }
    }

    /// The generated models the recordings name (record-ios.py's `type`).
    static let models: [String: @Sendable (Data) throws -> Void] = [
        "APIAircraftProfiles": model(APIAircraftProfiles.self),
        "APIAirportAtis": model(APIAirportAtis.self),
        "APIAirportPhotos": model(APIAirportPhotos.self),
        "APIAirportPlace": model(APIAirportPlace.self),
        "APIAirportRvr": model(APIAirportRvr.self),
        "APIAirportServices": model(APIAirportServices.self),
        "APIAirportsInView": model(APIAirportsInView.self),
        "APIBriefing": model(APIBriefing.self),
        "APIChartInfo": model(APIChartInfo.self),
        "APICheckpoints": model(APICheckpoints.self),
        "APIClassBResponse": model(APIClassBResponse.self),
        "APIClearanceWords": model(APIClearanceWords.self),
        "APICourse": model(APICourse.self),
        "APIFlightPlates": model(APIFlightPlates.self),
        "APIFlowAtAirports": model(APIFlowAtAirports.self),
        "APILibrary": model(APILibrary.self),
        "APINotamsRanked": model(APINotamsRanked.self),
        "APIOfflineCatalog": model(APIOfflineCatalog.self),
        "APIPlateOverlay": model(APIPlateOverlay.self),
        "APIPlateStates": model(APIPlateStates.self),
        "APIProcedureDrawing": model(APIProcedureDrawing.self),
        "APIProcedureList": model(APIProcedureList.self),
        "APIRouteOptions": model(APIRouteOptions.self),
        "APIRouteProfile": model(APIRouteProfile.self),
        "APITfrs": model(APITfrs.self),
        "APITraffic": model(APITraffic.self),
    ]
}
