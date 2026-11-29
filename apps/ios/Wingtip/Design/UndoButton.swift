import SwiftUI
import WingtipKit

/// The system's Undo in the bar, in place of the hand-built Undo bar and
/// rows (the owner, 2026-11-10: "every hand-built component replaced by
/// stock"). Every destructive edit -- the route cleared or a stop taken
/// off, a logbook flight, a saved flight or a Favorite deleted -- is
/// registered with the window's UndoManager (`@Environment(\.undoManager)`),
/// so shake to undo, the keyboard's Command-Z and the Edit menu take it
/// back as they do in Apple's own apps, and this button shows in the
/// sheet's bar while there is something to undo.
struct UndoToolbarItem: ToolbarContent {
    @Environment(\.undoManager) private var undoManager

    var body: some ToolbarContent {
        // Read for Observation: the item comes and goes as the
        // UndoManager's stack does (UndoWatch).
        let _ = UndoWatch.shared.changes
        if let undoManager, undoManager.canUndo {
            ToolbarItem(placement: .topBarLeading) {
                Button { undoManager.undo() } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .accessibilityLabel(undoManager.undoActionName.isEmpty ? "Undo" : "Undo \(undoManager.undoActionName)")
                .accessibilityIdentifier("undo")
            }
        }
    }
}
