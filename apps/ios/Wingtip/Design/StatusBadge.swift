import SwiftUI
import WingtipKit

/// A status's fill, the token's (WingtipKit's BadgeStatus has its word).
extension BadgeStatus {
    /// Its fill, the token's.
    var fill: UIColor {
        switch self {
        case .active: WingtipColor.Badge.statusActive
        case .later: WingtipColor.Badge.statusLater
        case .cold: WingtipColor.Badge.statusCold
        case .closed: WingtipColor.Badge.statusClosed
        case .outOfService: WingtipColor.Badge.statusOutOfService
        case .privateUse: WingtipColor.Badge.statusPrivate
        case .military: WingtipColor.Badge.statusMilitary
        case .joint: WingtipColor.Badge.statusJoint
        case .inAir: WingtipColor.Badge.air
        case .ground: WingtipColor.Badge.statusGround
        case .emergency: WingtipColor.Badge.statusEmergency
        }
    }
}

/// The badge itself: a capsule in the status's fill, its word in white.
/// `words` says more where the status needs it ("Active until 2200Z").
struct StatusBadge: View {
    let status: BadgeStatus
    var words: String?

    init(_ status: BadgeStatus, words: String? = nil) {
        self.status = status
        self.words = words
    }

    var body: some View {
        Text(words ?? status.word)
            .font(WingtipType.badge)
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, WingtipSpace.sm)
            .padding(.vertical, WingtipSpace.xxs)
            .background(Color(uiColor: status.fill), in: .capsule)
    }
}

/// A flight category as a badge (AIM 7-1-7), in the FAA's chip colour
/// under white words, as the web's StatusBadge `category` form; "≈"
/// before it where it is not the field's own report, said as "about".
struct CategoryBadge: View {
    let category: String
    var approximate = false

    var body: some View {
        Text(approximate ? "≈ \(category)" : category)
            .font(WingtipType.badge.bold())
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, WingtipSpace.sm)
            .padding(.vertical, WingtipSpace.xxs)
            .background(Color(uiColor: FlightCategory.words(category)), in: .capsule)
            .accessibilityLabel(approximate ? "about \(SpokenFigures.flightCategory(category))" : SpokenFigures.flightCategory(category))
    }
}

#Preview("StatusBadge") {
    VStack(alignment: .leading, spacing: WingtipSpace.sm) {
        ForEach(BadgeStatus.allCases, id: \.self) { StatusBadge($0) }
        CategoryBadge(category: "MVFR")
        CategoryBadge(category: "IFR", approximate: true)
    }
    .padding()
}
