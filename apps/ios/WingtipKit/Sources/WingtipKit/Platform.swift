import Foundation

// The two Apple types the logic speaks in, a coordinate and a log line,
// as Apple's own on an Apple platform and as the same shapes on Linux,
// where `swift test` checks the logic (docs/NATIVE.md, "WingtipKit"): a
// position is CoreLocation's coordinate in the app's every call, and
// what is logged goes to the unified log on a phone and nowhere in a test.

#if canImport(CoreLocation)
@_exported import CoreLocation
#else
/// CoreLocation's coordinate, its members as Apple has them.
public nonisolated struct CLLocationCoordinate2D: Sendable, Hashable, Codable {
    public var latitude: Double
    public var longitude: Double
    public init() { latitude = 0; longitude = 0 }
    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public typealias CLLocationDegrees = Double
#endif

#if canImport(os)
@_exported import os
#else
/// What a value logged shows off the device: os's, which a test ignores.
public nonisolated struct OSLogPrivacy: Sendable {
    public static let `public` = OSLogPrivacy()
    public static let `private` = OSLogPrivacy()
    public static let sensitive = OSLogPrivacy()
    public static let auto = OSLogPrivacy()
}

/// A log line written with os's interpolations (`privacy:`).
public nonisolated struct OSLogMessage: ExpressibleByStringInterpolation, Sendable {
    public struct StringInterpolation: StringInterpolationProtocol {
        public var text = ""
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { text += literal }
        public mutating func appendInterpolation(_ value: some Any, privacy: OSLogPrivacy = .auto) { text += String(describing: value) }
    }

    public let text: String
    public init(stringLiteral value: String) { text = value }
    public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
}

/// os's Logger: on Linux a test's lines are not kept.
public nonisolated struct Logger: Sendable {
    public init(subsystem: String, category: String) {}
    public func debug(_ message: OSLogMessage) {}
    public func info(_ message: OSLogMessage) {}
    public func notice(_ message: OSLogMessage) {}
    public func warning(_ message: OSLogMessage) {}
    public func error(_ message: OSLogMessage) {}
    public func fault(_ message: OSLogMessage) {}
    public func log(_ message: OSLogMessage) {}
}

/// os's signposts, which Instruments reads on a phone; none on Linux.
public nonisolated struct OSSignposter: Sendable {
    public struct IntervalState: Sendable { public init() {} }
    public struct ID: Sendable { public init() {} }
    public init(subsystem: String, category: String) {}
    public func makeSignpostID() -> ID { ID() }
    public func beginInterval(_ name: StaticString, id: ID, _ message: OSLogMessage) -> IntervalState { IntervalState() }
    public func endInterval(_ name: StaticString, _ state: IntervalState) {}
    public func emitEvent(_ name: StaticString, id: ID = ID(), _ message: OSLogMessage = "") {}
}
#endif

#if canImport(FoundationNetworking)
// URLSession and its requests, which Linux's Foundation keeps apart.
@_exported import FoundationNetworking
#endif

#if os(Linux)
// The string catalog's lookup, the words as written where Linux's
// Foundation has no catalog (a test reads the English the app shows).
public extension String {
    nonisolated init(localized value: String, comment: StaticString? = nil) { self = value }
}
#endif
