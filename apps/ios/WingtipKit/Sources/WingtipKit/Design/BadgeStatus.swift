import Foundation

/// A status a pilot scans a list or a card for, as a badge: the web's
/// StatusBadge (components/StatusBadge; docs/design/rules.md §9, the owner,
/// 2026-11-14: "Use badges where we can for example tfr active etc."). Each
/// a fill from design/tokens.json's color.badge.status-* under white words
/// at 4.5:1 or more, its word in the badge type role (iOS's Caption 1,
/// semibold). The word is the badge's own text, so VoiceOver reads it; the
/// words that explain it (until when, how far) stay text beside it.
public enum BadgeStatus: String, CaseIterable, Sendable {
    /// In force now: a TFR, a NOTAM, a special-use area hot.
    case active
    /// In force later, not yet.
    case later
    /// Scheduled but not in use now: a special-use area cold.
    case cold
    /// Closed by NASR or a NOTAM (decision 0043): never shown as open.
    case closed
    /// A navaid or a service not working.
    case outOfService
    /// Who may use a field, where it is not public (NASR's use and ownership).
    case privateUse, military, joint
    /// A tracked airplane: flying, on the ground, squawking an emergency.
    case inAir, ground, emergency

    /// The word it says when the caller gives none (the web's STATUS).
    public var word: String {
        switch self {
        case .active: "Active"
        case .later: "Later"
        case .cold: "Cold"
        case .closed: "Closed"
        case .outOfService: "Out of service"
        case .privateUse: "Private"
        case .military: "Military"
        case .joint: "Joint use"
        case .inAir: "In the air"
        case .ground: "On the ground"
        case .emergency: "Emergency"
        }
    }
}
