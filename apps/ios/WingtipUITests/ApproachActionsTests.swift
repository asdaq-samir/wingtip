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
    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
    }

    @MainActor
    func testAnApproachOnTheLineIsBriefedFlownDryAndItsPlateOpened() throws {
        let app = RoutePlanning.katwToKosh()

        // Down FPL's timeline to KOSH's line, which a lazy list makes only
        // once it is scrolled near.
        let approach = app.buttons["add-approach-KOSH"].firstMatch
        // On the iPad the line is the sidebar's (CardTests.scrollTo).
        CardTests.scrollTo(approach, in: app)
        approach.tap()
        let ils = app.buttons["ILS RWY 36"].firstMatch
        XCTAssertTrue(ils.waitForExistence(timeout: 10), "no ILS RWY 36 in the menu")
        ils.tap()
        // Its transitions a submenu (ProcedureMenuItems), the approach as
        // charted first.
        let published = app.buttons["As Published"].firstMatch
        XCTAssertTrue(published.waitForExistence(timeout: 5), "no As Published under ILS RWY 36")
        published.tap()

        // The head's menu: the brief.
        let head = app.buttons["procedure-head-approach"].firstMatch
        XCTAssertTrue(head.waitForExistence(timeout: RoutePlanning.planner), "no approach head on the line")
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
        // Back and Next under the step, below the sheet's half height
        // (ApproachLessonSheet's medium detent): the sheet swiped up, to
        // full height and then down its list, as a pilot reaches them.
        let next = lesson.buttons["Next"]
        for _ in 0..<6 where !(next.exists && next.isHittable) { lesson.swipeUp() }
        XCTAssertTrue(next.wait(for: \.isHittable, toEqual: true, timeout: 5), "no Next under the dry run's step")
        next.tap()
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
