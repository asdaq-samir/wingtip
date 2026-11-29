import MapKit
import UIKit
import WingtipKit

/// A tap inside a TFR's area opens its card (TfrCard), as the web's TfrGl
/// does: the map's part for it, kept by the TfrLayer, so ChartMap grows no
/// line for it. The area ranks last of what a tap can mean, as the web's
/// TAP.rank.area: a mark's tap is the mark's, a tap on the course its
/// leg's and one on a plate's page the plate's (`yields`), and only then
/// the TFR under the finger, the last drawn on top.
@MainActor
final class TfrTap: NSObject, UIGestureRecognizerDelegate {
    /// What a tap on a TFR opens: its card, by its NOTAM number.
    var onTfr: ((String) -> Void)?
    /// Whether another of the map's taps has this point first.
    var yields: ((CGPoint, MKMapView) -> Bool)?
    private var areas: () -> [TfrPolygon] = { [] }

    override nonisolated init() { super.init() }

    func attach(_ map: MKMapView, areas: @escaping () -> [TfrPolygon]) {
        self.areas = areas
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        map.addGestureRecognizer(tap)
    }

    /// Along with MapKit's own taps, the course's and the plates'.
    nonisolated func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard let map = tap.view as? MKMapView, let onTfr else { return }
        let at = tap.location(in: map)
        if map.hitTest(at, with: nil).map({ $0 is MKAnnotationView || $0.superview is MKAnnotationView }) == true { return }
        if yields?(at, map) == true { return }
        if let id = Self.notam(at: MKMapPoint(map.convert(at, toCoordinateFrom: map)), in: areas()) { onTfr(id) }
    }

    /// The NOTAM number of the area a point is inside, the last drawn
    /// (the one on top) where they overlap; a point in an area's hole is
    /// outside it. Nil where it is in none.
    nonisolated static func notam(at point: MKMapPoint, in areas: [TfrPolygon]) -> String? {
        areas.last { contains($0, point) }?.notamId
    }

    /// Inside its edge and outside its holes, by Core Graphics' even-odd
    /// fill over the area's own map points (MapKit's projection, as it
    /// draws the area).
    nonisolated static func contains(_ area: MKPolygon, _ point: MKMapPoint) -> Bool {
        guard area.boundingMapRect.contains(point) else { return false }
        let path = CGMutablePath()
        for ring in [area] + (area.interiorPolygons ?? []) {
            let points = UnsafeBufferPointer(start: ring.points(), count: ring.pointCount)
            path.addLines(between: points.map { CGPoint(x: $0.x, y: $0.y) })
            path.closeSubpath()
        }
        return path.contains(CGPoint(x: point.x, y: point.y), using: .evenOdd)
    }
}
