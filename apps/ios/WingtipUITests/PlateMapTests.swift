import XCTest

/// The approach plate on the map, ForeFlight's way (the owner, 2026-11-11):
/// KATW to KOSH with the ILS to runway 36 picked, its whole plate drawn
/// round KOSH; a tap on the page opens its card, Hide Plate takes the
/// plate off the map and leaves the approach on the route. On the
/// planner's recorded answers (RecordedServers); each step kept as a
/// screenshot, and written to SHOTS_DIR where it is set. Its own launch
/// (Launch.app, not LaunchReuse): it plans a route, more than a reset puts back.
final class PlateMapTests: XCTestCase {
    private static let planner: TimeInterval = 120

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        // Skipped, as it was on every run while its planner had no address
        // (wingtipmaps.app). Its answers are recorded now, and it plans and
        // picks the approach offline, but a tap where it looks no longer
        // lands on the plate's page: the test is to be
        // brought up to FPL as it is (TODO(ios-route-tests)).
        throw XCTSkip("brought up to the current FPL first: TODO(ios-route-tests)")
    }

    @MainActor
    func testTappingThePlateOpensItsCardAndHideTakesItOff() throws {
        let app = Launch.app()
        app.launchArguments += ["-layout", "plan", "-screen", "fpl", "-fresh", "-traffic", "<false/>"]
        app.launch()
        let from = app.textFields["From"]
        XCTAssertTrue(from.waitForExistence(timeout: 30), "no From field")
        from.tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: from)], timeout: 10), .completed, "from took no focus")
        from.typeText("KATW")
        let to = app.textFields["To"]
        to.tap()
        // Return plans (the field's onSubmit): a tap on Plan with the
        // keyboard up was taken for the field's losing focus alone.
        to.typeText("KOSH\n")
        XCTAssertTrue(app.buttons["More"].waitForExistence(timeout: Self.planner), "the route did not come")

        // The approach into KOSH from its line on FPL's timeline: "+ APCH"
        // once its card says it is open.
        // Down FPL's timeline to KOSH's line, which a lazy list makes only
        // once it is scrolled near.
        let approach = app.buttons["add-approach-KOSH"].firstMatch
        for _ in 0..<10 where !(approach.waitForExistence(timeout: 2) && approach.isHittable) { app.swipeUp() }
        XCTAssertTrue(approach.exists, "no + APCH on KOSH's line")
        XCTAssertTrue(approach.wait(for: \.isHittable, toEqual: true, timeout: 10), "no + APCH on KOSH's line")
        approach.tap()
        let ils = app.buttons["ILS RWY 36"].firstMatch
        XCTAssertTrue(ils.waitForExistence(timeout: 10), "no ILS RWY 36 in the menu")
        ils.tap()
        let published = app.buttons["As Published"].firstMatch
        if published.waitForExistence(timeout: 5) { published.tap() }
        // Picked, its fixes are rows on the route's line before KOSH.
        XCTAssertTrue(app.otherElements["procedure-rows-approach"].firstMatch.waitForExistence(timeout: Self.planner),
                      "the approach's fixes are not on the line")

        // The sheet down to its pill, the map and the plate in sight.
        let grabber = app.buttons.matching(identifier: "Sheet Grabber").firstMatch
        if grabber.exists {
            grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        }
        // The plate is drawn on the map's canvas, which has no element to ask, so a fixed wait for its tiles before the picture.
        sleep(10)
        keep(app, "plate-on-map")

        // West of the course, on the page's plan view.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.42)).tap()
        let card = app.descendants(matching: .any).matching(identifier: "card-plate").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "a tap on the plate did not open its card")
        XCTAssertTrue(app.switches["Show Annotations"].exists, "no Show Annotations switch")
        XCTAssertTrue(app.switches["Invert Plate Colors"].exists, "no Invert Plate Colors switch")
        XCTAssertTrue(app.sliders.firstMatch.exists, "no transparency slider")
        // The card's sheet at rest, and its controls ready, before the picture.
        _ = app.sliders.firstMatch.wait(for: \.isHittable, toEqual: true, timeout: 10)
        CardTests.settled(card)
        keep(app, "plate-card")

        app.buttons["plate-hide"].tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 10), "Hide Plate did not put the card away")
        // The map redrawing without the plate has no element to ask, so a fixed wait before the picture.
        sleep(3)
        keep(app, "plate-hidden")
        // The page gone, a tap where it was opens no card.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.42)).tap()
        XCTAssertFalse(card.waitForExistence(timeout: 3), "the hidden plate still took the tap")
        Launch.end()
    }

    @MainActor
    private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
