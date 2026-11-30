import SwiftUI
import WingtipKit

/// The undo bar at the plan's foot, over the figures strip: the change's
/// words and Undo, in the glass that floats over the map, as iOS offers
/// an undo after a delete (Mail's "Undo", Photos' and Files' bars) and the
/// web's toast does. Undo is the plan's UndoManager's, the same step
/// shake and ⌘Z take (Plan.remember registered it), so the bar holds no
/// state of the route's; it goes after `UndoOffer.shown`, on Undo, or when
/// another change takes its place. VoiceOver hears the change as it is
/// made (Plan.remember's announcement), and Undo is the bar's one button.
struct UndoBar: View {
    @Environment(Plan.self) private var plan

    var body: some View {
        if let offer = plan.undoOffer {
            HStack(spacing: WingtipSpace.md) {
                Text(offer.words)
                    .font(WingtipType.row)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    plan.dismissUndo(offer)
                    plan.undoManager.undo()
                } label: {
                    Text("Undo").font(WingtipType.row.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .hitArea()
                .disabled(!plan.undoManager.canUndo)
                .accessibilityLabel("Undo \(offer.words)")
                .accessibilityIdentifier("undo-bar-undo")
            }
            .padding(.horizontal, WingtipSpace.lg)
            .frame(minHeight: WingtipSize.tapTarget)
            .floatingGlass(in: Capsule())
            .padding(.horizontal, WingtipSpace.lg)
            .padding(.bottom, WingtipSpace.sm)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("undo-bar")
            .task(id: offer.id) {
                try? await Task.sleep(for: UndoOffer.shown)
                plan.dismissUndo(offer)
            }
        }
    }
}
