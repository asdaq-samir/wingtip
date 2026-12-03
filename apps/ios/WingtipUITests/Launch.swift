import XCTest

/// The app as every UI test starts it, each concern in its own block.
enum Launch {
    /// The app, not yet launched, with what every UI test asks of it.
    /// `motion: true` for a test about motion itself (a drag's spring, a
    /// sheet riding a gesture), which keeps the app's animations. The last
    /// test's app is ended first (`end`), unless `keep` (LaunchReuse's reset
    /// of a running app).
    @MainActor
    static func app(motion: Bool = false, keep: Bool = false) -> XCUIApplication {
        if !keep { end() }
        let app = XCUIApplication()
        // The command file the app watches (UITestReset): how the last
        // test's app is told to end itself (`end`), and LaunchReuse's reset.
        app.launchArguments += ["-uitest", "-uitest-commands", commands.path]
        // No motion (UITestMotion in the app): every animation ends at once,
        // so a test waits on the screen's state, not on a spring.
        if !motion { app.launchArguments.append("-uitest-no-motion") }
        // The servers' recorded answers (RecordedServers): no server asked,
        // unless the test set RecordedServers.live first.
        app.launchArguments += RecordedServers.arguments()
        // The app's log stays in the system log, not copied to its stderr.
        // Xcode launches it with OS_ACTIVITY_DT_MODE, and XCTest's query
        // inside the app logs every element it reads: 694,000 lines (80 MB)
        // in one CI shard, written down a pipe on the main thread. Once the
        // pipe backed up, the writes blocked the query and the test failed
        // "Timed out while evaluating UI query" (#653; the spindump in run
        // 46775583747's iPad 1 bundle, the app's main thread in writev). With
        // it off, CardSmokeTests' app wrote 875 bytes, not 2.1 MB.
        app.launchEnvironment["OS_ACTIVITY_DT_MODE"] = "NO"
        last = app
        return app
    }

    /// The command file the app watches (UITestReset), the runner's.
    static let commands = FileManager.default.temporaryDirectory.appendingPathComponent("uitest-commands.txt")
    @MainActor private static var last: XCUIApplication?

    /// The last test's app ended by itself, before the next launch and
    /// where a test ends its app, never by XCTest's terminate. A launch over
    /// a running app, or terminate(), has xcodebuild end it, and while the
    /// new simulator's wallpaper prewarm ran (SpringBoard's
    /// posterboardupdate.prewarm, CPU, memory, disk and GPU intensive)
    /// xcodebuild took up to 100 s to act on it, past XCTest's 60 s ("Failed
    /// to terminate", run 47087146493 iPad-1). Waiting for that task before
    /// the tests cost 7 to 19 minutes a shard (run 47092831017): SpringBoard
    /// handed it to dasd 16 minutes after the boot on CI's runner (run
    /// 47102398589's dasd log), about 20 s after it on the Mac. The app
    /// reads `exit` from the file and exits; the file is emptied once it
    /// has, so the next launch reads no `exit` of its own.
    @MainActor
    static func end() {
        defer { try? Data().write(to: commands) }
        guard let app = last, app.state != .notRunning else { return }
        last = nil
        if let file = try? FileHandle(forWritingTo: commands) {
            _ = try? file.seekToEnd()
            try? file.write(contentsOf: Data("exit\n".utf8))
            try? file.close()
        } else {
            try? Data("exit\n".utf8).write(to: commands)
        }
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 30), "the last test's app did not end itself")
    }
}
