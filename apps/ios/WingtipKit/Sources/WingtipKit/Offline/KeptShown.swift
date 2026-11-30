import Foundation
import Observation

/// Which answers on the screens are the kept ones, and from when: noted
/// as each model falls back on what KeptForAir (or Kept, for the briefing
/// and the plan) holds, and cleared as the planner answers again, so a
/// screen says its age only while it is showing an old answer.
@MainActor
@Observable
public final class KeptShown {
    public init() {}

    public static let shared = KeptShown()

    public private(set) var at: [String: Date] = [:]

    private static func name(_ kind: KeptForAir.Kind, _ key: String) -> String { "\(kind.rawValue)|\(key)" }

    /// The kept answer of `kind` for `key` shown, fetched at `at`; nil once
    /// a fresh one is.
    public func note(_ kind: KeptForAir.Kind, key: String, at date: Date?) {
        let name = Self.name(kind, key)
        if at[name] != date { at[name] = date }
    }

    public func at(_ kind: KeptForAir.Kind, key: String) -> Date? { at[Self.name(kind, key)] }
}
