import Foundation
import Testing
@testable import Wingtip
import WingtipKit

/// An instructor past their date is warned and still signs (14 CFR
/// 61.197(a) and (e), the owner's rule of 2026-10-26): the warning's
/// words match the web's lib/endorsements, and the signature line keeps
/// the passed date.
@MainActor
struct CfiWarnTests {
    private func jo(_ until: String?, _ kind: String) -> Instructor {
        Instructor(asking: [], certificate: "987654321CFI", fullName: "J. J. Jones", kinds: [], reviews: [], signed: [], students: [], until: until, untilKind: kind)
    }

    @Test func nothingOnOrBeforeTheDate() throws {
        #expect(try Endorsing.lapseWarning(jo("2026-10-25", "RE"), signedOn: "2026-10-25") == nil)
        #expect(try Endorsing.lapseWarning(jo(nil, "RE"), signedOn: "2026-10-25") == nil)
    }

    @Test func recentExperienceRunOut() throws {
        #expect(try Endorsing.lapseWarning(jo("2025-12-31", "RE"), signedOn: "2026-10-25")
            == "Your recent experience ran out on 31 Dec 2025: 14 CFR 61.197(a) asks for recent experience in the preceding 24 calendar months before you sign as an instructor.")
    }

    @Test func anOlderCertificateExpired() throws {
        let words = try Endorsing.lapseWarning(jo("2025-11-30", "EXP"), signedOn: "2026-10-25")
        #expect(words?.hasPrefix("Your certificate expired on 30 Nov 2025: 14 CFR 61.197(e)") == true)
        #expect(Endorsing.signatureLine(jo("2025-11-30", "EXP"), signedOn: "2026-10-25") == "/s/ 10-25-2026 J. J. Jones 987654321CFI Exp. 11-30-2025")
    }

    /// An A.13 at an appendix D section 4 airport warns, never refuses
    /// (14 CFR 91.131(b)(2)); one under a Class B but not listed does not.
    @Test func aSoloAtAnAirportNoStudentMayUse() throws {
        let ord = try Endorsing.warnings("class-b-airport", fields: ["airport": "Chicago O'Hare (KORD)"])
        #expect(ord.count == 1 && ord[0].contains("91.131(b)(2)"))
        #expect(try Endorsing.warnings("class-b-airport", fields: ["airport": "Chicago Midway (KMDW)"]).isEmpty)
    }
}
