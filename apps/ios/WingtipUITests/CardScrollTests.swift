import XCTest

/// The scrolling rule (the owner, 2026-11-10), at the default text size
/// and at accessibility XXL: at half height a drag up grows the card
/// before its rows move, and at full a drag down from the top lowers it;
/// and a form with an edit asks before it is thrown away. The sheet's
/// height is read off its grabber's value, as the accessibility audit
/// reads it. A card's title and close in sight scrolled to the end are
/// CardRuleTests' (its walk opens those cards), as are the last row
/// reached and Back keeping the list's place (testAPageOpenedInACard
/// GoesBackToTheCard). Sideways rows (the airport card's pictures, the
/// route's pills) need the planner's answers and are left to the flows
/// that have them.
final class CardScrollTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    /// At half a drag up grows the card first, its first row where it was;
    /// at full a drag down from the top lowers it.
    @MainActor
    func testADragGrowsAndLowersTheCardBeforeItScrolls() throws {
        // The sheet's detents are the iPhone's: the iPad's card is in the
        // inspector, a column with no height to drag (docs/design/ios.md
        // §16: "Avoid: a sheet over the map on regular width").
        if CardTests.split { throw XCTSkip("Not on an iPad, whose inspector holds the card with no sheet to size") }
        // About motion: the sheet's spring between detents, kept.
        for size in CardTests.sizes {
            let app = CardTests.launch(["-card", "+map"], size: size.arguments, motion: true)
            let card = CardTests.card(app, "card-map")
            XCTAssertTrue(card.waitForExistence(timeout: 20), "the Map card did not open at \(size.name)")
            let grabber = CardTests.grabber(app)
            XCTAssertTrue(grabber.waitForExistence(timeout: 10), "no grabber at \(size.name)")
            CardTests.settled(grabber)
            XCTAssertNotEqual(grabber.value as? String, "Expanded", "the Map card did not open half way at \(size.name)")
            let title = app.navigationBars["Map"]
            // The card's first row, whichever it is (the Chart section's
            // pictures since 698a7c9da, the layers under them).
            let firstRow = card.cells.firstMatch
            let rowY = firstRow.frame.minY - title.frame.minY
            // A pilot's drag, not a flick: the first row held, carried up
            // three quarters of the way from the grabber to the top of the
            // screen and held still before it lets go, so the sheet lands
            // on the detent nearest where the finger left it. swipeUp()'s
            // 200-point flick in a fifth of a second left the card where
            // its release speed sent it: at XXL the sheet took only part
            // of it and sprang back to half (run 47174903350's recording).
            let travel = (grabber.frame.minY - app.frame.height * 0.1) * 0.75
            let row = firstRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            row.press(forDuration: 0.1, thenDragTo: row.withOffset(CGVector(dx: 0, dy: -travel)),
                      withVelocity: .slow, thenHoldForDuration: 0.2)
            CardTests.settled(grabber)
            XCTAssertEqual(grabber.value as? String, "Expanded", "a drag up did not grow the card at \(size.name)")
            XCTAssertEqual(firstRow.frame.minY - title.frame.minY, rowY, accuracy: 60, "the rows scrolled before the card grew at \(size.name)")
            title.swipeDown()
            CardTests.settled(grabber)
            XCTAssertNotEqual(grabber.value as? String, "Expanded", "a drag down at the top did not lower the card at \(size.name)")
        }
    }

    /// The clearance form with words typed: a swipe down keeps it, and
    /// Cancel asks first, its Keep Editing keeping the words.
    @MainActor
    func testAFormWithAnEditAsksBeforeItGoes() throws {
        for size in CardTests.sizes {
            let app = CardTests.launch(["-card", "+clearance"], size: size.arguments)
            let card = CardTests.card(app, "card-clearance")
            XCTAssertTrue(card.waitForExistence(timeout: 20), "the clearance did not open at \(size.name)")
            // At the accessibility sizes the form's field is below the half
            // card: the card swiped up until it is in sight. The card's own
            // field: on the iPad the FPL's From and To stay in the sidebar
            // beside it, and the first field of the app was From.
            let fields = card.descendants(matching: .any).matching(NSPredicate(
                format: "elementType == %d OR elementType == %d",
                XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue))
            for _ in 0..<4 where !(fields.firstMatch.waitForExistence(timeout: 3) && fields.firstMatch.isHittable) {
                card.swipeUp()
            }
            let field = fields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10), "no field to type in at \(size.name)")
            XCTAssertTrue(field.wait(for: \.isHittable, toEqual: true, timeout: 10), "the field is out of reach at \(size.name)")
            // Tapped where its words are, a quarter of the way down its
            // middle, not at XCTest's hit point: for this field that is its
            // top-left corner, 5 points in, and run 47354094831's iPhone-1
            // tapped (47.4, 671.08) on a field whose frame began at 671.1,
            // its very edge, the card standing still in the recording, so
            // the tap reached the row around it and the field took no focus.
            // The lower half is the text view's horizontal scroll bar
            // (accessibility's element), kept clear of.
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)], timeout: 10), .completed, "the field took no focus at \(size.name)")
            field.typeText("CLEARED TO KOSH")
            // A swipe down is the iPhone's sheet's; the iPad's inspector
            // has none to throw the form away by.
            if !CardTests.split {
                app.navigationBars["Clearance"].swipeDown(velocity: .fast)
                app.navigationBars["Clearance"].swipeDown(velocity: .fast)
                XCTAssertTrue(card.exists, "a swipe threw the edit away at \(size.name)")
            }
            app.navigationBars.buttons["Cancel"].tap()
            let asked = app.staticTexts["Discard your changes?"]
            XCTAssertTrue(asked.waitForExistence(timeout: 10), "Cancel did not ask at \(size.name)")
            XCTAssertTrue(app.buttons["Discard"].exists, "the question has no Discard at \(size.name)")
            // Keep Editing, the dialog's cancel: a button where the dialog
            // is an action sheet, and a tap outside it where iOS 26 shows
            // it as a popover from Cancel, which leaves its cancel out.
            let keep = app.buttons["Keep Editing"]
            // Outside it is the popover's own dismiss region (UIKit's
            // "dismiss popup"), at its middle, under the popover and above
            // the keyboard still up for the field being typed in.
            if keep.exists { keep.tap() } else { app.otherElements["PopoverDismissRegion"].tap() }
            XCTAssertTrue(asked.waitForNonExistence(timeout: 5), "Keep Editing did not put the question away at \(size.name)")
            XCTAssertTrue(card.exists, "Keep Editing put the form away at \(size.name)")
            // Once the pilot leaves the field, the words read as a clearance
            // fold into its Transcript, the field with them.
            if !field.exists { app.buttons["Transcript"].tap() }
            XCTAssertTrue((field.value as? String ?? "").contains("KOSH"), "Keep Editing lost the words at \(size.name)")
            // Its own launch next time (LaunchReuse): the words typed and the
            // keyboard up are more than a reset puts back.
            Launch.end()
        }
    }
}
