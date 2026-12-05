import XCTest

/// The documents library on the iPad, the primary device (the owner,
/// 2026-11-21): You's Documents page with the pilot's own PDF on it, the
/// reader over the window, its Contents in the inspector beside the page,
/// a bookmark, and the hardware keyboard's ⌘F, ⌘[ and ⌘]. The PDF is
/// made on the device (`-sample-document`, SampleDocument), so no planner
/// is needed; the FAA's shelf may be unreachable on the runner, which the
/// page says and these steps do not need. Run on the iPad at night with
/// every UI class; the keyboard's steps skipped on an iPhone.
// @ipad: Contents in the inspector beside the page and a hardware keyboard's keys
/// Each test its own launch, ended at its end (LaunchReuse): the sample
/// is put in the pilot's library on disk new by each launch, the last
/// run's copy and its bookmark deleted (SampleDocument), more than a
/// reset puts back.
final class DocumentsIPadTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openReader() -> XCUIApplication {
        let app = CardTests.launch(["-screen", "documents", "-sample-document"], size: [])
        let row = app.buttons["own-document"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "the sample document is not among Your Documents")
        XCTAssertTrue(app.buttons["documents-add"].exists, "no Add a PDF")
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["reader-pdf"].waitForExistence(timeout: 15), "the reader did not open the PDF")
        return app
    }

    /// Contents, from the toolbar or, on an iPhone, whose bar has no room
    /// for every button, from the system's own overflow (More; the night of
    /// 2026-11-29: "No matches found" for reader-contents).
    @MainActor
    private func contents(_ app: XCUIApplication) {
        let button = app.buttons["reader-contents"].firstMatch
        // The system's overflow is "OverflowBarButtonItem" on iOS 27.0 and
        // "TopOverflowBarButtonItem" on 27.2 (run 46674930072's iPhone 1).
        let overflow = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH %@", "OverflowBarButtonItem")).firstMatch
        if !button.exists { overflow.tap() }
        let item = button.exists ? button : app.buttons["Contents"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no Contents in the toolbar or its overflow")
        item.tap()
    }

    /// Contents opens beside the page (the inspector) and a heading tapped
    /// goes to its page; Bookmark This Page puts that page among the
    /// bookmarks under its heading.
    @MainActor
    func testContentsAndABookmark() throws {
        let app = openReader()
        contents(app)
        let heading = app.buttons["7-1-5. Preflight Briefings"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 10), "the outline is not in Contents")
        heading.tap()
        let bookmark = app.buttons["reader-bookmark"].firstMatch
        XCTAssertTrue(bookmark.waitForExistence(timeout: 5))
        bookmark.tap()
        if !CardTests.split {
            // On an iPhone Contents is a sheet, gone with the row's tap.
            contents(app)
        }
        app.buttons["Bookmarks"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["reader-bookmarks"].waitForExistence(timeout: 5), "no bookmarks listed")
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Preflight Briefings")).firstMatch.exists,
                      "the bookmark is not named for its heading")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "reader with contents"
        shot.lifetime = .keepAlways
        add(shot)
        Launch.end()
    }

    /// ⌘F puts the search up and finds in the document; ⌘[ goes back to
    /// where the match was jumped from and ⌘] forward again.
    ///
    /// The app's keys made known to the system before ⌘F, as
    /// IPadLayoutTests' keys test does (#678): XCTest's keyboard is there
    /// only while it types a key, and an app launched after it first went
    /// tells the system its keys only while a keyboard is there, once its
    /// menu is built. Until then SpringBoard keeps every key of its own
    /// list, ⌘F among them, and passes the rest (⌘1, ⌘2) on to the app
    /// (#652's ⌘F typed up to three times for it). So ⌘2, which builds the
    /// menu, and ⌘1, whose keyboard comes once it is built, go first, each
    /// seen done; then the library again by its taps (the sample added to
    /// it by the launch on its page), the reader, and one ⌘F. On the
    /// 13-inch iPad the field is in the bar from the start; on an 11-inch
    /// or a mini the bar folds it into a Search button until ⌘F puts it up
    /// (ReaderSearchOpener).
    @MainActor
    func testTheKeyboardsFindBackAndForward() throws {
        if !CardTests.split { throw XCTSkip("A hardware keyboard's keys: the iPad's") }
        let app = CardTests.launch(["-screen", "documents", "-sample-document"], size: [])
        let row = app.buttons["own-document"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "the sample document is not among Your Documents")
        let fpl = app.textFields["To"]
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(fpl.waitForExistence(timeout: 10), "⌘2 did not turn the plan to FPL")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(fpl.wait(for: \.isHittable, toEqual: false, timeout: 10), "⌘1 did not turn the plan back to Search")
        let account = app.buttons["account-button"]
        XCTAssertTrue(account.waitForExistence(timeout: 10), "no account button beside the search")
        account.tap()
        let documents = CardTests.card(app, "card-setup").buttons["Documents"].firstMatch
        XCTAssertTrue(documents.waitForExistence(timeout: 10), "no Documents in You")
        documents.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the sample document is not among Your Documents")
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["reader-pdf"].waitForExistence(timeout: 15), "the reader did not open the PDF")
        let search = app.searchFields["Search This Document"].firstMatch
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(search.waitForExistence(timeout: 10), "⌘F did not put the reader's search up")
        search.typeText("Inflight")
        let matches = app.staticTexts["reader-matches"].firstMatch
        XCTAssertTrue(matches.waitForExistence(timeout: 10), "no matches counted")
        // The find starts a breath after the typing stops (ReaderView, 350
        // ms) and the count reads "Not found" until then, so the count is
        // waited for, not read the moment it shows.
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "1 of"), object: matches)
        XCTAssertEqual(XCTWaiter().wait(for: [found], timeout: 10), .completed, "the match was not found: \(matches.label)")
        let back = app.buttons["reader-back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(app.buttons["reader-forward"].firstMatch.waitForExistence(timeout: 5))
        app.typeKey("]", modifierFlags: .command)
        Launch.end()
    }

    /// The reader's close puts it away, the library under it as it was.
    @MainActor
    func testTheReaderClosesBackToTheLibrary() throws {
        let app = openReader()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["own-document"].firstMatch.waitForExistence(timeout: 10), "the library is not back under the reader")
        Launch.end()
    }
}
