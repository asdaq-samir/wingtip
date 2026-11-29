import Foundation
import Testing
@testable import Wingtip
import WingtipKit

/// A route typed or pasted whole (TypedRoute, FPL's Type Route): read by
/// the engine's route_read as item 15 of FAA Form 7233-4 has it, the
/// first point left from, the last landed at, the cruise from a level
/// group, and the field filled with the route as it is.
struct TypedRouteTests {
    @Test func aFiledRouteIsItsPointsInOrder() throws {
        let read = try #require(try TypedRoute.read("kpwk dct obk v100 klas"))
        #expect(read.dep == "KPWK")
        #expect(read.dest == "KLAS")
        #expect(read.stops == ["OBK", "V100"])
        #expect(read.cruiseFt == nil)
    }

    @Test func aLevelGroupIsTheCruise() throws {
        let read = try #require(try TypedRoute.read("N0110A065 KMSN KOSH"))
        #expect(read.dep == "KMSN")
        #expect(read.dest == "KOSH")
        #expect(read.stops.isEmpty)
        #expect(read.cruiseFt == 6500)
    }

    @Test func aPositionIsKeptWhole() throws {
        let read = try #require(try TypedRoute.read("@42.3246,-88.0741 KMSN"))
        #expect(read.dep == "@42.3246,-88.0741")
        #expect(read.dest == "KMSN")
    }

    @Test func onePointIsNoRoute() throws {
        #expect(try TypedRoute.read("KMSN") == nil)
        #expect(try TypedRoute.read("   ") == nil)
    }

    @Test func theFieldStartsWithTheRouteAsItIs() {
        #expect(TypedRoute.words(dep: "C81", stops: ["KJVL"], dest: "KMSN") == "C81 KJVL KMSN")
        #expect(TypedRoute.words(dep: "", stops: [], dest: "KMSN") == "KMSN")
    }

    /// The typed SIDs and STARs are found by the engine's route_typed_picks:
    /// a departure from the departure with the point after it as its
    /// transition, an arrival into the destination, a name neither
    /// publishes missed.
    @Test @MainActor func typedProceduresArePickedByTheEngine() async throws {
        let read = try #require(try TypedRoute.read("KMSP BAEE1 BAE NOPE1 OSH OSHH2 KATW"))
        let lists: [String: ProcedureList] = [
            "KMSP": ProcedureList(airport: "KMSP", cycle: "2611", procedures: [
                APIProcedureSummary(id: "BAEE1", kind: "departure", name: "BAEE ONE", runwayTransitions: [], transitions: ["BAE"]),
            ]),
            "KATW": ProcedureList(airport: "KATW", cycle: "2611", procedures: [
                APIProcedureSummary(id: "OSHH2", kind: "arrival", name: "OSHH TWO", runwayTransitions: [], transitions: []),
            ]),
        ]
        let found = await TypedRoute.picks(read) { lists[$0] }
        #expect(found.picks.map(\.id) == ["BAEE1", "OSHH2"])
        #expect(found.picks.first?.transition == "BAE" && found.picks.first?.ident == "KMSP")
        #expect(found.missed == ["NOPE1"])
    }

    /// A STAR into a field whose list did not come is unchecked, never
    /// said unpublished; the SID out of the one that did is picked.
    @Test @MainActor func aProcedureOfAFieldWithNoListIsUnchecked() async throws {
        let read = try #require(try TypedRoute.read("KMSP BAEE1 BAE OSH OSHH2 KATW"))
        let kmsp = ProcedureList(airport: "KMSP", cycle: "2611", procedures: [
            APIProcedureSummary(id: "BAEE1", kind: "departure", name: "BAEE ONE", runwayTransitions: [], transitions: ["BAE"]),
        ])
        let found = await TypedRoute.picks(read) { $0 == "KMSP" ? kmsp : nil }
        #expect(found.picks.map(\.id) == ["BAEE1"])
        #expect(found.missed.isEmpty && found.unchecked == ["OSHH2"])
        #expect(TypedRoute.uncheckedWords(found.unchecked, read: read).hasPrefix("OSHH2 could not be checked"))
    }
}
