import XCTest

/// The app launched and on its feet, as Apple's own UI testing runs a
/// flow: the one smoke test the macOS runner adds to the unit tests, so
/// a build that compiles but cannot show its first screen is caught on
/// CI before a phone sees it (the owner's ask, 2026-11-03, after the
/// review of the app against Apple's guidance). The flows a pilot sees
/// are the web app's Playwright specs until this app is the product.
final class LaunchTests: XCTestCase {
    @MainActor
    func testTheAppLaunchesToItsMap() throws {
        let app = XCUIApplication()
        // The servers' recorded answers (RecordedServers): no server asked.
        app.launchArguments += RecordedServers.arguments()
        // Opened on the plan with no account: the first screen is the
        // chart under the sheet (RootView), whatever the pilot last had.
        app.launchArguments += ["-screen", "fpl"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "the app did not come to the foreground")
        // A sheet or a side column is up within a few seconds; either has
        // text the pilot reads. The exact words change with the product,
        // so the test asks only that something readable is on screen: a
        // label, or a field's placeholder, since FPL with no route is the
        // empty route box, its From and To fields and no other words.
        let anyText = app.descendants(matching: .any).matching(NSPredicate(
            format: "elementType == %d OR elementType == %d",
            XCUIElement.ElementType.staticText.rawValue, XCUIElement.ElementType.textField.rawValue)).firstMatch
        XCTAssertTrue(anyText.waitForExistence(timeout: 20), "no text on the first screen")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "first screen"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The avatar beside the one search opens You at once, with no menu in
    /// between (the owner, 2026-11-10 and 2026-11-13).
    @MainActor
    func testTheAccountButtonOpensYou() throws {
        let app = XCUIApplication()
        // The servers' recorded answers (RecordedServers): no server asked.
        app.launchArguments += RecordedServers.arguments()
        // The Search page, the account button's (the FPL page has no bar),
        // fresh: else the pages the last test's scene kept come back
        // (RootView's SceneStorage), and on the iPad You stood pushed on
        // the sidebar over the search's bar (main's nightly run
        // 44927130075).
        app.launchArguments += ["-layout", "plan", "-screen", "search", "-fresh"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "the app did not come to the foreground")
        let account = app.buttons["account-button"]
        XCTAssertTrue(account.waitForExistence(timeout: 20), "no account button")
        account.tap()
        XCTAssertTrue(app.navigationBars["You"].waitForExistence(timeout: 10), "You did not open")
        XCTAssertTrue(app.buttons["settings-gear"].exists, "no Settings gear on You")
    }
}
