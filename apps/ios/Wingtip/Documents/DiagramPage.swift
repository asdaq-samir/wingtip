import PDFKit
import UIKit
import WingtipKit

/// A diagram's first page as PDFKit reads it, drawn as the vector page it
/// is (DiagramOwnShipView), with its graticule from its labels (nil where
/// it has none the engine can fit). Read off the main thread (`read`):
/// the document's text searched once a label, which on a dense diagram
/// would hold the sheet as it comes up.
nonisolated struct DiagramPage {
    typealias Graticule = EngineContract.DiagramGraticuleAnswer
    typealias Placed = EngineContract.DiagramPointAnswer

    /// The FAA's PDF, its first page the diagram.
    let document: PDFDocument
    /// The page in points.
    let size: CGSize
    let graticule: Graticule?
    /// What the engine refused of the page, said under it; nil where it
    /// read the page (a page with no labels has no problem, just no fit).
    var problem: String?
    /// The diagram's hot spots ("HS 1"), placed on the ground by its
    /// graticule (the engine's diagram_hot_spots), for the runway
    /// proximity advisor and their rings on the page; none where the page
    /// has no graticule or draws none.
    var hotSpots: [HotSpot] = []

    typealias HotSpot = EngineContract.DiagramHotSpotsAnswerItem

    /// The fix to draw now, nil where it is stale or too coarse: the
    /// engine's `diagram_fix_usable` (AC 120-76D 11.17.2.3, three seconds;
    /// 11.17.2.4, 30 m). Thrown where the engine cannot say: the airplane
    /// is then not drawn, a fix shown that should not be being the danger
    /// here, and the sheet says why.
    static func usable(_ fix: OwnShip.Fix?, now: Date) throws -> OwnShip.Fix? {
        guard let fix else { return nil }
        return try Engine.diagramFixUsable(ageS: now.timeIntervalSince(fix.at), accuracyM: fix.accuracyM) ? fix : nil
    }

    /// Where the fix is on the page, in points from its top left.
    /// Thrown where the engine refuses: the sheet then says it couldn't
    /// place the airplane rather than drawing it anywhere.
    func place(_ fix: OwnShip.Fix) throws -> Placed? {
        guard let g = graticule else { return nil }
        return try Engine.diagramPoint(graticule: .init(latOnX: g.latOnX, a: g.a, b: g.b, c: g.c, d: g.d, northDeg: g.northDeg),
                                       lat: fix.coordinate.latitude, lon: fix.coordinate.longitude,
                                       width: Double(size.width), height: Double(size.height))
    }

    /// Where a point the engine gives (from the page's top left, as
    /// `place` answers) is in PDFKit's space, from the media box's foot.
    func pagePoint(x: Double, y: Double) -> CGPoint {
        let box = document.page(at: 0)?.bounds(for: .mediaBox) ?? CGRect(origin: .zero, size: size)
        return CGPoint(x: box.minX + x, y: box.maxY - y)
    }

    /// The PDF's first page, and its labels found: their words by the
    /// engine (diagram_labels), where each is drawn by PDFKit, the fit by
    /// the engine (diagram_graticule). On the concurrent pool, the
    /// document touched by nothing else until it is handed back; the bytes
    /// fetched are kept for the air there too (`keep`, KeptForAir).
    @concurrent
    static func read(_ data: Data, keep key: String? = nil) async -> sending DiagramPage? {
        if let key { KeptForAir.writePicture(data, path: key) }
        return parse(data)
    }

    private static func parse(_ data: Data) -> DiagramPage? {
        guard let document = PDFDocument(data: data) else { return nil }
        // Its page drawn under the night's look (DiagramNightPage): the
        // delegate, held weakly, is asked as the page is made.
        let pages = DiagramPages()
        document.delegate = pages
        guard let page = withExtendedLifetime(pages, { document.page(at: 0) }) else { return nil }
        let box = page.bounds(for: .mediaBox)
        // A page turned by its /Rotate would need its labels turned too:
        // the d-TPP's are all upright (0), and another is drawn without
        // the airplane.
        guard page.rotation == 0, let text = page.string else { return DiagramPage(document: document, size: box.size, graticule: nil) }
        // A page whose labels the engine cannot read is drawn without the
        // airplane, and says so (logged by Engine.rule).
        let words: [String]
        do { words = try Engine.diagramLabels(text: text) } catch {
            return DiagramPage(document: document, size: box.size, graticule: nil, problem: "Its latitude and longitude marks could not be read.")
        }
        var placed: [EngineContract.DiagramGraticuleInputLabelsItem] = []
        for word in words {
            for found in document.findString(word, withOptions: .literal) where found.pages.first == page {
                let at = found.bounds(for: page)
                // PDFKit's points are from the page's foot; the engine's
                // from its top left.
                placed.append(.init(text: word, x: Double(at.midX - box.minX), y: Double(box.maxY - at.midY)))
            }
        }
        let graticule: Graticule?
        do { graticule = try Engine.diagramGraticule(labels: placed) } catch {
            return DiagramPage(document: document, size: box.size, graticule: nil, problem: "Its latitude and longitude marks could not be fitted.")
        }
        var read = DiagramPage(document: document, size: box.size, graticule: graticule)
        if let graticule { read.hotSpots = hotSpots(text, on: page, in: document, graticule: graticule) }
        return read
    }

    /// Whether a found "HS 1" is the start of a longer label, "HS 12":
    /// the character after it a figure.
    private static func runsOn(_ found: PDFSelection, _ word: String) -> Bool {
        guard let longer = found.copy() as? PDFSelection else { return false }
        longer.extend(atEnd: 1)
        guard let text = longer.string, text.count > word.count, let last = text.last else { return false }
        return last.isNumber
    }

    /// The hot spots the page draws, each label found as the graticule's
    /// are (its words by the engine's diagram_hot_spot_labels, where it is
    /// drawn by PDFKit) and taken to the ground by the engine. A page the
    /// engine cannot read them on has none: the diagram still shows its
    /// own circles, only the advisor's reminder goes without them.
    private static func hotSpots(_ text: String, on page: PDFPage, in document: PDFDocument, graticule g: Graticule) -> [HotSpot] {
        let box = page.bounds(for: .mediaBox)
        guard let words = try? Engine.diagramHotSpotLabels(text: text) else { return [] }
        var placed: [EngineContract.DiagramHotSpotsInputLabelsItem] = []
        for word in words {
            for found in document.findString(word, withOptions: .literal) where found.pages.first == page && !Self.runsOn(found, word) {
                let at = found.bounds(for: page)
                placed.append(.init(text: word, x: Double(at.midX - box.minX), y: Double(box.maxY - at.midY)))
            }
        }
        guard !placed.isEmpty else { return [] }
        return (try? Engine.diagramHotSpots(graticule: .init(latOnX: g.latOnX, a: g.a, b: g.b, c: g.c, d: g.d, northDeg: g.northDeg),
                                            labels: placed)) ?? []
    }
}
