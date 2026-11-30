#if canImport(CryptoKit)
import CryptoKit
#endif
import Foundation

/// The last good answer of each kind the route needs in the air, kept on
/// this device in Application Support: the ranked NOTAMs, the airport
/// cards, the plates' pages and their pictures, the Go / No-Go and the
/// weather loop's frame list, each with when the planner gave it. The
/// plan, its nav log and the briefing are Kept's (Kept.swift), not kept
/// twice. Each screen's model asks through `answer`: the planner's answer
/// is kept as it comes, and the kept one is given back, with its time,
/// when the planner cannot be reached, for the screen to say how old it
/// is (KeptAgeLine). Nothing here leaves the phone.
///
/// The public FAA and weather data stay at sign-out; the Go / No-Go, made
/// with the pilot's minimums, loading and currency, and the routes kept
/// are the pilot's own and go with them (`forgetPilotOwn`). Nonisolated:
/// its files are read from the map's tile loads and the plates' sweep as
/// well as the screens; `answer`, which tells the screens, is the main
/// actor's.
public nonisolated enum KeptForAir {
    /// The kinds, as the engine's `kept_age` and `ready_to_fly` name them.
    public nonisolated enum Kind: String, CaseIterable, Sendable {
        case briefing, weather, notams, airports, plates, plan
        case goNoGo = "go_no_go"
        case weatherLoop = "weather_loop"
    }

    public nonisolated struct Entry<T: Codable>: Codable {
        public var value: T
        public var fetchedAt: Date

        public nonisolated init(value: T, fetchedAt: Date) {
            self.value = value
            self.fetchedAt = fetchedAt
        }
    }

    /// What Keep for the Air holds for a route: the kinds it kept and the
    /// bytes they come to, the chart's tiles included.
    public nonisolated struct Manifest: Codable, Equatable, Sendable {
        public var kinds: [String]
        public var bytes: Int
        public var at: Date
        /// The files its answers are kept in, by their path in the kept
        /// folder (the app's container moves with an update, so never a
        /// whole one): what a state's plates deleted leave (StatePlates).
        public var files: [String]?

        public nonisolated init(kinds: [String], bytes: Int, at: Date, files: [String]? = nil) {
            self.kinds = kinds
            self.bytes = bytes
            self.at = at
            self.files = files
        }
    }

    public static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "kept-for-air", directoryHint: .isDirectory)

    /// A key's file: its SHA-256 as the name, as a chart's address is far
    /// longer than a file's name may be.
    public static func file(_ group: String, _ key: String, ext: String = "json", in folder: URL = folder) -> URL {
        let name = digest(key)
        return folder.appending(path: group, directoryHint: .isDirectory).appending(path: "\(name).\(ext)")
    }

    private static func put(_ data: Data, at url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func write<T: Codable>(_ value: T, _ kind: Kind, key: String, at: Date = Date(), in folder: URL = folder) {
        guard let data = try? encoder.encode(Entry(value: value, fetchedAt: at)) else { return }
        put(data, at: file(kind.rawValue, key, in: folder))
    }

    public static func read<T: Codable>(_ type: T.Type, _ kind: Kind, key: String, in folder: URL = folder) -> Entry<T>? {
        guard let data = try? Data(contentsOf: file(kind.rawValue, key, in: folder)) else { return nil }
        return try? decoder.decode(Entry<T>.self, from: data)
    }

    public static func has(_ kind: Kind, key: String, in folder: URL = folder) -> Bool {
        FileManager.default.fileExists(atPath: file(kind.rawValue, key, in: folder).path)
    }

    /// A planner's picture (a plate's page, a diagram) kept by its path.
    public static func writePicture(_ data: Data, path: String, in folder: URL = folder) {
        put(data, at: file("pictures", path, ext: "img", in: folder))
    }

    /// Whether a picture is kept, by its file alone: not read to be asked.
    public static func hasPicture(_ path: String, in folder: URL = folder) -> Bool {
        FileManager.default.fileExists(atPath: file("pictures", path, ext: "img", in: folder).path)
    }

    public static func picture(_ path: String, in folder: URL = folder) -> Data? {
        try? Data(contentsOf: file("pictures", path, ext: "img", in: folder))
    }

    /// The key a field's own NOTAMs are kept under: the one the airport
    /// card reads (AirportCard), so Keep for the Air's are the card's.
    public static func fieldNotamsKey(_ ident: String) -> String { "field:\(ident.uppercased())" }

    /// The key an FAA airport diagram's PDF is kept under, by its address
    /// (the own-ship diagram, DiagramOwnShipView).
    public static func pdfKey(_ url: String) -> String { "pdf:\(url)" }

    public static func writeManifest(_ manifest: Manifest, route: String, in folder: URL = folder) {
        guard let data = try? encoder.encode(manifest) else { return }
        put(data, at: file("routes", route, in: folder))
    }

    public static func manifest(route: String, in folder: URL = folder) -> Manifest? {
        guard let data = try? Data(contentsOf: file("routes", route, in: folder)) else { return nil }
        return try? decoder.decode(Manifest.self, from: data)
    }

    /// A kept file's path in the kept folder, as a manifest names it.
    public static func relative(_ file: URL, in folder: URL = folder) -> String {
        let root = folder.standardizedFileURL.path + "/"
        let path = file.standardizedFileURL.path
        return path.hasPrefix(root) ? String(path.dropFirst(root.count)) : path
    }

    /// Every file a route kept for the air holds, by its manifest.
    public static func manifestFiles(in folder: URL = folder) -> Set<URL> {
        let routes = folder.appending(path: "routes", directoryHint: .isDirectory)
        let names = (try? FileManager.default.contentsOfDirectory(at: routes, includingPropertiesForKeys: nil)) ?? []
        return Set(names.flatMap { name -> [URL] in
            guard let data = try? Data(contentsOf: name), let manifest = try? decoder.decode(Manifest.self, from: data) else { return [] }
            return (manifest.files ?? []).map { folder.appending(path: $0).standardizedFileURL }
        })
    }

    /// A file's bytes on disk; 0 where there is none.
    public static func size(of url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }

    /// Whether a failed ask should fall back on the kept answer: no signal,
    /// a timeout, the planner down; not the planner refusing the question
    /// (a 4xx), nor a task given up.
    public static func fallsBack(_ error: any Error) -> Bool {
        if error is CancellationError { return false }
        if let failure = error as? Planner.Failure, (400..<500).contains(failure.status) { return false }
        return true
    }

    /// The planner asked, its answer kept as it comes; with no answer, the
    /// kept one, and when it was fetched, which KeptShown notes for the
    /// screen's age line. With nothing kept, the failure as it was.
    @MainActor
    public static func answer<T: Codable>(_ kind: Kind, key: String, fetch: () async throws -> T) async throws -> (value: T, keptAt: Date?) {
        do {
            let value = try await fetch()
            write(value, kind, key: key)
            KeptShown.shared.note(kind, key: key, at: nil)
            return (value, nil)
        } catch {
            guard fallsBack(error), let kept = read(T.self, kind, key: key) else { throw error }
            KeptShown.shared.note(kind, key: key, at: kept.fetchedAt)
            return (kept.value, kept.fetchedAt)
        }
    }

    /// Signing out: the pilot's own -- the Go / No-Go made with their
    /// minimums, loading and currency, and which routes they kept -- gone;
    /// the FAA's and the weather's stay, as the charts do.
    public static func forgetPilotOwn(in folder: URL = folder) {
        for group in [Kind.goNoGo.rawValue, "routes"] {
            try? FileManager.default.removeItem(at: folder.appending(path: group, directoryHint: .isDirectory))
        }
    }
}

nonisolated extension KeptForAir {
    /// A key's SHA-256 in hex, its file's name. On Linux, where `swift
    /// test` runs and CryptoKit is not, a 64-bit FNV-1a in its place: the
    /// names are this device's own, never compared with another's.
    public static func digest(_ key: String) -> String {
        #if canImport(CryptoKit)
        SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        #else
        String(Data(key.utf8).reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }, radix: 16)
        #endif
    }
}
