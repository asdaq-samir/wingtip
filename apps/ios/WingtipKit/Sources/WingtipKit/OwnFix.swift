import Foundation

/// Own ship's position as the phone's location gave it (OwnShip.fix):
/// where, how high, its track and speed, how sure, and when.
public nonisolated struct OwnFix: Equatable, Sendable {
    public let coordinate: CLLocationCoordinate2D
    public let altitudeFt: Double?
    public let trackDeg: Double?
    public let groundspeedKt: Double?
    public let accuracyM: Double
    public let at: Date

    public static func == (a: OwnFix, b: OwnFix) -> Bool { a.at == b.at }

    public nonisolated init(coordinate: CLLocationCoordinate2D, altitudeFt: Double? = nil, trackDeg: Double? = nil, groundspeedKt: Double? = nil, accuracyM: Double, at: Date) {
        self.coordinate = coordinate
        self.altitudeFt = altitudeFt
        self.trackDeg = trackDeg
        self.groundspeedKt = groundspeedKt
        self.accuracyM = accuracyM
        self.at = at
    }
}
