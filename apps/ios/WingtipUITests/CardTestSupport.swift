import XCTest

/// What the card rule's tests share (CardRuleTests, CardScrollTests): the
/// launch, the text sizes, the cards and the ways in to each, read off the
/// screen by the handles the app gives them (SheetPage.testID, the map's
/// buttons' identifiers) and the system's own labels (Close, the sheet's
/// grabber). Offline: nothing here asks the planner, so the cards are the
/// ones that open with no route and no answer.
enum CardTests {
    /// The default text size and accessibility XXL (the owner's tests,
    /// 2026-11-10: "at the default and at the accessibility XXL text size").
    static let sizes: [(name: String, arguments: [String])] = [
        ("default", []),
        ("accessibility XXL", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXL"]),
    ]

    static let searchPrompt = "Search"

    /// A way into a card.
    enum Entry: CustomStringConvertible {
        /// A link's `open=` by its screen id (design/screens.json).
        case link(String)
        /// A card as a scene keeps it (`-card @KOSH`, `-card +map`).
        case card(String)
        /// A button on the map or beside the search, by its identifier or label.
        case button(String)

        var description: String {
            switch self {
            case .link(let id): "link \(id)"
            case .card(let kept): "card \(kept)"
            case .button(let id): "button \(id)"
            }
        }
    }

    /// One card, its handle, and every way in this offline run can take.
    struct Card {
        let name: String
        let id: String
        let entries: [Entry]
        /// Opens at full height, its close at the top right: the emergency
        /// assistant alone (the owner, 2026-11-13); every other card opens
        /// half way.
        var fullHeight = false
    }

    /// The table: a new card gets every check by one row here.
    static let cards: [Card] = [
        Card(name: "Map", id: "card-map", entries: [.button("map-settings"), .card("+map")]),
        Card(name: "Airport", id: "card-airport", entries: [.card("@KOSH")]),
        Card(name: "Nearest", id: "card-nearest", entries: [.link("nearest")]),
        Card(name: "Brief", id: "card-brief", entries: [.link("brief")]),
        Card(name: "Nav Log", id: "card-navlog", entries: [.link("navlog")]),
        Card(name: "Profile", id: "card-profile", entries: [.link("profile")]),
        Card(name: "Airplane", id: "card-airplane", entries: [.link("airplane")]),
        Card(name: "You", id: "card-setup", entries: [.link("setup"), .button("account-button")]),
        Card(name: "Downloads", id: "card-downloads", entries: [.link("downloads")]),
        Card(name: "Ask", id: "card-ask", entries: [.link("ask"), .button("Ask About the Flight")]),
        // A plate's card, as a tap on its page on the map opens it; offline,
        // its title from its key and its settings all there.
        Card(name: "Plate", id: "card-plate", entries: [.card("+plate:KOSH:I36")]),
        Card(name: "Emergency", id: "card-emergency", entries: [.link("emergency")], fullHeight: true),
    ]

    /// The app at the plan, its launch shared with the tests before it
    /// where their arguments allow (LaunchReuse).
    @MainActor
    static func launch(_ arguments: [String], size: [String], motion: Bool = false) -> XCUIApplication {
        LaunchReuse.app(["-layout", "plan"] + arguments + size + ["-fresh"], motion: motion)
    }

    /// The app opened at the plan, then the way in taken. Taken in
    /// `running` where it is at the plan's search, as a pilot opens one
    /// card after another: a link by the app's own scheme
    /// (wingtipmaps://plan?open=, Links), a button by a tap. A launch cost
    /// 15 to 30 s on CI's runners (LaunchReuse), and the card rule's walk
    /// launched once a way in. A card a scene keeps (`-card`) is only ever
    /// a launch's.
    @MainActor
    static func open(_ entry: Entry, size: [String], in running: XCUIApplication? = nil) -> XCUIApplication {
        let plan = running.flatMap { app in
            let search = app.searchFields[searchPrompt]
            return search.exists && search.isHittable ? app : nil
        }
        switch entry {
        case .link(let id):
            guard let plan, let url = URL(string: "wingtipmaps://plan?open=\(id)") else {
                return launch(["-screen", id], size: size)
            }
            plan.open(url)
            return plan
        case .card(let kept):
            return launch(["-card", kept], size: size)
        case .button(let handle):
            // The Search page, where the account button sits beside the
            // field (the FPL page has no bar of its own).
            let app = plan ?? launch(["-screen", "search"], size: size)
            let button = app.buttons[handle]
            XCTAssertTrue(button.appears(timeout: 20), "no \(handle) button")
            // At rest first: the map's buttons ride the sheet's top, and
            // after a card at full height closes they come back down with
            // it. Tapped on the way, the tap went where Ask had been read,
            // 75 points up, onto the Map button, and the Map card opened
            // ("card-ask did not open", run 46987551529 iPhone-1: the tap
            // at y 346.6, Ask at rest at 422 to 466, Map at 333 to 377).
            settled(button)
            button.tap()
            return app
        }
    }

    /// A card by its handle.
    @MainActor
    static func card(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The card's close, the system's, at the right of its bar.
    @MainActor
    static func close(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.buttons.matching(NSPredicate(format: "label == 'Close'")).firstMatch
    }

    /// The iPad's layout (SplitLayout, RootLayout.of; docs/design/ios.md
    /// §16), as the nightly's iPad Pro lays the app out at full screen: the
    /// plan and the one search in the sidebar, a page pushed on the
    /// sidebar's stack with Back, a thing's card in the inspector beside
    /// the map, the map's buttons at its top right, and no sheet ("Avoid: a
    /// sheet over the map on regular width"), so no grabber and no detents.
    @MainActor static var split: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The system's Back on the page on top. On the iPhone the card's bar
    /// is the only one up and Back its first button; the iPad has more
    /// than one bar up (the sidebar's, the split view's own with Hide
    /// Sidebar, the inspector's), so there it is found by UIKit's own
    /// identifier for it.
    @MainActor
    static func back(_ app: XCUIApplication) -> XCUIElement {
        split ? app.navigationBars.buttons["BackButton"].firstMatch : app.navigationBars.buttons.element(boundBy: 0)
    }

    /// A page's way back to the plan's search: the card's close, or on the
    /// iPad, for a page on the sidebar's stack (left of the screen's
    /// middle), its Back (Navigator.open: a page that is not a thing goes
    /// on the sidebar's stack there).
    @MainActor
    static func away(_ app: XCUIApplication, from shown: XCUIElement) -> XCUIElement {
        split && shown.frame.midX < app.frame.midX ? back(app) : close(app)
    }

    /// The sheet's grabber on top: the card's while one is up, its value
    /// "Expanded" at full height.
    @MainActor
    static func grabber(_ app: XCUIApplication) -> XCUIElement {
        let all = app.buttons.matching(identifier: "Sheet Grabber")
        // While a card's sheet is still coming up, the plan's sheet under
        // it keeps its grabber in the tree a moment: the Mac's run of
        // CardScrollTests read two, bound index 1, and found none there a
        // second later, the plan's gone and the card's at 0. The count is
        // read once the one under it has gone.
        if all.count > 1 { _ = all.element(boundBy: 1).disappears(timeout: 2) }
        return all.element(boundBy: max(0, all.count - 1))
    }

    /// Dragged from the element's middle to a point of the screen, given
    /// as a fraction of its width and height. Held a tenth of a second
    /// first, so the system takes it for a drag of the thing under the
    /// finger (the sheet by its grabber, the pages sideways) and not for
    /// a flick that `swipeUp()` and its kind can leave half done, or a tap.
    @MainActor
    static func drag(_ element: XCUIElement, in app: XCUIApplication, to point: CGVector) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: point))
    }

    /// The sheet down to its smallest, by its grabber.
    @MainActor
    static func dragDown(_ grabber: XCUIElement, in app: XCUIApplication) {
        drag(grabber, in: app, to: CGVector(dx: 0.5, dy: 0.98))
    }

    /// The sheet up to full height, by its grabber.
    @MainActor
    static func dragUp(_ grabber: XCUIElement, in app: XCUIApplication) {
        drag(grabber, in: app, to: CGVector(dx: 0.5, dy: 0.02))
    }

    /// The element dragged sideways to the screen's edge at its own height:
    /// to the left, the next page; to the right, the one before.
    @MainActor
    static func dragSideways(_ element: XCUIElement, in app: XCUIApplication, left: Bool) {
        let y = app.frame.height > 0 ? element.frame.midY / app.frame.height : 0.5
        drag(element, in: app, to: CGVector(dx: left ? 0.02 : 0.98, dy: y))
    }

    /// Whether FPL shows the route ending at `ident` within `timeout`: its
    /// line on the timeline (a whole route, planned), or its word in the
    /// To field (half a route, or one still being typed or planned).
    @MainActor
    static func routeEnds(_ app: XCUIApplication, at ident: String, timeout: TimeInterval) -> Bool {
        let line = app.buttons["timeline-ident-\(ident)"], to = app.textFields["To"]
        let until = Date().addingTimeInterval(timeout)
        while Date() < until {
            if line.exists { return true }
            if to.exists, to.value as? String == ident { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    /// Swiped up on the screen's middle until `element` is hittable, at
    /// most twelve times.
    @MainActor
    static func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        // On the iPad the list is the sidebar's, at the left: a swipe up the
        // screen's middle went to the map, and the row never came.
        let surface = split ? sidebarList(app) : app
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            surface.swipeUp()
        }
        XCTAssertTrue(element.isHittable, "\(element) could not be scrolled into view")
    }

    /// The iPad's sidebar list, the leftmost list no wider than half the
    /// screen, else the app.
    @MainActor
    static func sidebarList(_ app: XCUIApplication) -> XCUIElement {
        app.collectionViews.allElementsBoundByIndex.first { $0.frame.minX < 1 && $0.frame.width < app.frame.width / 2 } ?? app
    }

    /// Until the element exists and can be tapped, or `timeout` runs out:
    /// a card or row that has finished coming in, in place of a sleep.
    @MainActor @discardableResult
    static func waitHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND isHittable == true"), object: element)
        return XCTWaiter().wait(for: [ready], timeout: timeout) == .completed
    }

    /// Until the element stops moving: the sheet's spring at rest.
    @MainActor
    static func settled(_ element: XCUIElement) {
        var last = element.frame
        for _ in 0..<20 {
            usleep(250_000)
            let now = element.frame
            if now == last { return }
            last = now
        }
    }
}
