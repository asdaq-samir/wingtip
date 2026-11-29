import AppIntents
import Foundation
import UIKit
import UserNotifications
import WingtipKit

/// What the app tells the pilot while it is not in front -- a call to us
/// on the radio (ClearanceListener), an airplane near own ship
/// (Traffic), a watched airplane taking off or landing (Tracking) -- as
/// a time-sensitive notification, the level Apple keeps for what a
/// person needs now and lets through a Focus; and never for what the
/// app is showing on its own screen, where the banner, the amber mark or
/// the haptics say it. Permission is asked once, in the moment the pilot
/// first asks for one of these, as the HIG has it, not at launch.
@MainActor
enum Notifications {
    private static var asked = false

    /// The system's sheet, once per launch at most (the system itself
    /// shows it once per install): the pilot has just set a watch, turned
    /// the radio on, or has traffic near on the screen.
    static func allow() async {
        guard !asked else { return }
        asked = true
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Whether the app is on the screen: what it shows there is not
    /// notified as well.
    static var inFront: Bool { UIApplication.shared.applicationState == .active }

    /// Told as a time-sensitive notification where the app is not in
    /// front; false where it is, and the caller shows it on the screen
    /// instead. One id replaces an earlier notification of the same thing
    /// (the same airplane near again) rather than stacking them. What it is
    /// about (`about`: a field, the flight) is told to Siri on iOS 27, so
    /// "what does this mean" asked over the notification is about it.
    @discardableResult
    static func tell(_ title: String, _ body: String, id: String = UUID().uuidString, about: [EntityIdentifier] = []) -> Bool {
        guard !inFront else { return false }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        if !about.isEmpty { content.appEntityIdentifiers = about }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        // Private: a title names traffic, a watched airplane or a call to
        // the pilot, and a public line goes into any sysdiagnose they share
        // (the deep security review of 2026-11-21).
        Log.records.notice("notified: \(title, privacy: .private)")
        return true
    }
}
