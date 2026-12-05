import XCTest

/// A route planned is fitted into the part of the map the pilot can see
/// (ChartMap.routePadding), as the web fits it into the room its panels
/// leave (lib/map/clear's FIT_MARGIN over the map's padding): on the iPad
/// clear of the sidebar at the left, the map's buttons at the top right
/// and the figures along the foot; on the iPhone above the sheet and clear
/// of the buttons riding its top. KATW to KOSH on the planner's recorded
/// answers (RoutePlanning), its two fields' marks measured against those
/// frames. Before the fix the iPad mini upright laid the route at the
/// map's right edge, under the buttons.
// @ipad: the sidebar and the buttons beside the map, which the route's fit keeps clear of
final class RouteFitTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = true
    }

    // unique: measures the fitted route's marks against the sidebar, the buttons and the sheet
    @MainActor
    func testTheRouteFitsInThePartOfTheMapInSight() throws {
        let app = RoutePlanning.katwToKosh()
        let marks = ["KATW", "KOSH"].map { ident in
            app.buttons.matching(identifier: "airport-mark").matching(NSPredicate(format: "label BEGINSWITH %@", ident)).firstMatch
        }
        for mark in marks {
            XCTAssertTrue(mark.waitForExistence(timeout: RoutePlanning.planner), "\(mark) is not on the map")
        }
        // The camera's move at rest (none with the tests' motion off, but
        // MapKit's own fit takes a frame or two).
        CardTests.settled(marks[1])
        keep(app)
        let room = sight(app)
        let buttons = ["map-settings", "map-3d", "sheet-page-toggle"].map { app.buttons[$0].firstMatch }
            + [app.buttons["My position"].firstMatch, app.buttons["Show the whole route"].firstMatch]
        for mark in marks {
            let frame = mark.frame
            // The frames in the log, for a commit's or a failure's numbers.
            print("RouteFitTests: \(mark.label) at \(frame), the map in sight \(room)")
            XCTAssertTrue(room.contains(frame), "\(mark.label) at \(frame) is outside the map in sight \(room)")
            for button in buttons where button.exists && button.isHittable {
                XCTAssertFalse(frame.intersects(button.frame), "\(mark.label) at \(frame) is under \(button.identifier) at \(button.frame)")
            }
        }
        Launch.end()
    }

    /// The part of the screen where the map is in sight: right of the
    /// iPad's sidebar and above its figures, or above the iPhone's sheet.
    @MainActor
    private func sight(_ app: XCUIApplication) -> CGRect {
        var room = app.frame
        if CardTests.split {
            let sidebar = CardTests.sidebarList(app)
            XCTAssertNotEqual(sidebar, app, "no sidebar beside the map")
            room = room.divided(atDistance: sidebar.frame.maxX, from: .minXEdge).remainder
            // The figures' strip at the map's foot, its words the nav log's way in.
            let strip = app.buttons.matching(identifier: "figures-strip").allElementsBoundByIndex
                .first { $0.frame.minX >= room.minX && $0.frame.minY > app.frame.midY }
            XCTAssertNotNil(strip, "no figures at the map's foot")
            if let strip { room.size.height = strip.frame.minY - room.minY }
        } else {
            let grabber = CardTests.grabber(app)
            room.size.height = grabber.frame.minY - room.minY
        }
        return room
    }

    /// The screen kept with the test's results, for the frames' picture.
    @MainActor
    private func keep(_ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "route-fit-\(Int(app.frame.width))x\(Int(app.frame.height))"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
