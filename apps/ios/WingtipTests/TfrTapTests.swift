import Foundation
import MapKit
import Testing
@testable import Wingtip
import WingtipKit

/// A tap on a TFR's area (TfrTap): inside its edge it is the TFR's, in a
/// hole or outside none's, and of two that overlap the one drawn last.
@MainActor
struct TfrTapTests {
    private func area(_ id: String, _ edge: [(Double, Double)], hole: [(Double, Double)]? = nil) -> TfrPolygon {
        let ring = { (r: [(Double, Double)]) in r.map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) } }
        let holes = hole.map { [MKPolygon(coordinates: ring($0), count: $0.count)] }
        let shape = TfrPolygon(coordinates: ring(edge), count: edge.count, interiorPolygons: holes)
        shape.notamId = id
        return shape
    }

    private func at(_ lat: Double, _ lon: Double) -> MKMapPoint { MKMapPoint(CLLocationCoordinate2D(latitude: lat, longitude: lon)) }

    @Test func aTapInsideAnAreaIsItsTfrsAndOneInItsHoleIsNot() {
        let ring = area("6/1234", [(43, -88), (44, -88), (44, -87), (43, -87)], hole: [(43.4, -87.6), (43.6, -87.6), (43.6, -87.4), (43.4, -87.4)])
        #expect(TfrTap.notam(at: at(43.1, -87.9), in: [ring]) == "6/1234")
        #expect(TfrTap.notam(at: at(43.5, -87.5), in: [ring]) == nil)
        #expect(TfrTap.notam(at: at(45, -87.5), in: [ring]) == nil)
    }

    @Test func ofTwoThatOverlapTheOneDrawnLastIsTapped() {
        let under = area("6/1111", [(43, -88), (44, -88), (44, -87), (43, -87)])
        let over = area("6/2222", [(43.5, -87.5), (44.5, -87.5), (44.5, -86.5), (43.5, -86.5)])
        #expect(TfrTap.notam(at: at(43.7, -87.3), in: [under, over]) == "6/2222")
        #expect(TfrTap.notam(at: at(43.2, -87.8), in: [under, over]) == "6/1111")
    }
}
