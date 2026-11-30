import XCTest

/// One launch of the app shared by the UI tests while their launch
/// arguments allow it: a launch cost 15 to 30 seconds on CI's simulators
/// (the result bundles of runs 46467894153 and 46477445518: "Open" to
/// "Running Foreground"), about half of CardRuleTests' 413 to 476
/// seconds a text size. Between tests the app is reset to the start a
/// fresh launch gives (the app's UITestReset: its window built again over
/// new models), the start is asserted by its mark, and the test's own
/// screen or card (`-screen`, `-card`) is then opened by a link, as the
/// launch argument opened it.
///
/// The other arguments (`-layout`, `-look`, the text size, motion or none)
/// are the process's, read into UserDefaults at launch, so a test asking
/// for others launches the app again, as does one after a test that
/// terminated it. A test that leaves state beyond the window (a form's
/// words, the pilot's library) terminates the app at its end, saying why,
/// and a class that tests the launch itself or needs its own process
/// launches with Launch.app.
@MainActor
enum LaunchReuse {
    private static var running: XCUIApplication?
    private static var arguments: [String] = []
    private static var generation = 0
    /// The arguments opened by a link in the running app rather than given
    /// to its process (RootView.openLaunched).
    private static let opened: Set<String> = ["-screen", "-card"]

    /// The app at its start, launched or reset, with the screen or card
    /// the arguments name opened.
    static func app(_ given: [String], motion: Bool = false) -> XCUIApplication {
        var process: [String] = [], open: [String] = []
        var at = 0
        while at < given.count {
            if opened.contains(given[at]), at + 1 < given.count {
                open += given[at...at + 1]
                at += 2
            } else {
                process.append(given[at])
                at += 1
            }
        }
        let fresh = Launch.app(motion: motion)
        fresh.launchArguments += process + ["-uitest"]
        guard let running, arguments == fresh.launchArguments, running.state == .runningForeground else {
            // A launch of its own: the screen or card as its arguments, as
            // before, with no link to pay for (each XCUIApplication.open
            // took 7 to 10 s on CI, run 46494668460).
            arguments = fresh.launchArguments
            fresh.launchArguments += open
            fresh.launch()
            XCTAssertTrue(fresh.wait(for: .runningForeground, timeout: 30), "the app did not come to the foreground")
            (Self.running, generation) = (fresh, 0)
            return fresh
        }
        // The start a fresh launch gives, before anything of the test's:
        // the new window's mark, up only while no card is open.
        generation += 1
        running.open(link("uitest-reset", []))
        let start = running.descendants(matching: .any)["uitest-start-\(generation)"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "the app is not at its start (reset \(generation))")
        // Opened even with nothing to open, which takes the mark away
        // before the test looks (the accessibility audits among them).
        running.open(link("uitest-open", open))
        XCTAssertTrue(start.waitForNonExistence(timeout: 10), "the start mark stayed up")
        return running
    }

    private static func link(_ host: String, _ arguments: [String]) -> URL {
        var parts = URLComponents()
        parts.scheme = "wingtipmaps"
        parts.host = host
        if !arguments.isEmpty { parts.queryItems = arguments.map { URLQueryItem(name: "arg", value: $0) } }
        guard let url = parts.url else { preconditionFailure("no link for \(host)") }
        return url
    }
}
