import XCTest

/// One launch of the app shared by the UI tests while their launch
/// arguments allow it: a launch cost 15 to 30 seconds on CI's simulators
/// (the result bundles of runs 46467894153 and 46477445518: "Open" to
/// "Running Foreground"), about half of CardRuleTests' 413 to 476
/// seconds a text size. Between tests the app is reset to the start a
/// fresh launch gives (the app's UITestReset: its window built again over
/// new models), the start is asserted by its mark, and the test's own
/// screen or card (`-screen`, `-card`) is then opened, as the launch
/// argument opened it, each asked by a line of the command file the app
/// watches (`-uitest-commands`): a link by XCUIApplication.open took 7 to
/// 10 s (run 46494668460), as long as a launch.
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
    /// Off: every test launches the app of its own. On CI the reset left a
    /// window whose taps landed behind the plan's sheet after a card had been
    /// open (runs 46522978886 and 46529595339: "card-ask did not open", "the
    /// search is still in reach", on the iPhone and the iPad), twice through,
    /// the second after the reset waited a main-queue turn. Back on once a
    /// proof of the reset alone is green.
    private static let reuse = false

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
        fresh.launchArguments += process + ["-uitest", "-uitest-commands", commands.path]
        guard reuse, let running, arguments == fresh.launchArguments, running.state == .runningForeground else {
            // A launch of its own: the screen or card as its arguments, as
            // before, with no command to wait on.
            arguments = fresh.launchArguments
            fresh.launchArguments += open
            // Empty, so the new launch runs no command the last one was given.
            try? Data().write(to: commands)
            fresh.launch()
            XCTAssertTrue(fresh.wait(for: .runningForeground, timeout: 30), "the app did not come to the foreground")
            (Self.running, generation) = (fresh, 0)
            return fresh
        }
        // The start a fresh launch gives, before anything of the test's:
        // the new window's mark, up only while no card is open.
        generation += 1
        ask(["reset"])
        let start = running.descendants(matching: .any)["uitest-start-\(generation)"]
        XCTAssertTrue(start.appears(timeout: 20), "the app is not at its start (reset \(generation))")
        // Opened even with nothing to open, which takes the mark away
        // before the test looks (the accessibility audits among them).
        ask(["open"] + open)
        XCTAssertTrue(start.disappears(timeout: 10), "the start mark stayed up")
        return running
    }

    /// The command file the app watches (UITestReset), the runner's.
    private static let commands = FileManager.default.temporaryDirectory.appendingPathComponent("uitest-commands.txt")

    /// A line for the app: written to the end of the file, which it reads.
    private static func ask(_ words: [String]) {
        guard let file = try? FileHandle(forWritingTo: commands) else {
            XCTFail("no command file at \(commands.path)")
            return
        }
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data((words.joined(separator: " ") + "\n").utf8))
    }
}
