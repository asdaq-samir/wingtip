import SwiftUI
import WingtipKit

// The ink of a due date: the view's half of Due (WingtipKit's
// API/PilotExtras), the engine's tone in the app's colours.
extension Due {
    /// How near it falls due, the engine's (`due_tone`: past, within the
    /// reminders' 30 days or 10 hours, further off), in the app's inks;
    /// plain where the engine cannot say, the refusal logged.
    var tone: Color {
        do {
            switch try Engine.dueTone(daysLeft: daysLeft.map(Double.init), hoursLeft: hoursLeft) {
            case "stop": return WingtipInk.problem
            case "caution": return WingtipInk.caution
            case "ok": return WingtipInk.go
            default: return .secondary
            }
        } catch {
            Log.engine.error("due_tone: \(error.localizedDescription, privacy: .public)")
            return .secondary
        }
    }
}
