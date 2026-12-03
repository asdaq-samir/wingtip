import XCTest

/// The map's buttons ride the sheet's top at the right, just above the
/// search row (the owner, 2026-11-11; docs/design/rules.md §7): over the
/// sheet at half and at the pill, at the screen's right edge, each a full
/// tap target, and out of reach with the sheet at full height, as Maps'
/// give way. Offline, at the default text size and accessibility XXL
/// (CardTests.sizes); the sheet's height read off its grabber's value,
/// and dragged by it (CardTests.drag). On the iPad (CardTests.split) there
/// is no sheet: they stand at the map's top right beside the sidebar.
final class MapButtonsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    // @ipad: the buttons at the map's top right beside the sidebar, with no sheet to ride
    @MainActor
    func testTheMapsButtonsRideTheSheetsTop() throws {
        for size in CardTests.sizes {
            let app = CardTests.launch(["-screen", "search"], size: size.arguments)
            let map = app.buttons["map-settings"]
            let search = app.searchFields[CardTests.searchPrompt]
            XCTAssertTrue(map.appears(timeout: 20), "no map button at \(size.name)")
            XCTAssertTrue(search.appears(timeout: 20), "no search at \(size.name)")
            if CardTests.split {
                assertBesideTheSidebar(map, in: app, at: size.name)
                continue
            }
            let grabber = CardTests.grabber(app)
            CardTests.settled(map)
            assertOverTheSheet(map, search: search, in: app, at: "half, \(size.name)")

            // Down to the pill: the buttons come down with it.
            let halfY = map.frame.minY
            CardTests.dragDown(grabber, in: app)
            CardTests.settled(map)
            XCTAssertGreaterThan(map.frame.minY, halfY + 100, "the buttons did not come down with the sheet at \(size.name)")
            assertOverTheSheet(map, search: search, in: app, at: "pill, \(size.name)")

            // All the way up: they give way.
            CardTests.dragUp(grabber, in: app)
            CardTests.settled(grabber)
            XCTAssertEqual(grabber.value as? String, "Expanded", "the sheet did not go to full height at \(size.name)")
            XCTAssertFalse(map.exists && map.isHittable, "the map's buttons are still in reach over a full sheet at \(size.name)")
        }
    }

    /// The iPad's: no sheet to ride (docs/design/ios.md §16), so the
    /// buttons stay at the map's top right beside the sidebar (rules.md §7,
    /// MapButtonsDock), each a full tap and tappable.
    @MainActor
    private func assertBesideTheSidebar(_ map: XCUIElement, in app: XCUIApplication, at context: String) {
        CardTests.settled(map)
        XCTAssertTrue(map.becomesHittable(timeout: 20), "the map button is out of reach at \(context)")
        XCTAssertLessThan(map.frame.minY, app.frame.height / 4, "the map button is not at the map's top at \(context)")
        XCTAssertEqual(map.frame.maxX, app.frame.maxX, accuracy: 24, "the map button is not at the right edge at \(context)")
        XCTAssertGreaterThanOrEqual(map.frame.height, 44, "the map button's tap is under 44 points at \(context)")
    }

    /// The map button just above the search row, at the screen's right,
    /// a 44-point tap at least, and tappable.
    @MainActor
    private func assertOverTheSheet(_ map: XCUIElement, search: XCUIElement, in app: XCUIApplication, at context: String) {
        let hittable = map.becomesHittable(timeout: 20)
        XCTAssertTrue(hittable, "the map button is out of reach at \(context)")
        if !hittable { attachWhatCovers(map, in: app, at: context) }
        XCTAssertLessThanOrEqual(map.frame.maxY, search.frame.minY, "the map button is not above the search at \(context)")
        // The group (Map, My Position, Ask) sits within a few rows of
        // the sheet's top, not left at the top of the screen.
        XCTAssertGreaterThan(map.frame.minY, search.frame.minY - 260, "the map button is not riding the sheet at \(context)")
        XCTAssertEqual(map.frame.maxX, app.frame.maxX, accuracy: 24, "the map button is not at the right edge at \(context)")
        XCTAssertGreaterThanOrEqual(map.frame.height, 44, "the map button's tap is under 44 points at \(context)")
    }

    /// SpringBoard's alerts, read first: a system alert (the location
    /// question on a fresh simulator) stands over the app, out of its tree.
    @MainActor
    private static func springBoardAlerts() -> String {
        let alerts = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts
        guard alerts.count > 0 else { return "SpringBoard: no alert" }
        return alerts.allElementsBoundByIndex.map { alert in
            "SpringBoard alert '\(alert.label)' \(alert.frame), buttons: " + alert.buttons.allElementsBoundByIndex.map(\.label).joined(separator: ", ")
        }.joined(separator: "\n")
    }

    /// What the screen and the accessibility tree held when the button was
    /// out of reach, kept with the result. Run 46928446528 (iPhone 2, at
    /// half, accessibility XXL) found the button drawn where it belongs,
    /// {{346, 332}, {44, 44}}, but with no point of it that the system's
    /// accessibility hit test gave back (visible point {-1, -1}), while the
    /// tree held MapKit's own place labels, which no run on the Mac shows.
    /// The whole tree with frames names what lies over that square.
    /// XCTest has no public call for the element the hit test answers at
    /// a point, so the tree and the screenshot are what there is.
    @MainActor
    private func attachWhatCovers(_ map: XCUIElement, in app: XCUIApplication, at context: String) {
        // XCTest's own reasons: the button's hit point as its snapshot
        // computes it, and the element its accessibility hit test gives at
        // the button's centre (XCTestHitTest), named in the app's tree.
        let centre = CGPoint(x: map.frame.midX, y: map.frame.midY)
        let reasons = Self.springBoardAlerts() + "\n" + XCTestHitTest.hitPoint(of: map) + "\n" + XCTestHitTest.element(at: centre, in: app)
        let tree = XCTAttachment(string: "The map button: \(map.frame)\n\(reasons)\n\n" + app.debugDescription)
        tree.name = "Accessibility tree, the map button out of reach at \(context)"
        tree.lifetime = .keepAlways
        add(tree)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Screen, the map button out of reach at \(context)"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
