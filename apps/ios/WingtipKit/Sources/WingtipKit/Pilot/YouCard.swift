import Foundation

/// A row of You's one list (YouView), in its order: its words, its handle
/// for the UI tests, and whether it needs an account.
public enum YouRow: CaseIterable, Sendable {
    case pilotDetails, airplanes, flights, logbook, minimums, documents, training, emergency, connectedApps

    /// The row's title, as the Settings app's rows read.
    public var title: String {
        switch self {
        case .pilotDetails: "Pilot Details"
        case .airplanes: "Airplanes"
        case .flights: "Flights"
        case .logbook: "Logbook"
        case .minimums: "Minimums"
        case .documents: "Documents"
        case .training: "Training"
        case .emergency: "Emergency"
        case .connectedApps: "Connected Apps"
        }
    }

    /// The row's accessibility identifier, where the UI tests reach it.
    public var testID: String {
        switch self {
        case .pilotDetails: "pilot-details-row"
        case .airplanes: "airplanes-row"
        case .logbook: "logbook-row"
        case .documents: "documents-row"
        case .training: "training-row"
        case .emergency: "setup-emergency"
        case .connectedApps: "connected-apps-row"
        case .flights: "flights-row"
        case .minimums: "minimums-row"
        }
    }

    /// What is the account's: the pilot's details, the logbook and the AI
    /// apps connected through the connector (the deep security review of
    /// 2026-11-21, N2). The rest is kept on this phone and works signed out.
    public var needsAccount: Bool {
        switch self {
        case .pilotDetails, .logbook, .connectedApps: true
        case .airplanes, .flights, .minimums, .documents, .training, .emergency: false
        }
    }
}

/// You, the avatar's card (YouView), as Apple Maps' account card: what its
/// head says and which rows a pilot can open. Signed out it says so once
/// (the owner, 2026-11-13): the head's large line is Sign In, with no
/// "You" in the bar and nothing more under it, and the rows that need an
/// account are there but disabled, with no words of their own.
public struct YouCard: Equatable, Sendable {
    /// The head's large line.
    public enum Head: Equatable, Sendable {
        case signIn
        /// Signed in with no name given: Add Your Name, opening Pilot Details.
        case addName
        case name(String)
    }

    public let head: Head

    public init(pilot: Pilot?) {
        guard let pilot else {
            head = .signIn
            return
        }
        head = Self.name(fullName: pilot.fullName, displayName: pilot.displayName).map(Head.name) ?? .addName
    }

    public var signedIn: Bool { head != .signIn }

    /// The bar's "You": the head says who it is, and signed out the title
    /// goes too, so the card says Sign In alone.
    public var showsTitle: Bool { signedIn }

    /// The rows, every one listed signed in or out.
    public var rows: [YouRow] { YouRow.allCases }

    /// Whether the row opens: one that needs an account only signed in.
    public func enabled(_ row: YouRow) -> Bool { signedIn || !row.needsAccount }

    /// The name as given, never the address an email sign-in names the
    /// pilot by: the full name, else the display name, else none.
    public static func name(fullName: String?, displayName: String?) -> String? {
        for candidate in [fullName, displayName] {
            if let text = candidate?.trimmingCharacters(in: .whitespaces), !text.isEmpty, !text.contains("@") { return text }
        }
        return nil
    }
}
