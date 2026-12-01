import Testing
import UIKit
@testable import Wingtip
import WingtipKit

/// An airport mark's tap area (AirportMarkView.tapFrame): 44 points each
/// way round the mark drawn, which does not grow, and where two marks'
/// areas overlap the tap is the nearer mark's (Apple's HIG; CLAUDE.md's
/// hit areas; the accessibility audit's ident labels, 2026-11-30).
@MainActor
struct AirportMarkTapTests {
    private func mark(_ ident: String, at origin: CGPoint, in map: UIView) -> AirportMarkView {
        let view = AirportMarkView(annotation: AirportAnnotation(AirportPin(ident: ident, kind: "small", lat: 0, lon: 0, name: ident)),
                                   reuseIdentifier: AirportMarkView.reuse)
        view.frame.origin = origin
        map.addSubview(view)
        return view
    }

    @Test func aMarksAreaIsFortyFourPointsEachWayAndTheMarkDoesNotGrow() {
        let map = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        let view = mark("61C", at: CGPoint(x: 100, y: 100), in: map)
        let drawn = view.frame.size
        #expect(view.tapFrame.width >= 44 && view.tapFrame.height >= 44)
        #expect(view.frame.size == drawn && drawn.height < 44)
    }

    @Test func whereTwoAreasOverlapTheNearerMarkTakesTheTap() {
        let map = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        let upper = mark("KMKE", at: CGPoint(x: 100, y: 100), in: map)
        // The lower mark a little under the upper one, their areas overlapping.
        let lower = mark("KORD", at: CGPoint(x: 100, y: upper.frame.maxY + 6), in: map)
        // Just under the upper mark drawn: within both areas, nearer the upper.
        let nearUpper = CGPoint(x: upper.frame.minX + 8, y: upper.frame.maxY + 2)
        #expect(upper.point(inside: upper.convert(nearUpper, from: map), with: nil))
        #expect(!lower.point(inside: lower.convert(nearUpper, from: map), with: nil))
        // Just over the lower mark drawn: the lower's.
        let nearLower = CGPoint(x: lower.frame.minX + 8, y: lower.frame.minY - 2)
        #expect(lower.point(inside: lower.convert(nearLower, from: map), with: nil))
        #expect(!upper.point(inside: upper.convert(nearLower, from: map), with: nil))
    }
}
