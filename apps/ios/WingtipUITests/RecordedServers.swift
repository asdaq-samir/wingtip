import XCTest

/// The planner's and gateway's answers from recordings (the app's
/// RecordedAnswers, WingtipKit's Recorded folder, made by
/// scripts/dev/record-ios.py): every launch helper passes them, so no UI
/// test waits on a server, and a call the app makes with no recording
/// fails the test with its path. A test that must reach the real server
/// launches with `RecordedServers.live` set.
enum RecordedServers {
    /// Set by a test that must ask the real servers, for its own launches.
    nonisolated(unsafe) static var live = false

    private final class Marker {}

    /// The folder the app reads the answers from, the test bundle's on the
    /// simulator's disk.
    static var folder: String {
        Bundle(for: Marker.self).url(forResource: "Recorded", withExtension: nil)?.path ?? ""
    }

    /// The launch arguments, a fresh misses file each launch, checked when
    /// the test that launched ends (Watcher's teardown block).
    static func arguments() -> [String] {
        // TEST_RUNNER_RECORDED_OFF=1: the whole run against the build's host,
        // to tell a recording's part in a failure from the app's.
        guard !live, ProcessInfo.processInfo.environment["RECORDED_OFF"] == nil else { return [] }
        // One misses file for the runner, emptied here: the path the same
        // each launch, so LaunchReuse can share a launch between tests (its
        // arguments unchanged), and each test, launched or reset, checks
        // only the misses made since (LaunchReuse builds its arguments for
        // every test, and one test runs at a time).
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("recorded-misses.txt")
        try? FileManager.default.removeItem(at: file)
        Watcher.current?.addTeardownBlock { assertNoMisses(in: file) }
        // record-ios.py's discovery: each miss asked of the live stack
        // (TEST_RUNNER_RECORDED_FROM), so the run walks the whole flow.
        let from = ProcessInfo.processInfo.environment["RECORDED_FROM"].map { ["-uitest-recorded-from", $0] } ?? []
        return ["-uitest-recorded", folder, "-uitest-recorded-misses", file.path] + from
    }

    /// The planner's and gateway's calls a launch made with no recording;
    /// each fails the test, naming its path. Every line is logged too
    /// (`recorded-miss: {json}`), the quiet ones with them (chart
    /// tiles, other sites), which are answered 404 and fail nothing: record-ios.py reads them.
    static func assertNoMisses(in file: URL) {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return }
        let lines = Set(text.split(separator: "\n").map(String.init)).sorted()
        for line in lines {
            print("recorded-miss: \(line)")
            guard let miss = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let path = miss["path"] as? String, miss["quiet"] == nil, miss["answered"] == nil else { continue }
            XCTFail("no recorded answer for \(miss["method"] ?? "") \(path): record it with scripts/dev/record-ios.py")
        }
    }

    /// The test running, for its teardown block, and the live switch put
    /// back after each: the bundle's principal class (project.yml's
    /// NSPrincipalClass), so it watches from the first test.
    @objc(RecordedServersWatcher)
    final class Watcher: NSObject, XCTestObservation {
        nonisolated(unsafe) static var current: XCTestCase?

        override init() {
            super.init()
            XCTestObservationCenter.shared.addTestObserver(self)
        }

        func testCaseWillStart(_ testCase: XCTestCase) {
            Self.current = testCase
            RecordedServers.live = false
        }

        func testCaseDidFinish(_ testCase: XCTestCase) {
            Self.current = nil
        }
    }
}
