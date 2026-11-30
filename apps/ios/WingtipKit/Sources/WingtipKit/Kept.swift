import Foundation

/// The last plan kept on the device, whole -- the route, its course,
/// checkpoints, nav log, altitude line, briefing and side view -- so a
/// route planned on the ground is there in the air with no connection,
/// as the web app's service worker keeps the planner's answers. One file
/// in Application Support; the planner's own words with the time they
/// were planned, said on the page when they are old.
public nonisolated struct Kept: Codable, Equatable, Sendable {
    public var dep: String
    public var dest: String
    public var stops: [String]
    public var aircraft: String
    /// The airplane's N-number where one was picked; none in a plan kept
    /// before it was kept.
    public var tail: String?
    public var ownAltitudeFt: Double?
    public var altitudeChoice: String?
    public var course: Course?
    public var checkpoints: [Checkpoint] = []
    public var profile: RouteProfile?
    public var altitude: NavLogAltitude?
    public var legs: [Leg] = []
    public var totals: Totals?
    public var briefing: Briefing?
    /// When the briefing was fetched; none in a plan kept before it was.
    public var briefedAt: Date?
    public var plannedAt: Date
    /// When the flight leaves, picked on FPL's departure line; none for
    /// now, and none in a plan kept before it was. The weather watch asks
    /// the briefing for it, as the page does.
    public var depart: Date?

    public static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "last-plan.json")

    public static func load(from file: URL = file) -> Kept? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Kept.self, from: data)
    }

    public func save(to file: URL = Kept.file) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(self) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    public static func forget(at file: URL = file) {
        try? FileManager.default.removeItem(at: file)
    }

    public nonisolated init(dep: String, dest: String, stops: [String], aircraft: String, tail: String? = nil, ownAltitudeFt: Double? = nil, altitudeChoice: String? = nil, course: Course? = nil, checkpoints: [Checkpoint] = [], profile: RouteProfile? = nil, altitude: NavLogAltitude? = nil, legs: [Leg] = [], totals: Totals? = nil, briefing: Briefing? = nil, briefedAt: Date? = nil, plannedAt: Date, depart: Date? = nil) {
        self.dep = dep
        self.dest = dest
        self.stops = stops
        self.aircraft = aircraft
        self.tail = tail
        self.ownAltitudeFt = ownAltitudeFt
        self.altitudeChoice = altitudeChoice
        self.course = course
        self.checkpoints = checkpoints
        self.profile = profile
        self.altitude = altitude
        self.legs = legs
        self.totals = totals
        self.briefing = briefing
        self.briefedAt = briefedAt
        self.plannedAt = plannedAt
        self.depart = depart
    }
}

/// The small things kept on the device as JSON in UserDefaults -- the
/// favourite and recent fields and airplanes, the figures per N-number,
/// the minimums and loads, the drills' progress -- in and out one way.
extension UserDefaults {
    public func decoded<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    public func setEncoded(_ value: some Encodable, forKey key: String) {
        set(try? JSONEncoder().encode(value), forKey: key)
    }
}
