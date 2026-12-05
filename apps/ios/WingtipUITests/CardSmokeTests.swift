import XCTest

/// The card rule's one proof on a pull request (docs/CI.md: a pull
/// request runs one test per journey, the nights run the rest): the
/// airport card opened half way, its body scrolled with its title and
/// close still in sight, and its close putting it away back to the plan's
/// search, at the default text size. CardRuleTests and CardScrollTests
/// hold every other card, way in and text size, and run every night
/// (ci.yml), as they took the job past its forty minutes on three
/// simulators.
final class CardSmokeTests: XCTestCase {
    // @ipad: the card in the inspector beside the map, not over the search
    @MainActor
    func testTheAirportCardOpensScrollsAndCloses() throws {
        let app = CardTests.open(.card("@KOSH"), size: [])
        let shown = CardTests.card(app, "card-airport")
        XCTAssertTrue(shown.waitForExistence(timeout: 20), "the airport card did not open")
        // Half way, as every card but the emergency assistant opens (the
        // card rule's 2): the iPhone's sheet; the iPad's inspector has none.
        let grabber = CardTests.grabber(app)
        if !CardTests.split, grabber.waitForExistence(timeout: 5) {
            CardTests.settled(grabber)
            XCTAssertNotEqual(grabber.value as? String, "Expanded", "the airport card did not open half way")
        }
        let search = app.searchFields[CardTests.searchPrompt]
        // Over the search on the iPhone; on the iPad the card is in the
        // inspector beside it, the one search at the sidebar's top
        // (docs/design/ios.md §16), and swiped on itself, the screen's
        // middle being the map.
        if !CardTests.split {
            XCTAssertFalse(search.exists && search.isHittable, "the search is still in reach over the card")
        }
        for _ in 0..<4 { (CardTests.split ? shown : app as XCUIElement).swipeUp() }
        let close = CardTests.close(app)
        XCTAssertTrue(close.waitForExistence(timeout: 10) && close.isHittable, "the close scrolled away")
        XCTAssertGreaterThan(close.frame.midX, app.frame.midX, "the close is not at the right")
        close.tap()
        XCTAssertTrue(shown.waitForNonExistence(timeout: 10), "the close did not put the card away")
        XCTAssertTrue(search.waitForExistence(timeout: 10), "the plan's search did not come back")
    }
}
