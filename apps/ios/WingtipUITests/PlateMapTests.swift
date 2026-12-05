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
        // The route's timeline, its first line the departure's, drawn once
        // the planner's course is in (RouteTimelineSection): the route
        // box's ••• ("More") is there before any route, so it says nothing
        // of one.
        XCTAssertTrue(app.buttons["timeline-mark-KATW"].waitForExistence(timeout: Self.planner), "the route did not come")

        // The approach into KOSH from its line on FPL's timeline: "+ APCH"
        // once its card says it is open.
        // Down FPL's timeline to KOSH's line, which a lazy list makes only
        // once it is scrolled near.
        let approach = app.buttons["add-approach-KOSH"].firstMatch
        // On the iPad the line is the sidebar's (CardTests.scrollTo).
        CardTests.scrollTo(approach, in: app)
        XCTAssertTrue(approach.wait(for: \.isHittable, toEqual: true, timeout: 10), "no + APCH on KOSH's line")
        approach.tap()
        let ils = app.buttons["ILS RWY 36"].firstMatch
        XCTAssertTrue(ils.waitForExistence(timeout: 10), "no ILS RWY 36 in the menu")
        ils.tap()
        // Its transitions a submenu (ProcedureMenuItems), the approach as
        // charted first.
        let published = app.buttons["As Published"].firstMatch
        XCTAssertTrue(published.waitForExistence(timeout: 5), "no As Published under ILS RWY 36")
        published.tap()
        // Picked, its fixes are rows on the route's line before KOSH.
        XCTAssertTrue(app.otherElements["procedure-rows-approach"].firstMatch.waitForExistence(timeout: Self.planner),
                      "the approach's fixes are not on the line")

        // The sheet down to its pill, the map and the plate in sight.
        let grabber = app.buttons.matching(identifier: "Sheet Grabber").firstMatch
        if grabber.exists {
            grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        }
        // The page itself is drawn on the map's canvas, with no element to
        // ask, but the fixes' tags go on the map once it is (PlateLayer:
        // the page's overlay added, then its tags, each an element whose
        // label is its lines, the fix's name first: PlateTagLines.spoken):
        // POBER, the outer marker. Not its row on FPL's line ("POBER", and
        // its ring's "POBER: more"), in sight beside the map on the iPad.
        let tag = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'POBER, '")).firstMatch
        XCTAssertTrue(tag.waitForExistence(timeout: Self.planner), "the plate is not on the map: no POBER tag")
        keep(app, "plate-on-map")

        // West of the course, on the page's plan view: 100 points left of
        // the outer marker's tag, clear of the course and the missed
        // approach, whose taps are the leg's (PlateLayer.tapIsCourse).
        // Kept as a point of the screen, for the tap once the page is gone.
        let west = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: tag.frame.minX - 100, dy: tag.frame.midY))
        west.tap()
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
        // The page and its tags come off the map together (PlateLayer.remove).
        XCTAssertTrue(tag.waitForNonExistence(timeout: 10), "Hide Plate left the plate's tags on the map")
        keep(app, "plate-hidden")
        // The page gone, a tap where it was opens no card.
        west.tap()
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
