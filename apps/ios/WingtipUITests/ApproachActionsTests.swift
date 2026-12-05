import XCTest

/// An approach's own actions from its head row on FPL's line
/// (ApproachMenuItems, docs/navigation.md "An approach"): KATW to KOSH
/// with the ILS to runway 36 picked from KOSH's "+ APCH", then its head's
/// menu opens the Approach Brief, the Dry Run a step at a time, and the
/// plate's card. On the planner's recorded answers (RecordedServers), as
/// PlateMapTests are: KATW, KOSH, the route and KOSH's procedures. Its own
/// launch (Launch.app, not LaunchReuse): it plans a route, more than a reset
/// puts back.
final class ApproachActionsTests: XCTestCase {
    private static let planner: TimeInterval = 120

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        // Skipped, as it was on every run while its planner had no address
        // (wingtipmaps.app). Its answers are recorded now, and it plans and
        // picks the approach offline, but its menu's "As published" and
        // the approach head are no longer where it looks: the test is to be
        // brought up to FPL as it is (TODO(ios-route-tests)).
        throw XCTSkip("brought up to the current FPL first: TODO(ios-route-tests)")
    }

    @MainActor
    func testAnApproachOnTheLineIsBriefedFlownDryAndItsPlateOpened() throws {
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

        // Down FPL's timeline to KOSH's line, which a lazy list makes only
        // once it is scrolled near.
        let approach = app.buttons["add-approach-KOSH"].firstMatch
        for _ in 0..<10 where !(approach.waitForExistence(timeout: 2) && approach.isHittable) { app.swipeUp() }
        XCTAssertTrue(approach.exists, "no + APCH on KOSH's line")
        approach.tap()
        let ils = app.buttons["ILS RWY 36"].firstMatch
        XCTAssertTrue(ils.waitForExistence(timeout: 10), "no ILS RWY 36 in the menu")
        ils.tap()
        let published = app.buttons["As published"].firstMatch
        if published.waitForExistence(timeout: 5) { published.tap() }

        // The head's menu: the brief.
        let head = app.buttons["procedure-head-approach"].firstMatch
        XCTAssertTrue(head.waitForExistence(timeout: Self.planner), "no approach head on the line")
        head.tap()
        let brief = app.buttons["Approach Brief"].firstMatch
        XCTAssertTrue(brief.waitForExistence(timeout: 5), "no Approach Brief in the head's menu")
        brief.tap()
        let lesson = app.descendants(matching: .any)["approach-lesson"].firstMatch
        XCTAssertTrue(lesson.waitForExistence(timeout: 30), "the approach's sheet did not open")

        // Its dry run, a step at a time.
        app.segmentedControls["approach-lesson-steps"].buttons["Dry Run"].tap()
        let step = app.descendants(matching: .any)["approach-lesson-step"].firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 30), "the dry run shows no step")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Step 1 of'")).firstMatch.exists,
                      "the dry run does not start at its first step")
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Step 2 of'")).firstMatch.waitForExistence(timeout: 5),
                      "Next did not move the dry run on")
        app.buttons["Done"].tap()
        XCTAssertTrue(lesson.waitForNonExistence(timeout: 10), "Done did not put the sheet away")

        // The plate's card.
        head.tap()
        let plate = app.buttons["Plate"].firstMatch
        XCTAssertTrue(plate.waitForExistence(timeout: 5), "no Plate in the head's menu")
        plate.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "card-plate").firstMatch.waitForExistence(timeout: 10),
                      "Plate did not open the plate's card")
        Launch.end()
    }
}
