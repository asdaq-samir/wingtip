import Observation

/// The taps a pilot feels on a key action, one token each (WingtipHaptic,
/// design/tokens.json's haptic group): an altitude set, Direct To or Fly
/// Here taken, an alert or a copilot warning shown, a point held on the
/// map. Whatever does the
/// action counts it here, a model or a view alike; FeelHost, on the root,
/// plays it. Whether it is felt is the system's own haptics switch's to
/// say: a tap is not motion, so Reduce Motion leaves it be.
@MainActor
@Observable
public final class Feel {
    public init() {}

    public static let shared = Feel()

    public enum Kind { case altitude, directTo, warning, held }

    public private(set) var altitude = 0
    public private(set) var directTo = 0
    public private(set) var warning = 0
    public private(set) var held = 0

    public static func tap(_ kind: Kind) {
        switch kind {
        case .altitude: shared.altitude += 1
        case .directTo: shared.directTo += 1
        case .warning: shared.warning += 1
        case .held: shared.held += 1
        }
    }
}
