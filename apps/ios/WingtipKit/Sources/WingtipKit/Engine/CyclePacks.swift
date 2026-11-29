import Foundation
import Synchronization

/// The planner's list of the phones' packs of its FAA cycle
/// (/api/cycle-packs, the planner's CyclePacks).
public nonisolated struct CyclePackIndex: Codable, Equatable, Sendable {
    public nonisolated struct Region: Codable, Equatable, Sendable {
        public let name: String
        public let west: Double
        public let south: Double
        public let east: Double
        public let north: Double
        public let bytes: Int
        public let crc32: Int

        public init(name: String, west: Double, south: Double, east: Double, north: Double, bytes: Int, crc32: Int) {
            self.name = name
            self.west = west
            self.south = south
            self.east = east
            self.north = north
            self.bytes = bytes
            self.crc32 = crc32
        }
    }

    public let cycle: String
    public let builtAt: Double
    public let toleranceDeg: Double
    public let worstNm: Double
    public let regionDeg: Int
    public let regions: [Region]

    public init(cycle: String, builtAt: Double, toleranceDeg: Double, worstNm: Double, regionDeg: Int, regions: [Region]) {
        self.cycle = cycle
        self.builtAt = builtAt
        self.toleranceDeg = toleranceDeg
        self.worstNm = worstNm
        self.regionDeg = regionDeg
        self.regions = regions
    }
}

/// The cycle packs kept on the phone, a region each (wingtip.cycle_pack's
/// write_phone), so the airspace over a point is answered with no
/// connection: kept along a route with its chart (KeepForAir),
/// and fetched again for the regions kept when the FAA's cycle turns or
/// a pack is rebuilt within it.
/// Under Application Support, not Caches: iOS may not clear them when
/// space is short, as it may the chart's tiles, and they are small.
///
/// What changes is one `State` behind one mutex, never held over a file:
/// a pan's airspace queries read the index without waiting on a keep.
public final nonisolated class CyclePacks: Sendable {
    public static let shared = CyclePacks()

    public let root: URL
    private nonisolated struct State {
        /// index.json as last read or written, so a pan's queries do not
        /// read and decode it again each time (nil: not read yet).
        public var known: CyclePackIndex??
        /// Bumped as a keep writes the index, so a read made before it is
        /// not kept after it.
        public var version = 0
        /// The keep under way: one at a time (`keep`).
        public var keeping: Task<Void, Never>?
    }
    private let state = Mutex(State())

    public init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "cycle-packs", directoryHint: .isDirectory)
    }

    private var indexFile: URL { root.appending(path: "index.json") }

    /// The list the packs on the phone were fetched by, read from disk
    /// once and kept as `keep` writes it.
    public var index: CyclePackIndex? {
        let (known, version) = state.withLock { ($0.known, $0.version) }
        if let known { return known }
        let read = (try? Data(contentsOf: indexFile)).flatMap { try? Planner.snakeCase.decode(CyclePackIndex.self, from: $0) }
        state.withLock { s in
            if s.version == version, s.known == nil { s.known = .some(read) }
        }
        return read
    }

    public func path(cycle: String, region: String) -> URL {
        root.appending(path: "\(cycle)/\(region).pack")
    }

    /// The packs of these regions fetched where the phone has not got
    /// them for the planner's cycle, and the regions already kept fetched
    /// again where the cycle has turned or where a pack's contents have
    /// changed within it (its crc32 in the list is not the one in the
    /// header of the pack on disk: a pack rebuilt with more of the FAA's
    /// fields, as the special-use areas' limits were on 2026-11-12, keeps
    /// its cycle's name). The phone moves to the new cycle,
    /// and the older one is removed, only once every region it wants of
    /// the new one is on disk: a pack that failed to come leaves the old
    /// cycle's packs in use, so a pilot is never left with no airspace
    /// for the air because one fetch failed. Quiet where the planner
    /// cannot be reached: the next keep tries again, and finds the packs
    /// already fetched in the new cycle's folder.
    ///
    /// One keep at a time: a keep asked for while another runs waits for
    /// it, then finds the packs it fetched already on disk (by their
    /// crc32), so no pack is fetched twice and no sweep of the old cycle's
    /// folders runs while another keep is writing into one.
    public func keep(regions wanted: Set<String>) async {
        let task = state.withLock { s in
            let before = s.keeping
            let task = Task { [self] in
                await before?.value
                await keepNow(regions: wanted)
            }
            s.keeping = task
            return task
        }
        await task.value
    }

    @concurrent
    private func keepNow(regions wanted: Set<String>) async {
        // The planner's index, read as the phone keeps it (in camel case).
        guard let answer = try? await Planner.call(.usual, { try await $0.cyclePacks().ok.body.json }),
              let fresh: CyclePackIndex = try? Engine.recoded(answer, decoder: Planner.snakeCase) else { return }
        let kept = index
        var names = wanted
        if let kept {
            names.formUnion(keptRegions(kept.cycle))
        }
        let listed = Dictionary(uniqueKeysWithValues: fresh.regions.map { ($0.name, $0) })
        try? FileManager.default.createDirectory(at: root.appending(path: fresh.cycle), withIntermediateDirectories: true)
        var whole = true
        for name in names.sorted() {
            guard let region = listed[name] else { continue }
            let file = path(cycle: fresh.cycle, region: name)
            if Self.crc32(of: file) == UInt32(truncatingIfNeeded: region.crc32) { continue }
            // The crc32 in the address: the pack is kept as long as its
            // cycle by the phone's cache and the edge's, which a pack
            // rebuilt within the cycle would otherwise be answered from.
            let address = Planner.cyclePackURL(cycle: fresh.cycle, region: name, crc32: region.crc32)
            guard let (bytes, response) = try? await URLSession.shared.data(from: address),
                  (response as? HTTPURLResponse)?.statusCode == 200, Engine.verify(bytes),
                  (try? bytes.write(to: file, options: .atomic)) != nil else {
                whole = false
                continue
            }
        }
        // The same cycle, or none kept before: what came is used as it is,
        // with nothing older to fall back on. A new cycle only when whole.
        if let kept, kept.cycle != fresh.cycle, !whole { return }
        try? JSONEncoder().encode(answer).write(to: indexFile, options: .atomic)
        // Read again at the next ask, as written (the same keys).
        state.withLock { s in
            s.known = nil
            s.version += 1
        }
        // The old cycle's folders go only once the index names the new one.
        if let editions = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            for edition in editions where edition.hasDirectoryPath && edition.lastPathComponent != fresh.cycle {
                try? FileManager.default.removeItem(at: edition)
            }
        }
    }

    /// The crc32 a pack on disk was written with: its header's, at byte
    /// 36, little-endian (wingtip.cycle_pack's write_phone, which lists
    /// the same figure in /api/cycle-packs). Nil where there is no pack.
    public static func crc32(of file: URL) -> UInt32? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: 36)) != nil,
              let bytes = try? handle.read(upToCount: 4), bytes.count == 4 else { return nil }
        return bytes.reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }

    /// The packs kept again for a new cycle, or changed within it, where
    /// the phone has any.
    @concurrent
    public func refresh() async {
        guard let kept = index, !keptRegions(kept.cycle).isEmpty else { return }
        await keep(regions: [])
    }

    private func keptRegions(_ cycle: String) -> Set<String> {
        let files = (try? FileManager.default.contentsOfDirectory(at: root.appending(path: cycle), includingPropertiesForKeys: nil)) ?? []
        return Set(files.filter { $0.pathExtension == "pack" }.map { $0.deletingPathExtension().lastPathComponent })
    }

    /// Every pack the phone keeps of the cycle, by its file: the regions
    /// its routes cross, for a clearance's places to be found in the air
    /// (Engine.hear).
    public func keptPacks() -> [URL] {
        guard let index else { return [] }
        return keptRegions(index.cycle).sorted().map { path(cycle: index.cycle, region: $0) }
    }

    /// The airspace over a point from the packs on the phone; nil where
    /// its region's pack was never kept. A region the list has no pack of
    /// has nothing drawn in it, and is answered by the rules alone.
    public func airspaceAt(lat: Double, lon: Double) -> AirspaceAt? {
        guard let index else { return nil }
        let region = Engine.region(lat: lat, lon: lon)
        guard index.regions.contains(where: { $0.name == region }) else {
            return Engine.airspaceAt(pack: nil, lat: lat, lon: lon)
        }
        let pack = path(cycle: index.cycle, region: region)
        guard FileManager.default.fileExists(atPath: pack.path) else { return nil }
        return Engine.airspaceAt(pack: pack, lat: lat, lon: lon)
    }
}

public nonisolated extension CyclePacks {
    /// The paths of these regions' packs the phone has, which the engine
    /// maps for the one call (as Ahead.swift asks it too).
    func kept(_ regions: Set<String>, cycle: String) -> [String] {
        regions.sorted().map { path(cycle: cycle, region: $0).path }.filter { FileManager.default.fileExists(atPath: $0) }
    }
}
