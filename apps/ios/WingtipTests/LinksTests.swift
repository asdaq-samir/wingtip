import Foundation
import Testing
@testable import Wingtip
import WingtipKit

/// A link opened in the app read into its command (Links), as the web
/// app writes the links it shares: ShareMenu's route, AirportCard's place,
/// AirplaneCard's flight, and a track file from Files.
struct LinksTests {
    @Test func aRouteLinkIsPreviewedNotPlanned() throws {
        // Any page or app can open a link, so it never replaces the pilot's
        // plan: the shared flight's preview first (N3, 2026-11-21).
        let url = URL(string: "https://wingtipmaps.app/app/plan?dep=c81&stops=KJVL,KRHI&dest=kdlh&altitude_ft=4500")!
        #expect(Links.command(for: url) == .sharedFlight(.plan(SharedPlan(dep: "C81", dest: "KDLH", stops: ["KJVL", "KRHI"], altitudeFt: 4500))))
        #expect(Links.command(for: URL(string: "wingtipmaps://plan?dep=C81&dest=KDLH")!) == .sharedFlight(.plan(SharedPlan(dep: "C81", dest: "KDLH"))))
    }

    @Test func aDestinationAloneOpensItsCardAndPlansNothing() throws {
        let url = URL(string: "https://wingtipmaps.app/app/plan?dest=KLAS")!
        #expect(Links.command(for: url) == .weather(ident: "KLAS"))
    }

    @Test func aPlaceOpensItsCardAndAFlightItsAirplane() throws {
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/app/plan?place=KDLH")!) == .weather(ident: "KDLH"))
        // An airplane's profile by its N-number (design/screens.json's `airplane` key).
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/app/plan?airplane=n3429j")!) == .airplane(tail: "N3429J"))
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/app/plan?flight=A1B2C3")!) == .aircraft(hex: "a1b2c3"))
    }

    @Test func theSignInLinkAndAnUnknownPageAreNotCommands() throws {
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/api/auth/magic-link/verify?token=abc")!) == nil)
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/app/plan")!) == nil)
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/app/plan?dep=C81")!) == nil)
    }

    @Test func aScreenOpensByItsNameFromTheSiteOrTheAppsScheme() throws {
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/app/plan?open=logbook")!) == .open(.logbook))
        #expect(Links.command(for: URL(string: "wingtipmaps://plan?open=NAVLOG")!) == .open(.navlog))
        #expect(Links.command(for: URL(string: "wingtipmaps://elsewhere?open=logbook")!) == nil)
        #expect(Links.command(for: URL(string: "https://wingtipmaps.app/app/plan?open=nowhere")!) == nil)
    }

    @Test func aScreenBesideARouteWaitsForThePreview() throws {
        // The route previewed; the named screen is not opened over it.
        let url = URL(string: "https://wingtipmaps.app/app/plan?dep=C81&dest=KDLH&open=brief")!
        #expect(Links.command(for: url) == .sharedFlight(.plan(SharedPlan(dep: "C81", dest: "KDLH"))))
    }

    @Test @MainActor func everyScreenTheStripHasIsOneOfItsWords() throws {
        // The strip opens a screen by the word its field takes for it.
        #expect(StripSheetView.field(for: .flights) == .saved)
        #expect(!StripSheetView.opens(.fpl))
    }

    @Test func aTrackFileIsFlownAndOtherFilesAreNot() throws {
        let gpx = URL(fileURLWithPath: "/tmp/flown.GPX")
        #expect(Links.command(for: gpx) == .track(gpx))
        #expect(Links.command(for: URL(fileURLWithPath: "/tmp/notes.txt")) == nil)
    }
}
