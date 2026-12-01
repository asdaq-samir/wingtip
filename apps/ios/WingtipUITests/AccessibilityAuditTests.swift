import XCTest

/// Apple's accessibility audit (XCUIApplication.performAccessibilityAudit,
/// the checks Accessibility Inspector runs) over the screens a pilot
/// reaches without the planner: the plan under the one search, the search
/// up with its suggestions, the Airplane and Settings pages, and the strip
/// layout's sheet. A label missing from a control, text that
/// does not grow with Dynamic Type, too little contrast or a hit area too
/// small fails here, on the runner, before a pilot with VoiceOver or
/// large text meets it. Launched as LaunchTests launches the
/// app (-screen, -fresh), and with no planner asked, so it runs offline.
///
/// The exceptions are in `known`, each with why; anything else fails.
final class AccessibilityAuditTests: XCTestCase {
    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        // On the recorded answers (Launch.app, through LaunchReuse): their
        // airports on the map, each mark's tap area 44 points each way
        // (AirportMarkView's tapFrame). Its launch shared with the tests before it.
        let app = LaunchReuse.app(arguments + ["-fresh"])
        // A label, or a field's placeholder: FPL with no route is the empty
        // route box, whose From and To are its only words.
        let readable = app.descendants(matching: .any).matching(NSPredicate(
            format: "elementType == %d OR elementType == %d",
            XCUIElement.ElementType.staticText.rawValue, XCUIElement.ElementType.textField.rawValue)).firstMatch
        XCTAssertTrue(readable.appears(timeout: 20), "no text on the screen")
        return app
    }

    /// Whether an issue is one the app keeps on purpose, and why; each is
    /// named, since the sheet lies over the map and an exception by the
    /// map's frame would hide the sheet's own issues too. Found by the
    /// runs of 2026-11-09 on the iPhone 18 Pro Max, each looked at in its
    /// screenshot:
    @MainActor
    private static func known(_ issue: XCUIAccessibilityAuditIssue, screen: String, screenHeight: CGFloat, keyboard: CGRect) -> Bool {
        // The map's own words (NightWordLabel: an airport's ident, a fix's,
        // a TFR's number) keep the chart's printed sizes unless the pilot
        // turns on Larger Map Labels, which grows them with the text size
        // up to 1.2 times (MapLabelLook; the owner's recs 25 and 26,
        // rules.md §13.6), as Apple Maps' own labels do not follow Dynamic
        // Type. Not elements of their own (their mark is what VoiceOver
        // reads), they come with no element, so they are told by name here.
        if issue.auditType == .dynamicType, issue.detailedDescription.contains("NightWordLabel") { return true }
        guard let found = issue.element else { return unnamedUnderGlass(issue, screen: screen) }
        // The element read once, as one snapshot: each of its attributes
        // read off the element itself was a query of the app's whole tree
        // (XCTest's "Find the …", four or five an issue), made inside the
        // audit's own time, and on CI's loaded runner one issue's queries
        // took up to 5 s, so a screen with a few known issues overran the
        // audit ("Audit failed to complete in time", run 45142870656).
        guard let element = try? found.snapshot() else { return false }
        let id = element.identifier, type = element.elementType
        // The system keyboard's own bar, up with the search focused: its
        // empty prediction cells are buttons with no description, Apple's
        // to name (found 2026-11-09, the one search up: three side by side,
        // across the iPhone 18 Pro Max's keyboard at y 609 and the iPad
        // Pro 13-inch (M5)'s at y 979). The search's screen alone, unnamed
        // and unlabelled buttons in the screen's lower half alone, so a
        // control of the app's with no label still fails.
        if issue.auditType == .sufficientElementDescription, screen == "airport", type == .button,
           element.label.isEmpty, id.isEmpty, element.frame.minY > screenHeight / 2 { return true }
        if !keyboard.isNull, keyboard.contains(CGPoint(x: element.frame.midX, y: element.frame.midY)) { return true }
        switch issue.auditType {
        case .hitRegion:
            // MapKit's own Legal link at the map's foot, its size Apple's.
            if type == .link && element.label == "Legal" { return true }
            // The plan's radio glyph: its 44-point area is its contentShape, as
            // CLAUDE.md has every small control make it (nothing grows),
            // which the audit, measuring the drawn glyph, does not see.
            return id == "radio"
        case .contrast:
            // An inactive control (Plan, Fly before a route or an airplane
            // is given) is exempt from contrast, WCAG 2.2 1.4.3.
            if !element.isEnabled { return true }
            // A row scrolled under the glass at the sheet's foot (the
            // route's figures), faint there on purpose until scrolled up.
            if element.frame.maxY > screenHeight - 64 { return true }
            // The audit's near miss on the system's own secondary and
            // destructive colours, Apple's to set.
            if issue.compactDescription.localizedCaseInsensitiveContains("nearly") { return true }
            // The welcome's words are the ink's black on the card's white
            // in the screenshot; the audit reads them against the sheet's
            // shadow behind the card.
            return id == "strip-welcome"
        case .dynamicType:
            // "Partially unsupported" on the system's own List rows
            // (Setup's toggles, the checklist rows, a problem line): their
            // fonts are the text styles, which the largest-text run shows
            // growing; the audit stops at the size its own check caps at.
            return issue.compactDescription.localizedCaseInsensitiveContains("partially")
        case .textClipped:
            // A single-line field (the system's search field, FPL's From
            // and To, the N-number) scrolls its text as typed, as Apple's
            // own fields do.
            // FPL's Plan button no longer needs one: at the accessibility
            // sizes it has a line of its own under From and To
            // (RouteEndsRow).
            // That Plan, in the empty route box at the largest size: the
            // audit says only that its word "may be clipped at larger
            // sizes", past AccessibilityXXXL, the largest there is; its
            // screenshot (2026-11-12, iPhone Air) shows "Plan" whole on a
            // line of its own with room to spare.
            if type == .button && id == "plan-button"
                && issue.detailedDescription.localizedCaseInsensitiveContains("larger") { return true }
            return type == .textField || type == .searchField
        default:
            return false
        }
    }

    /// Setup's rows under the glass, on SwiftUI nodes the audit cannot
    /// name. The list scrolls under the sheet's foot and the navigation
    /// bar, faded by the soft scroll edge as iOS 26's own lists are (the
    /// look the owner kept), and whichever row rests there is reported for
    /// its contrast and text size with no element, so the exception by the
    /// element's frame above cannot see it. Found 2026-11-09: taking the
    /// row out moved the reports to the next row under the bar, the list
    /// ended above the bar passed, and scrolled to its end the rows under
    /// the navigation bar were reported in their place. Setup alone, and
    /// those two checks alone, so an unnamed issue anywhere else still
    /// fails.
    @MainActor
    private static func unnamedUnderGlass(_ issue: XCUIAccessibilityAuditIssue, screen: String) -> Bool {
        if unnamedMapLabel(issue, screen: screen) { return true }
        // The same near miss as a named element's (known), on the system's
        // own grouped-list secondary text the audit cannot name: found
        // 2026-11-09 on the emergency cover's and About's lists. "Nearly"
        // alone; a contrast failure with no element still fails.
        if issue.auditType == .contrast, issue.compactDescription.localizedCaseInsensitiveContains("nearly") { return true }
        // Downloads' list the same, its contrast alone: the row resting under
        // the glass search field at the sheet's foot ("Sheet or State") is
        // reported with no element (found 2026-11-10 once the location alert
        // no longer hid the page from the audit; the screenshot shows the
        // regions' problem line under the field).
        if screen == "downloads" && issue.auditType == .contrast { return true }
        return screen == "setup" && (issue.auditType == .contrast || issue.auditType == .dynamicType)
    }

    /// The map's own place names on the iPad, of the same kind as Setup's
    /// rows above: drawn by the system, which the audit cannot name.
    /// MapKit draws Apple's base map's labels (towns, states, rivers) with
    /// no accessibility element, and the audit's text check reports them
    /// as "Potentially inaccessible text" with no element. Only the iPad
    /// shows them in the audit: its map fills the screen beside the
    /// sidebar (SplitLayout), where the iPhone's raised sheet covers it,
    /// and the runner has no FAA chart over Apple's map. Found 2026-11-09
    /// on the iPad Pro 13-inch (M5): 8 such issues with the map shown and
    /// none with it hidden, over three launches each, the strip and the
    /// status bar ruled out the same way. The iPad alone, and that check
    /// alone, so unnamed text on the iPhone still fails.
    ///
    /// The iPhone the same on the pages that open as a card at half over
    /// the map (Airplane, Brief, Nav Log, Downloads): above the card the
    /// FAA chart's raster shows, its printed words an image the audit
    /// reports as text with no element, and on the Nav Log one of its
    /// tiles as an element with no description. Found 2026-11-21 on the
    /// iPhone 18 Pro (iOS 27.2) once the sheet was solid: with the chart
    /// on, "Potentially inaccessible text" with no element on those four
    /// and the Nav Log's "Element has no description"; launched with the
    /// chart None (-base none), the same audits passed, all five. Those
    /// screens and those two checks with no element alone, so a control of
    /// the card's own with no label, or the plan's sheet raised over the
    /// map, still fails.
    ///
    /// About the same, a card at half over the chart too: the wave's check
    /// run of 2026-11-21 failed it on an "Element has no description" with
    /// no element. Run alone on the iPhone 18 Pro (iOS 27.2), six times
    /// each, it failed 3 of 6 with the chart on, on that issue alone and
    /// with no element to find, where each named issue (MapKit's Legal
    /// link) was found by its element; launched with -base none it passed
    /// 6 of 6. It comes and goes with the chart's tiles under the card,
    /// which is why the runs that passed before missed it. Setup the same,
    /// found by this change's run of the whole class: alone, with the chart
    /// on it failed 2 of 21 on that issue with no element, and with -base
    /// none it passed 21 of 21.
    private static let halfCardsOverTheChart: Set<String> = ["airplane", "brief", "navlog", "downloads", "about", "setup"]

    @MainActor
    private static func unnamedMapLabel(_ issue: XCUIAccessibilityAuditIssue, screen: String) -> Bool {
        if UIDevice.current.userInterfaceIdiom == .pad { return issue.auditType == .elementDetection }
        return halfCardsOverTheChart.contains(screen)
            && (issue.auditType == .elementDetection || issue.auditType == .sufficientElementDescription)
    }

    /// The audits at the default text size leave clipping to the largest
    /// text run, where it is measured rather than projected ("may be
    /// clipped at larger sizes").
    private static let atDefaultSize = XCUIAccessibilityAuditType.all.subtracting(.textClipped)

    /// The system's question for the position answered, where a screen
    /// asked it: the emergency assistant asks the first time it opens
    /// (OwnShip.askLocation), and on a fresh simulator SpringBoard's alert
    /// then stands over the app. The audit cannot read an app under a
    /// system alert ("Invalid target app", code -902, run 42867578624), and
    /// the alert outlived the app's relaunch into the next test. The
    /// answer is a pilot's, While Using; iOS asks once, so later screens
    /// find no alert and this returns at once.
    @MainActor
    private func answerTheSystemsQuestion() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        guard alert.appears(timeout: 2) else { return }
        let allow = alert.buttons["Allow While Using App"]
        (allow.exists ? allow : alert.buttons.firstMatch).tap()
        XCTAssertTrue(alert.disappears(timeout: 5), "the system's alert stayed up")
    }

    @MainActor
    private func audit(_ app: XCUIApplication, _ screen: String, _ types: XCUIAccessibilityAuditType = atDefaultSize) throws {
        answerTheSystemsQuestion()
        let height = app.frame.height
        let keyboard = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .null
        // A check a call: more in one overran the audit's time on CI ("Audit
        // failed to complete in time", code -56, runs 45113706296 and
        // 46522978886); text-clipped alone reported an element-less clip.
        // These are every iOS check (.action and .parentChild are macOS's);
        // a mask with none was taken as all (2026-11-22). Issues are judged
        // after the call: `known` reads the element, which inside the
        // handler counts against the audit's time (15.7 s, run 46534593712).
        var found: [XCUIAccessibilityAuditIssue] = []
        for (group, name) in Self.groups {
            let type = group.intersection(types)
            if type.isEmpty { continue }
            // Each call's start and seconds as steps of the test, which CI prints (ios_report.py audit).
            XCTContext.runActivity(named: "audit \(screen) \(name) started") { _ in }
            let start = Date()
            try app.performAccessibilityAudit(for: type) { issue in
                found.append(issue)
                return true
            }
            XCTContext.runActivity(named: "audit \(screen) \(name): \(String(format: "%.1f", Date().timeIntervalSince(start))) s") { _ in }
        }
        for issue in found where !Self.known(issue, screen: screen, screenHeight: height, keyboard: keyboard) {
            let element = issue.element?.debugDescription ?? "no element"
            XCTFail("audit kept \(screen): \(issue.compactDescription) – \(issue.detailedDescription) – \(element)")
        }
    }

    /// The checks XCTest has on iOS, in the calls they are asked in.
    private static let groups: [(XCUIAccessibilityAuditType, String)] = [
        (.contrast, "contrast"), (.elementDetection, "elementDetection"), (.sufficientElementDescription, "sufficientElementDescription"),
        (.hitRegion, "hitRegion"), (.trait, "trait"), ([.dynamicType, .textClipped], "dynamicType+textClipped"),
    ]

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
    private func raiseTheSheet(_ app: XCUIApplication) {
        if UIDevice.current.userInterfaceIdiom == .pad {
            mapShown(app)
            return
        }
        let grabber = app.buttons["Sheet Grabber"]
        XCTAssertTrue(grabber.appears(timeout: 20), "the sheet has no grabber to raise it by")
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
        settled(grabber)
    }

    /// Until the element is where it was a quarter of a second before:
    /// the sheet's spring has stopped, so the audit's screenshot is of
    /// the sheet at rest.
    @MainActor
    private func settled(_ element: XCUIElement) {
        var last = element.frame
        for _ in 0..<40 {
            usleep(250_000)
            let now = element.frame
            if now == last { return }
            last = now
        }
        XCTFail("the sheet was still moving after 10 s")
    }

    // @ipad: the plan and the search in the sidebar, the map beside them, audited
    /// The plan, the one search up with its suggestions (what was the
    /// Airport tab), and the pages that were the Airplane and Setup tabs.
    @MainActor
    func testThePlanAndTheSearchPassTheAudit() throws {
        // On the iPad, as main audits it: the planner's servers, none on CI,
        // so no recorded airports on the map beside the plan. With them,
        // XCTest's audit of this screen ran out of its own time on CI's
        // iPad (code -56, runs 46522978886 to 46546809930), on a warm
        // simulator too; the iPhone audits the recorded airports.
        // TODO(ios-audit-ipad): the iPad's audit with the recorded airports.
        if UIDevice.current.userInterfaceIdiom == .pad { RecordedServers.live = true }
        for screen in ["fpl", "airport", "airplane", "setup"] {
            // The layout said, as the simulator keeps the last one picked.
            let app = launch(["-layout", "plan", "-screen", screen])
            if screen == "fpl" { raiseTheSheet(app) } else { settle(app) }
            try audit(app, screen)
        }
    }

    /// The pages the native-look pass rebuilt that open with no route or
    /// sign-in (docs/design/ios.md): the Brief and the nav log with their
    /// empty states, the emergency assistant's full-screen cover, the
    /// downloads and About.
    @MainActor
    func testTheRebuiltPagesPassTheAudit() throws {
        for screen in ["brief", "navlog", "emergency", "downloads", "about"] {
            let app = launch(["-layout", "plan", "-screen", screen])
            settle(app)
            try audit(app, screen)
        }
    }

    /// A page or the search opened by its link brings the sheet up by
    /// itself (RootView.openScreen): the audit waits for the map shown, as
    /// raiseTheSheet does on the iPad, and for the sheet's grabber, where
    /// the page has one, at rest. Was a fixed 2 s (4 s on the iPad).
    @MainActor
    private func settle(_ app: XCUIApplication) {
        mapShown(app)
        let grabber = app.buttons["Sheet Grabber"]
        if grabber.exists { settled(grabber) }
    }

    /// Until the map's loading mark is gone: the map is shown.
    @MainActor
    private func mapShown(_ app: XCUIApplication) {
        // A typed query: one over every element type read the app's whole
        // tree at each poll, and the five rebuilt pages took 56 s longer
        // than with the fixed sleeps (run 46456329118).
        let loading = app.activityIndicators["map-loading"]
        XCTAssertTrue(loading.disappears(timeout: 15), "the map did not show")
        // On the iPad, the map beside the plan, the recorded airports' marks
        // drawn too: the map at rest as a pilot's warm app has it. CI's first
        // test on a cold simulator audited it while still drawing and the
        // audit ran out of its time (code -56, run 46542019024).
        // On the planner's servers (RecordedServers.live) none are drawn.
        if UIDevice.current.userInterfaceIdiom == .pad, !RecordedServers.live {
            XCTAssertTrue(app.buttons["airport-mark"].firstMatch.appears(timeout: 30), "no airport drawn on the map")
        }
    }

    /// The Native look (Look.native: iOS out of the box, no tint, type or
    /// card of the app's, its accent the system's systemBlue, as the app
    /// names no global accent) held to the same audit as the brand's, on
    /// the plan, the search, Setup and the strip: its colours are the
    /// system's defaults, so their contrast is measured here, on the screens
    /// a pilot sees them on, and reported rather than changed.
    /// `-look` sets the kept look for the run (the argument domain).
    @MainActor
    func testTheNativeLookPassesTheAudit() throws {
        for (screen, arguments) in [("fpl", ["-layout", "plan", "-screen", "fpl"]), ("airport", ["-layout", "plan", "-screen", "airport"]),
                                    ("setup", ["-layout", "plan", "-screen", "setup"]), ("strip", ["-layout", "strip"])] {
            let app = launch(arguments + ["-look", "native"])
            if screen == "fpl" || screen == "strip" { raiseTheSheet(app) } else { settle(app) }
            try audit(app, screen)
        }
    }

    @MainActor
    func testTheStripPassesTheAudit() throws {
        let app = launch(["-layout", "strip"])
        raiseTheSheet(app)
        try audit(app, "strip")
    }

    /// At the largest accessibility text size, where a figure cut short or
    /// text that does not grow is what the audit finds: the strip, and the
    /// plan, whose figures sit side by side at the default sizes.
    @MainActor
    func testTheLargestTextPassesTheAudit() throws {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        for (screen, arguments) in [("strip, largest text", ["-layout", "strip"]), ("fpl, largest text", ["-layout", "plan", "-screen", "fpl"])] {
            let app = launch(arguments + largest)
            raiseTheSheet(app)
            try audit(app, screen, .all)
        }
    }
}
