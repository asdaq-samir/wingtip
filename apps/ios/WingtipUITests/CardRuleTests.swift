import XCTest

/// The card rule (the owner, 2026-11-10), opened and closed for every card
/// in CardTests.cards by every way in, at the default text size and at
/// accessibility XXL: the same card by its handle whichever way it came,
/// the search out of sight while it is up, its close at the right putting
/// it away back to the plan, every card opening half way but the emergency
/// assistant, which opens at full height with its close at the top right,
/// the long cards' title and close staying in sight scrolled to the end,
/// and a page opened inside a card going Back to the card. On the iPad
/// (CardTests.split) a thing's card closes the same way from the
/// inspector, and a page on the sidebar's stack goes Back to the plan.
final class CardRuleTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    /// The cards in groups of three, each group a test at each size, so
    /// CI's shards spread them: the whole table at one size was one test
    /// of about 13 minutes on CI (run 46494668460), and no shard finishes
    /// before its longest test. Every card is in one group
    /// (testEveryCardIsInOneGroup).
    static let groups: [[String]] = [
        ["Map", "Airport", "Nearest"],
        ["Brief", "Nav Log", "Profile"],
        ["Airplane", "You", "Downloads"],
        ["Ask", "Plate", "Emergency"],
    ]

    func testEveryCardIsInOneGroup() {
        XCTAssertEqual(Self.groups.flatMap(\.self).sorted(), CardTests.cards.map(\.name).sorted())
    }

    // @ipad: a thing's card closed from the inspector, a page Back off the sidebar's stack
    @MainActor
    func testTheMapAirportAndNearestCardsOpenAndCloseTheSameWayFromEveryWayIn() throws {
        everyCard(Self.groups[0], at: CardTests.sizes[0])
    }

    // @ipad: a thing's card closed from the inspector, a page Back off the sidebar's stack
    @MainActor
    func testTheBriefNavLogAndProfileCardsOpenAndCloseTheSameWayFromEveryWayIn() throws {
        everyCard(Self.groups[1], at: CardTests.sizes[0])
    }

    // @ipad: a thing's card closed from the inspector, a page Back off the sidebar's stack
    @MainActor
    func testTheAirplaneYouAndDownloadsCardsOpenAndCloseTheSameWayFromEveryWayIn() throws {
        everyCard(Self.groups[2], at: CardTests.sizes[0])
    }

    // @ipad: a thing's card closed from the inspector, a page Back off the sidebar's stack
    @MainActor
    func testTheAskPlateAndEmergencyCardsOpenAndCloseTheSameWayFromEveryWayIn() throws {
        everyCard(Self.groups[3], at: CardTests.sizes[0])
    }

    @MainActor
    func testTheMapAirportAndNearestCardsOpenAndCloseTheSameWayAtAccessibilityXXL() throws {
        everyCard(Self.groups[0], at: CardTests.sizes[1])
    }

    @MainActor
    func testTheBriefNavLogAndProfileCardsOpenAndCloseTheSameWayAtAccessibilityXXL() throws {
        everyCard(Self.groups[1], at: CardTests.sizes[1])
    }

    @MainActor
    func testTheAirplaneYouAndDownloadsCardsOpenAndCloseTheSameWayAtAccessibilityXXL() throws {
        everyCard(Self.groups[2], at: CardTests.sizes[1])
    }

    @MainActor
    func testTheAskPlateAndEmergencyCardsOpenAndCloseTheSameWayAtAccessibilityXXL() throws {
        everyCard(Self.groups[3], at: CardTests.sizes[1])
    }

    /// The group's cards by each way in, one after another in one app, as
    /// a pilot opens them: a card's close leaves the app at the plan's
    /// search, where the next link or button is taken (CardTests.open), so
    /// the app is launched only for a card a scene keeps, and again only
    /// where the last card did not close back to the search. The kept
    /// cards go first, so the links and buttons follow in their app.
    @MainActor
    private func everyCard(_ names: [String], at size: (name: String, arguments: [String])) {
        // The airport card by its kept @KOSH at the default size is
        // CardSmokeTests', the pull request's one proof of this rule.
        let walk = CardTests.cards.filter { names.contains($0.name) }.flatMap { card in card.entries.map { (card, $0) } }
            .filter { !($0.0.id == "card-airport" && size.arguments.isEmpty) }
        let isKept: (CardTests.Entry) -> Bool = { if case .card = $0 { true } else { false } }
        var app: XCUIApplication?
        for (card, entry) in walk.filter({ isKept($0.1) }) + walk.filter({ !isKept($0.1) }) {
            let context = "\(card.name) from \(entry) at \(size.name)"
            let opened = CardTests.open(entry, size: size.arguments, in: app)
            app = opened
            check(card, from: entry, in: opened, context)
        }
    }

    /// One card opened, looked at and put away.
    @MainActor
    private func check(_ card: CardTests.Card, from entry: CardTests.Entry, in app: XCUIApplication, _ context: String) {
        let shown = CardTests.card(app, card.id)
        XCTAssertTrue(shown.appears(timeout: 20), "\(context): \(card.id) did not open")
        // Every card opens half way (the card rule's 2), the emergency
        // assistant at full height: the iPhone's sheet. The iPad has no
        // sheet (docs/design/ios.md §16: "Avoid: a sheet over the map on
        // regular width"), so it is not waited for there (five seconds a
        // card for nothing, thirty times, on CI's iPad 2/2 leg).
        let grabber = CardTests.grabber(app)
        if !CardTests.split, grabber.appears(timeout: 5) {
            CardTests.settled(grabber)
            if card.fullHeight {
                XCTAssertEqual(grabber.value as? String, "Expanded", "\(context): it did not open at full height")
            } else {
                XCTAssertNotEqual(grabber.value as? String, "Expanded", "\(context): it did not open half way")
            }
        }
        // The card covers the search, as Maps' place card does; on the iPad
        // the card opens beside it, in the inspector, the one search staying
        // at the sidebar's top (docs/design/ios.md §16).
        let search = app.searchFields[CardTests.searchPrompt]
        if !CardTests.split {
            XCTAssertFalse(search.exists && search.isHittable, "\(context): the search is still in reach")
        }
        if card.id == "card-map", case .card = entry { mapGearGoesBack(app, context) }
        // Scrolled once a card, by its first way in that is not a button: the
        // body is the same whichever way it came.
        let byButton = if case .button = entry { true } else { false }
        if !byButton, !CardTests.split, ["card-setup", "card-map"].contains(card.id) { headStaysInSight(card, in: app, context) }
        if CardTests.split, shown.frame.midX < app.frame.midX {
            // A page on the iPad's sidebar stack: its Back goes back to the
            // plan's search (Navigator.open).
            let back = CardTests.back(app)
            XCTAssertTrue(back.appears(timeout: 10), "\(context): no Back in the sidebar")
            back.tap()
            XCTAssertTrue(shown.disappears(timeout: 10), "\(context): Back did not put it away")
        } else {
            let close = CardTests.close(app)
            XCTAssertTrue(close.appears(timeout: 10), "\(context): no close")
            XCTAssertGreaterThan(close.frame.midX, app.frame.midX, "\(context): the close is not at the right")
            if card.fullHeight {
                XCTAssertLessThan(close.frame.midY, app.frame.height / 4, "\(context): the close is not at the top")
            }
            close.tap()
            XCTAssertTrue(shown.disappears(timeout: 10), "\(context): the close did not put it away")
        }
        XCTAssertTrue(search.appears(timeout: 10), "\(context): the plan's search did not come back")
    }

    /// The Map card's gear opens Settings at its Map group, inside the
    /// card, and Back returns to the Map card.
    @MainActor
    private func mapGearGoesBack(_ app: XCUIApplication, _ context: String) {
        app.buttons["settings-gear"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].appears(timeout: 10), "\(context): the gear did not open Settings")
        XCTAssertTrue(app.buttons["airport-weather-look"].appears(timeout: 10), "\(context): Settings did not open at its Map group")
        CardTests.back(app).tap()
        XCTAssertTrue(app.navigationBars["Map"].appears(timeout: 10), "\(context): Back did not return to the Map card")
    }

    /// The scrolling rule (the owner, 2026-11-10) on the long cards: their
    /// head pinned with the body scrolled to the end. You signed out has no
    /// title in its bar, its gear stands for it. The iPhone's: on the iPad
    /// the card is a column the screen's height.
    @MainActor
    private func headStaysInSight(_ card: CardTests.Card, in app: XCUIApplication, _ context: String) {
        for _ in 0..<8 { app.swipeUp() }
        let close = CardTests.close(app)
        XCTAssertTrue(close.exists && close.isHittable, "\(context): the close scrolled away")
        if card.id == "card-map" {
            XCTAssertTrue(app.navigationBars[card.name].exists, "\(context): the title left the bar")
        } else {
            XCTAssertTrue(app.buttons["settings-gear"].isHittable, "\(context): the gear left the bar")
        }
    }

    // @ipad: the system's Back found among the iPad's several bars
    /// A page opened inside a card stays in that card: You signed out says
    /// Sign In once (the owner, 2026-11-13: Sign In the head's large line,
    /// no "You" in the bar, the rows that need an account there but
    /// disabled, with no words of their own); Settings pushed from You's
    /// gear at the left, its last row reached and pushed, one Back
    /// returning to Settings at the same place and one more to You; and
    /// You opened afresh by the account button starts at its top.
    @MainActor
    func testAPageOpenedInACardGoesBackToTheCard() throws {
        for size in CardTests.sizes {
            let app = CardTests.launch(["-screen", "setup"], size: size.arguments)
            XCTAssertTrue(CardTests.card(app, "card-setup").appears(timeout: 20), "You did not open at \(size.name)")
            XCTAssertTrue(app.buttons["you-sign-in"].appears(timeout: 10), "no Sign In in You's head at \(size.name)")
            if size.arguments.isEmpty { signedOutSaysSignInOnce(app) }
            let gear = app.buttons["settings-gear"]
            XCTAssertTrue(gear.exists, "no gear on You at \(size.name)")
            XCTAssertLessThan(gear.frame.midX, app.frame.midX, "You's gear is not at the left at \(size.name)")
            gear.tap()
            XCTAssertTrue(app.navigationBars["Settings"].appears(timeout: 10), "the gear did not open Settings at \(size.name)")
            let help = app.buttons["help-row"].firstMatch
            CardTests.scrollTo(help, in: app)
            let at = help.frame.minY
            help.tap()
            XCTAssertTrue(app.navigationBars["Help & About"].appears(timeout: 10), "Help & About did not push at \(size.name)")
            CardTests.back(app).tap()
            XCTAssertTrue(app.navigationBars["Settings"].appears(timeout: 10), "one Back did not return to Settings at \(size.name)")
            XCTAssertTrue(help.appears(timeout: 10) && help.isHittable, "Back lost the list's place at \(size.name)")
            XCTAssertEqual(help.frame.minY, at, accuracy: 4, "Back moved the list at \(size.name)")
            CardTests.back(app).tap()
            XCTAssertTrue(app.buttons["you-sign-in"].appears(timeout: 10), "Back did not return to You at \(size.name)")
            CardTests.away(app, from: CardTests.card(app, "card-setup")).tap()
            let account = app.buttons["account-button"]
            XCTAssertTrue(account.appears(timeout: 10), "no account button at \(size.name)")
            account.tap()
            let signIn = app.buttons["you-sign-in"]
            XCTAssertTrue(signIn.appears(timeout: 10) && signIn.isHittable, "You opened again did not start at its top at \(size.name)")
        }
    }

    /// Signed out, You's Sign In is said once, and the rows that need an
    /// account are there but disabled.
    @MainActor
    private func signedOutSaysSignInOnce(_ app: XCUIApplication) {
        XCTAssertFalse(app.navigationBars.staticTexts["You"].exists, "the bar still says You")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'sign in'")).count, 0,
                       "a line besides the head's button says to sign in")
        for row in ["pilot-details-row", "logbook-row"] {
            let element = app.buttons[row].firstMatch
            CardTests.scrollTo(element, in: app)
            XCTAssertTrue(element.exists, "no \(row) signed out")
            XCTAssertFalse(element.isEnabled, "\(row) is enabled signed out")
        }
    }
}
