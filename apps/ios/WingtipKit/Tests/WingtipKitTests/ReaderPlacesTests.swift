import Foundation
import Testing
@testable import WingtipKit

/// The reader's places (ReaderPlaces): where the pilot was in each
/// document, their bookmarks and the night's inversion, kept in a file of
/// the test's own; and the name a new bookmark is given, its outline's
/// heading where it has one (ReaderModel.toggleBookmark).
@MainActor
struct ReaderPlacesTests {
    private let file = FileManager.default.temporaryDirectory
        .appending(path: "places-\(UUID().uuidString)", directoryHint: .isDirectory).appending(path: "places.json")

    @Test func theReadersPlacesAreKept() {
        let places = ReaderPlaces(file: file)
        places.leftAt("aim", page: 12)
        places.toggleBookmark("aim", page: 30, label: "Preflight Briefings")
        places.toggleBookmark("aim", page: 5, label: "Weather")
        places.renameBookmark("aim", page: 30, to: "  Briefings ")
        places.setInverted(true)
        let again = ReaderPlaces(file: file)
        #expect(again.page("aim") == 12)
        #expect(again.bookmarks("aim") == [Bookmark(page: 5, label: "Weather"), Bookmark(page: 30, label: "Briefings")])
        #expect(again.isBookmarked("aim", page: 30))
        #expect(again.inverted == true)
        again.toggleBookmark("aim", page: 5, label: "")
        #expect(again.bookmarks("aim").map(\.page) == [30])
        again.forget("aim")
        #expect(again.page("aim") == nil && again.bookmarks("aim").isEmpty)
    }

    @Test func aNameOfOnlySpacesLeavesTheBookmarkAsItWas() {
        let places = ReaderPlaces(file: file)
        places.toggleBookmark("aim", page: 3, label: "Weather")
        places.renameBookmark("aim", page: 3, to: "   ")
        #expect(places.bookmarks("aim") == [Bookmark(page: 3, label: "Weather")])
    }

    @Test func aDocumentKeepsAtMostFiftyBookmarks() {
        let places = ReaderPlaces(file: file)
        for page in 1...(ReaderPlaces.mostBookmarks + 1) { places.toggleBookmark("aim", page: page, label: "\(page)") }
        #expect(places.bookmarks("aim").count == ReaderPlaces.mostBookmarks)
        #expect(places.bookmarks("aim").last?.page == ReaderPlaces.mostBookmarks)
    }

    /// The sample briefing guide's outline (SampleDocument): the bookmark
    /// on a heading's page, or a page under it, is named for that heading.
    @Test func aBookmarkIsNamedForTheHeadingItIsUnder() {
        let headings = [Bookmark.Heading(title: "7-1-1. National Weather Service", page: 1),
                        Bookmark.Heading(title: "7-1-5. Preflight Briefings", page: 2),
                        Bookmark.Heading(title: "7-1-9. Inflight Weather Advisories", page: 3)]
        #expect(Bookmark.label(page: 2, headings: headings) == "7-1-5. Preflight Briefings")
        #expect(Bookmark.label(page: 4, headings: headings) == "7-1-9. Inflight Weather Advisories")
    }

    @Test func aPageBeforeAnyHeadingIsNamedForItsNumber() {
        #expect(Bookmark.label(page: 1, headings: [Bookmark.Heading(title: "Chapter 2", page: 5)]) == "Page 1")
        #expect(Bookmark.label(page: 7, headings: []) == "Page 7")
    }
}
