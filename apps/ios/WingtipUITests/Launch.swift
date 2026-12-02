import XCTest

/// The app as every UI test starts it, each concern in its own block.
enum Launch {
    /// The app, not yet launched, with what every UI test asks of it.
    /// `motion: true` for a test about motion itself (a drag's spring, a
    /// sheet riding a gesture), which keeps the app's animations.
    @MainActor
    static func app(motion: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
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
        return app
    }
}
