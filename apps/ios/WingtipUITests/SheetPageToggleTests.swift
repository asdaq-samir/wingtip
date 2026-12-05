import XCTest

/// The plan's sheet's two pages, Search and FPL, turned by the one round
/// toggle on the map under the 3D (the owner, 2026-11-13;
/// docs/design/rules.md §4), where the pager's dots and swipe were: the
/// toggle names where it goes and turns the page, FPL with no route is
/// the route box empty whose close goes back to Search, Fly Here from a
/// field's card lands on FPL (twice to the same field too), a card opened
/// over Search closes back to Search, leaving Search puts the keyboard
/// away (from the toggle's own test), the toggle over a card closes it, an up or down drag still sizes
/// the sheet on either page, and the
/// first launch's welcome goes on to Search, and the route's ✕ asks
/// "Clear Route?" before it clears. On the recorded answers (RecordedServers).
final class SheetPageToggleTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        CardTests.launch(["-screen", "search"], size: [])
    }

    @MainActor
    private func toggle(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["sheet-page-toggle"]
    }

    // @ipad: the sidebar's search stays over FPL, the toggle at the right
    @MainActor
    func testTheToggleTurnsThePagesAndSaysWhereItGoes() throws {
        let app = launch()
        let toggle = toggle(app)
        let search = app.searchFields[CardTests.searchPrompt]
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "no page toggle")
        XCTAssertTrue(search.waitForExistence(timeout: 20), "the sheet did not open on Search")
        XCTAssertEqual(toggle.label, "Show flight plan")
        // Any type: the dots are gone, so no result bundle shows what type
        // a drawing of them would be, and a typed query passes on any other.
        XCTAssertFalse(app.descendants(matching: .any)["sheet-page-dots"].exists, "the page dots are still drawn")

        toggle.tap()
        XCTAssertTrue(app.textFields["To"].waitForExistence(timeout: 10), "the toggle did not go to FPL")
        XCTAssertEqual(toggle.label, "Show search")
        if CardTests.split {
            // The iPad's sidebar has the height for both: the one search
            // stays at its top over FPL (PlanSheet; docs/design/ios.md §16).
            XCTAssertTrue(search.wait(for: \.isHittable, toEqual: true, timeout: 10), "the sidebar's search left the FPL page")
        } else {
            XCTAssertFalse(search.exists && search.isHittable, "the search's row is still on the FPL page")
        }

        toggle.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 10) && search.isHittable, "the toggle did not come back to Search")
        // Its tap area the map buttons' own, under the 3D at the left.
        XCTAssertGreaterThanOrEqual(toggle.frame.width, 44)
        let threeD = app.buttons["map-3d"]
        XCTAssertTrue(threeD.exists, "no 3D button")
        XCTAssertLessThan(threeD.frame.maxY, toggle.frame.minY, "the toggle is not under the 3D")
        if CardTests.split {
            // Beside the iPad's sidebar, under the map's buttons at the top
            // right (docs/design/rules.md §7).
            XCTAssertGreaterThan(toggle.frame.midX, app.frame.width / 2, "the toggle is not at the right")
        } else {
            XCTAssertLessThan(toggle.frame.midX, app.frame.width / 2, "the toggle is not at the left")
        }
        leavingSearchPutsTheKeyboardAway(app, search: search)
    }

    /// Back on Search, its field focused, the toggle to FPL puts the
    /// keyboard away. In the toggle's test, whose app ends on Search: a
    /// launch of its own cost 15 to 30 s on CI's runners.
    @MainActor
    private func leavingSearchPutsTheKeyboardAway(_ app: XCUIApplication, search: XCUIElement) {
        // At the pill the toggle rides the sheet; the search's own field up
        // takes the sheet all the way, where the map's buttons give way, so
        // the toggle is reached once the keyboard is down again.
        search.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the search field is not focused")
        // On the iPad the toggle stays at the map's top right beside the
        // sidebar, in reach with the keyboard up: the pilot turns the page
        // straight from the focused field. On the iPhone the sheet is up
        // over the faded buttons until the field is left.
        if !CardTests.split {
            // The focused field's own button, no identifier of its own:
            // Cancel up to iOS 26, Close (an ✕) on iOS 27.
            app.buttons.matching(NSPredicate(format: "identifier == '' AND (label == 'Cancel' OR label == 'Close')")).firstMatch.tap()
            // The keyboard down and the sheet at rest before the toggle:
            // iOS 27 brings the sheet down from full after the field's
            // Close, and until it has the map's buttons, the toggle with
            // them, are faded.
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Close left the keyboard up")
            CardTests.settled(toggle(app))
            if !toggle(app).isHittable {
                CardTests.drag(CardTests.grabber(app), in: app, to: CGVector(dx: 0.5, dy: 0.55))
                CardTests.settled(toggle(app))
            }
        }
        toggle(app).tap()
        XCTAssertEqual(toggle(app).label, "Show search")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed up on FPL")
    }

    /// The toggle stays in sight over a card at half, and a tap closes the
    /// card and turns the sheet (the owner, 2026-11-13).
    @MainActor
    func testTheToggleStaysOverACardAndClosesIt() throws {
        let app = CardTests.launch(["-card", "+map"], size: [])
        let card = CardTests.card(app, "card-map")
        XCTAssertTrue(card.waitForExistence(timeout: 20), "the Map card did not open")
        let toggle = toggle(app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "no page toggle over the card")
        CardTests.settled(toggle)
        XCTAssertTrue(toggle.wait(for: \.isHittable, toEqual: true, timeout: 10), "the toggle is out of reach over the card")
        XCTAssertEqual(toggle.label, "Show flight plan")
        toggle.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 10), "the toggle did not close the card")
        XCTAssertTrue(app.textFields["To"].waitForExistence(timeout: 10), "the toggle did not turn the sheet to FPL")
        XCTAssertEqual(toggle.label, "Show search")
    }

    @MainActor
    func testAnUpOrDownDragStillSizesTheSheetOnBothPages() throws {
        // The sheet is the iPhone's: the iPad's plan is in the sidebar, with
        // no sheet to size (docs/design/ios.md §16: "Avoid: a sheet over
        // the map on regular width").
        if CardTests.split { throw XCTSkip("Not on an iPad, whose sidebar holds the plan with no sheet") }
        // About motion: the sheet's spring between detents, kept.
        let app = CardTests.launch(["-screen", "search"], size: [], motion: true)
        let grabber = CardTests.grabber(app)
        let toggle = toggle(app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "no page toggle")
        for page in ["Search", "FPL"] {
            CardTests.settled(toggle)
            let half = toggle.frame.minY
            // The sheet's top at half: the map's buttons ride 24 over it.
            let top = toggle.frame.maxY + 24
            CardTests.dragDown(grabber, in: app)
            CardTests.settled(toggle)
            XCTAssertGreaterThan(toggle.frame.minY, half + 100, "the sheet did not come down on \(page)")
            XCTAssertTrue(toggle.wait(for: \.isHittable, toEqual: true, timeout: 10), "the toggle is gone at the pill on \(page)")
            // Back up to half: the grabber dragged to where the top was.
            let halfway = CGVector(dx: 0.5, dy: app.frame.height > 0 ? top / app.frame.height : 0.5)
            CardTests.drag(grabber, in: app, to: halfway)
            CardTests.settled(toggle)
            XCTAssertEqual(toggle.frame.minY, half, accuracy: 8, "the sheet did not go back up on \(page)")
            toggle.tap()
        }
    }
}
