import XCTest

/// How AccessibilityAuditTests reaches each screen before it is audited:
/// the pages opened one after another in one app, the sheet raised, and
/// the map and the sheet at rest, so the audit reads what a pilot sees.
extension AccessibilityAuditTests {
    /// The sheet brought up to its full height, so the audit reads what
    /// the pilot sees there: at the pill's or half height the rest of the
    /// sheet is laid out under the screen's foot, and every text there was
    /// reported cut short or faint.
    ///
    /// Dragged by the system's own grabber, never by a point of the
    /// screen: the drag used to start at a fixed fraction of the screen's
    /// height, and where the sheet opened (at half height, RootView's
    /// detent, not the pill) that point was inside the strip's content, on
    /// or near its "Where to?" card. A press there went to the content, the
    /// sheet stayed down, and the audit read the walkthrough or a sheet
    /// half under the screen's foot (a run of 2026-11-09). The
    /// grabber is above everything the sheet holds, and the sheet says when
    /// it is up: the grabber's value is "Expanded", which the test waits
    /// for, and then for the sheet to stop moving, rather than sleeping.
    ///
    /// Not on an iPad, whose full-screen layout has no sheet to raise
    /// (SplitLayout: the plan in the sidebar, the figures over the map):
    /// there the drag only panned the map. It waits instead for the map to
    /// show, its loading mark gone (MapLoading, at ChartMap.revealCap's
    /// 2.5 s at most), so the audit reads the map and not the mark.
    @MainActor
    func raiseTheSheet(_ app: XCUIApplication) {
        if UIDevice.current.userInterfaceIdiom == .pad {
            mapShown(app)
            return
        }
        let grabber = app.buttons["Sheet Grabber"]
        XCTAssertTrue(grabber.waitForExistence(timeout: 20), "the sheet has no grabber to raise it by")
        // Dragged again if the first drag left it at half: with no motion a
        // drag let go early can settle back (run 46456329118, the native
        // look's strip), where the sheet's spring had carried it up.
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05))
        let up = NSPredicate(format: "value == %@", "Expanded")
        for _ in 0..<3 where grabber.value as? String != "Expanded" {
            grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: top)
            _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: up, object: grabber)], timeout: 4)
        }
        XCTAssertEqual(grabber.value as? String, "Expanded", "the sheet did not come up: \(grabber.value ?? "no value")")
        // The sheet at rest, so the audit's screenshot is of it still.
        XCTAssertTrue(CardTests.settled(grabber, timeout: 10), "the sheet was still moving after 10 s")
    }

    /// The pages audited in one app, as a pilot opens them (a launch cost
    /// 15 to 30 s on CI's runners): each put away by its close (Back off
    /// the iPad's sidebar), the next opened by its link (CardTests.open).
    /// The layout said, as the simulator keeps the last one picked.
    @MainActor
    func auditInTurn(_ screens: [String], _ arguments: [String] = []) throws {
        var app: XCUIApplication?
        for screen in screens {
            let shown: XCUIApplication
            if let app {
                let close = CardTests.close(app)
                (close.exists && close.isHittable ? close : CardTests.back(app)).tap()
                shown = CardTests.open(.link(screen), size: arguments, in: app)
            } else {
                shown = launch(["-layout", "plan", "-screen", screen] + arguments)
            }
            app = shown
            if screen == "fpl" { raiseTheSheet(shown) } else { settle(shown) }
            if screen == "emergency" { positionSaid(shown) }
            try audit(shown, screen)
        }
    }

    /// A page or the search opened by its link brings the sheet up by
    /// itself (RootView.openScreen): the audit waits for the map shown, as
    /// raiseTheSheet does on the iPad, and for the sheet's grabber, where
    /// the page has one, at rest. Was a fixed 2 s (4 s on the iPad).
    @MainActor
    func settle(_ app: XCUIApplication) {
        mapShown(app)
        let grabber = app.buttons["Sheet Grabber"]
        if grabber.exists { XCTAssertTrue(CardTests.settled(grabber, timeout: 10), "the sheet was still moving after 10 s") }
    }

    /// The emergency assistant's Best Fields with no fix says "Finding your
    /// position…" and, once the GPS has given nothing for its waitS
    /// (10 s, EmergencyFieldsSection), "No GPS Position" in its place. The
    /// audit waits for that swap (or a fix) to be done: run 47167161484's
    /// screen recording shows the swap halfway through the Dynamic Type
    /// check, which grows the text and reads it again, and the row it had
    /// read was gone ("Dynamic Type font sizes are unsupported", no
    /// element, twice); the runs that passed audited before or after it.
    /// Its 20 s are the app's 10 s and the time the page took to open.
    @MainActor
    func positionSaid(_ app: XCUIApplication) {
        let finding = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Finding your position")).firstMatch
        XCTAssertTrue(finding.waitForNonExistence(timeout: 20), "the emergency assistant was still finding the position")
    }

    /// Until the map's loading mark is gone: the map is shown.
    @MainActor
    func mapShown(_ app: XCUIApplication) {
        // A typed query: one over every element type read the app's whole
        // tree at each poll, and the five rebuilt pages took 56 s longer
        // than with the fixed sleeps (run 46456329118).
        let loading = app.activityIndicators["map-loading"]
        XCTAssertTrue(loading.waitForNonExistence(timeout: 15), "the map did not show")
        // On the iPad, the map beside the plan, the recorded airports' marks
        // drawn too: the map at rest as a pilot's warm app has it. CI's first
        // test on a cold simulator audited it while still drawing and the
        // audit ran out of its time (code -56, run 46542019024).
        // On the planner's servers (RecordedServers.live) none are drawn.
        if UIDevice.current.userInterfaceIdiom == .pad, !RecordedServers.live {
            XCTAssertTrue(app.buttons["airport-mark"].firstMatch.waitForExistence(timeout: 30), "no airport drawn on the map")
        }
    }
}
