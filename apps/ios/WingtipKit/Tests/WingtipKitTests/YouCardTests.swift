import Foundation
import Testing
@testable import WingtipKit

/// You, the avatar's card (YouCard): signed out it says Sign In once, with
/// no "You" in its bar and the rows that need an account there but
/// disabled, with no words of their own; signed in its head is the name
/// as given, never an email address, else Add Your Name.
@MainActor
struct YouCardTests {
    nonisolated static func pilot(fullName: String? = nil, displayName: String = "") -> Pilot {
        Pilot(developer: false, displayName: displayName, email: "pilot@example.com", fullName: fullName, id: 1)
    }

    @Test func signedOutSaysSignInOnce() {
        let you = YouCard(pilot: nil)
        #expect(you.head == .signIn)
        #expect(!you.showsTitle)
        // Every row is still listed: the account's greyed, the rest open.
        #expect(you.rows == YouRow.allCases)
        #expect(you.rows.filter { !you.enabled($0) } == [.pilotDetails, .logbook, .connectedApps])
        // The head's Sign In is the one: no row says it again.
        #expect(!you.rows.contains { $0.title.localizedCaseInsensitiveContains("sign in") })
    }

    @Test func signedInEveryRowOpensUnderTheBarsTitle() {
        let you = YouCard(pilot: Self.pilot(fullName: "Amelia Earhart"))
        #expect(you.head == .name("Amelia Earhart"))
        #expect(you.showsTitle)
        #expect(you.rows.allSatisfy(you.enabled))
    }

    @Test func theHeadIsTheNameAsGivenNeverAnAddress() {
        #expect(YouCard(pilot: Self.pilot(fullName: "  ", displayName: "Amelia")).head == .name("Amelia"))
        #expect(YouCard(pilot: Self.pilot(fullName: nil, displayName: "pilot@example.com")).head == .addName)
        #expect(YouCard(pilot: Self.pilot(fullName: "a@b.c", displayName: "")).head == .addName)
    }

    @Test func everyRowHasAHandleOfItsOwn() {
        #expect(Set(YouRow.allCases.map(\.testID)).count == YouRow.allCases.count)
    }
}
