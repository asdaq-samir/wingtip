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
        return app
    }
}
