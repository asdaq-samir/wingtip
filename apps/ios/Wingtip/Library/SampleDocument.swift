#if DEBUG
import UIKit
import WingtipKit

/// A small PDF made on the device for the UI tests (`-sample-document`,
/// DocumentsIPadTests): three pages, each headed as the AIM heads a
/// paragraph, under an outline, so the reader's contents, search,
/// bookmarks and keys are tested with no planner and no file to bundle.
enum SampleDocument {
    static let argument = "-sample-document"
    static let headings = ["7-1-1. National Weather Service", "7-1-5. Preflight Briefings", "7-1-9. Inflight Weather Advisories"]

    static let name = "Sample Briefing Guide"
    /// Whether this launch has put its sample in yet.
    @MainActor private static var done = false

    /// Put in new as the pilot's own, once a launch where the launch asks
    /// for it, so each test starts from one sample with no bookmark and no
    /// last page: the library on disk outlives the app, and a test run
    /// again (`-test-iterations`) found the last run's bookmark there,
    /// which its own tap then took off ("no bookmarks listed"), and a
    /// second sample, added while the device's list was still unread,
    /// pushing Add a PDF off the iPhone's half sheet (sweep run
    /// 47180544264's iPhone 3). So the list is read first (`load`), then
    /// every earlier sample deleted with its places, then one added.
    @MainActor
    static func addIfAsked(to library: DocumentLibrary) async {
        guard CommandLine.arguments.contains(argument), !done else { return }
        done = true
        await library.load()
        for doc in library.own where doc.name == name { library.remove(doc.id, undo: nil) }
        guard let file = make() else { return }
        await library.add([file])
    }

    /// The outline is written with the pages, CoreGraphics' own
    /// (CGPDFContextSetOutline): PDFKit's PDFDocument.write dropped an
    /// outline set on a document read from data, and the reader's Contents
    /// then said the guide had none (DocumentsIPadTests, 2026-11-22).
    static func make() -> URL? {
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for (i, heading) in headings.enumerated() {
                context.beginPage()
                heading.draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 18)])
                "Page \(i + 1) of the sample briefing guide.".draw(at: CGPoint(x: 72, y: 110), withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
            }
            // Each heading to the top of its page (pages count from 1).
            let children: [[String: Any]] = headings.enumerated().map { i, heading in
                ["Title": heading, "Destination": i + 1, "DestinationRect": CGRect(x: 0, y: bounds.height, width: 0, height: 0).dictionaryRepresentation]
            }
            CGPDFContextSetOutline(context.cgContext, ["Children": children] as CFDictionary)
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "\(name).pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
#endif
