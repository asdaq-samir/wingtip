import XCTest

/// KATW to KOSH planned from FPL's From and To on the planner's recorded
/// answers (RecordedServers), as a pilot plans one: the start of every UI
/// test that needs a route (ApproachActionsTests, PlateMapTests,
/// RouteFitTests), each its own launch (Launch.app, not LaunchReuse), as
/// a route is more than a reset puts back.
enum RoutePlanning {
    /// The planner's answer, the route's and the procedures' after it.
    static let planner: TimeInterval = 120

    /// The app launched at FPL with KATW to KOSH planned, once the route's
    /// timeline shows its departure.
    @MainActor
    static func katwToKosh() -> XCUIApplication {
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
        XCTAssertTrue(app.buttons["timeline-mark-KATW"].waitForExistence(timeout: planner), "the route did not come")
        return app
    }
}
