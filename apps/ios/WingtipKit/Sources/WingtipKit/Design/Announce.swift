import Foundation

/// What VoiceOver says of a live alert as it comes (the app's
/// VoiceOverAnnouncer, AccessibilityNotification's), a test's own in its place.
public protocol Announcer {
    func alert(_ words: String, urgent: Bool)
}

/// A live alert said by VoiceOver as it comes, where a sighted pilot sees
/// it come in: through the app's announcer, named at launch (WingtipApp).
@MainActor
public enum Announce {
    /// None until the app names VoiceOver's.
    public static var announcer: (any Announcer)?

    public static func alert(_ words: String, urgent: Bool = false) {
        announcer?.alert(words, urgent: urgent)
    }
}
