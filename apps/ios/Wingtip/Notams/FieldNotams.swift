import Foundation
import Observation
import WingtipKit

/// The airport card's NOTAMs, its view model (the web's fieldNotams and
/// notamBadges): the field's own NOTAMs and the TFRs within 5 nm of it,
/// best first as the engine ranks them (/api/airport/{ident}/notams), each
/// read for a pilot by the engine on the planner (notam_read, notam_card,
/// notam_subject, notam_affects; app.notam_reading), a TFR here by tfr_read
/// from its facts, as the web reads them. 14 CFR 91.103
/// asks for the NOTAMs of every field a flight uses; a card is where a
/// pilot looks at one field. Nothing here is a rule: every word and every
/// badge is the engine's.
@MainActor @Observable
final class FieldNotams {
    /// The section's first few, the engine's top three (notams_ranked says
    /// its top three first), the title the way to the rest, as the web's.
    static let first = 3

    private(set) var ident = ""
    /// The field's names as its NOTAMs write it (FieldNotamWords.idents).
    private(set) var idents: [String] = []
    private(set) var ranked: APINotamsRanked?
    /// Where they couldn't be had, said where they go: none shown must not
    /// read as none in force.
    private(set) var problem: String?
    /// The section opened to every one, by kind.
    var all = false
    /// The NOTAMs a badge opened as a page of the card's stack, for a badge
    /// whose row's own tap does something else (an approach's plate) and
    /// for the card's head.
    var opened: OpenNotams?
    private(set) var readings: [String: EngineContract.NotamReadAnswer] = [:]
    private(set) var tfrs: [String: EngineContract.TfrReadAnswer] = [:]
    /// Each NOTAM's own card as the engine reads it from its parts
    /// (notam_card): what happened, its category, its effect, the
    /// procedures it takes away; none where the engine could not read it.
    private(set) var cards: [String: EngineContract.NotamCardAnswer] = [:]
    private(set) var marks = NotamMarks()
    private var place: AirportPlace?

    var notams: [APIRankedNotam] { ranked?.notams ?? [] }
    var long: Bool { notams.count > Self.first }
    var shown: [APIRankedNotam] { all || !long ? notams : Array(notams.prefix(Self.first)) }

    /// The field's NOTAMs, kept for the air, read and marked on the card.
    func load(_ ident: String, force: Bool = false) async {
        if ident != self.ident { all = false }
        self.ident = ident
        do {
            let fresh = try await KeptForAir.answer(.notams, key: KeptForAir.fieldNotamsKey(ident)) { try await Planner.notams(ident) }.value
            await take(fresh, for: ident)
        } catch {
            if ranked == nil || force {
                problem = Problems.say("Its NOTAMs could not be had, so closures and TFRs aren't shown", error)
            }
        }
    }

    /// The answer read: each NOTAM's reading and card as the planner sent
    /// them, each TFR by tfr_read, once, off the main actor (a busy field
    /// has dozens), and taken while the card still shows the field.
    private func take(_ fresh: APINotamsRanked, for ident: String) async {
        let names: [String]
        do {
            names = try FieldNotamWords.idents(ident)
        } catch {
            problem = Problems.say("Its NOTAMs could not be read, so closures and TFRs aren't shown", error)
            return
        }
        let read = await Self.read(fresh.notams)
        guard ident == self.ident else { return }
        idents = names
        ranked = fresh
        problem = nil
        readings = read.readings
        tfrs = read.tfrs
        cards = read.cards
        remark()
    }

    @concurrent
    private nonisolated static func read(_ notams: [APIRankedNotam]) async
        -> (readings: [String: EngineContract.NotamReadAnswer], tfrs: [String: EngineContract.TfrReadAnswer],
            cards: [String: EngineContract.NotamCardAnswer]) {
        var readings: [String: EngineContract.NotamReadAnswer] = [:]
        var tfrs: [String: EngineContract.TfrReadAnswer] = [:]
        var cards: [String: EngineContract.NotamCardAnswer] = [:]
        for notam in notams {
            if notam.kind == "tfr" {
                tfrs[notam.id] = try? FieldNotamWords.readTfr(notam)
            } else {
                readings[notam.id] = FieldNotamWords.planner(notam.reading)
                // Read with the feed's end there: a firm one keeps a permanent
                // NOTAM from reading "until the charts are updated".
                cards[notam.id] = FieldNotamWords.planner(notam.card)
            }
        }
        return (readings, tfrs, cards)
    }

    /// What the empty list says of a field outside the NOTAM system: a
    /// private one NASR gives no NOTAM_ID (the engine's
    /// airport_notams_none); nil where "none heard" is right. A Result, so
    /// a failed rule is said rather than read as "none heard".
    var outsideNotams: Result<String?, any Error> {
        guard let place else { return .success(nil) }
        return Result { try Engine.airportNotamsNone(private: place.isPrivate, military: place.military, notamId: place.notamId) }
    }

    /// The card's place, which the badges go next to.
    func attach(_ place: AirportPlace?) {
        guard place != self.place else { return }
        self.place = place
        remark()
    }

    private func remark() {
        marks = FieldNotamWords.marks(notams, place: place)
    }

    func reading(_ notam: APIRankedNotam) -> EngineContract.NotamReadAnswer? { readings[notam.id] }
    func tfr(_ notam: APIRankedNotam) -> EngineContract.TfrReadAnswer? { tfrs[notam.id] }
    func card(_ notam: APIRankedNotam) -> EngineContract.NotamCardAnswer? { notam.kind == "tfr" ? nil : cards[notam.id] }

    /// Which part of the planned flight a NOTAM of this field affects, the
    /// chip on its page: the roles the field plays in the plan (by any of
    /// its idents), as the planner sends it read for every role (its
    /// `affects`, the engine's notam_affects: which each reaches, and
    /// whether it takes a procedure that role flies, in the engine's
    /// order), the first of those the field plays, as the web's. Only one in force affects the flight; none where the field
    /// plays no part or the engine could not say.
    func affects(_ notam: APIRankedNotam, dep: String, stops: [String], dest: String, alternate: String?)
        -> EngineContract.NotamAffectsAnswerAffectsItem? {
        guard notam.kind != "tfr", notam.inForce != false else { return nil }
        let upper = idents.map { $0.uppercased() }
        func its(_ field: String?) -> Bool { field.map { !$0.isEmpty && upper.contains($0.uppercased()) } ?? false }
        let plays: [(String, Bool)] = [("departure", its(dep)), ("stop", stops.contains { its($0) }), ("arrival", its(dest)),
                                       ("alternate", its(alternate))]
        let roles = Set(plays.filter(\.1).map(\.0))
        guard !roles.isEmpty, let affects: [EngineContract.NotamAffectsAnswerAffectsItem] = FieldNotamWords.planner(notam.affects) else { return nil }
        return affects.first { roles.contains($0.role) }
    }

    /// The field's own time zone, the planner's, for a NOTAM card's times;
    /// nil where it is not known (the times are then UTC).
    var zone: TimeZone? { ranked?.timeZone.flatMap(TimeZone.init(identifier:)) }
    /// The field's name, under a NOTAM card's title.
    var fieldName: String? { place?.name }

    /// Its first line: what happened in our words (notam_card's title:
    /// notam_read's what, else what its parts say, as the web's whatOf),
    /// else its words written out; a TFR's kind and rule (tfr_read).
    func what(_ notam: APIRankedNotam) -> String {
        if notam.kind == "tfr" { return tfr(notam)?.what ?? "TFR" }
        if let title = card(notam)?.title { return title }
        guard let read = reading(notam) else { return NotamRows.summary(notam) }
        return read.what ?? read.words
    }

    /// Where it is, only where that is not obvious: a NOTAM's place off
    /// the field, a TFR's levels and where it is from the field.
    func place(_ notam: APIRankedNotam) -> String? {
        notam.kind == "tfr" ? tfr(notam)?.where : reading(notam)?.where
    }

    /// The heading of its own page: what kind it is ("Runway", "Security TFR").
    func heading(_ notam: APIRankedNotam) -> String {
        notam.kind == "tfr" ? (tfr(notam)?.heading ?? "TFR") : (reading(notam)?.heading ?? "NOTAM")
    }

    /// Its time lines (FieldNotamWords.timeLines), now, on its row and on
    /// its own card alike: its end "Permanent" where the engine's
    /// notam_card says it runs until the charts are updated.
    func times(_ notam: APIRankedNotam, now: Date = .now) -> [FieldNotamWords.TimeLine] {
        FieldNotamWords.timeLines(notam, read: reading(notam), untilCharts: card(notam)?.untilCharts ?? false, zone: zone, now: now)
    }

    /// The NOTAMs by what they are about, the engine's heading (Runway,
    /// Taxiway, Obstacle ...; a TFR's "TFR"), each kind where its first ranks.
    func kinds(_ notams: [APIRankedNotam]) -> [(kind: String, notams: [APIRankedNotam])] {
        var order: [String] = []
        var by: [String: [APIRankedNotam]] = [:]
        for notam in notams {
            let kind = notam.kind == "tfr" ? "TFR" : (reading(notam)?.heading ?? "Other")
            if by[kind] == nil { order.append(kind) }
            by[kind, default: []].append(notam)
        }
        return order.map { ($0, by[$0] ?? []) }
    }

    /// The NOTAMs a mark opened, by their ids, in its order.
    func notams(_ open: OpenNotams) -> [APIRankedNotam] {
        open.ids.compactMap { id in notams.first { $0.id == id } }
    }
}

/// Which NOTAMs a tap on a badge opens, as a page of the card's stack.
struct OpenNotams: Hashable, Identifiable {
    let ids: [String]
    var id: [String] { ids }
}

/// A badge on one of the card's things: the engine's word, how bad, what it
/// says, and the NOTAMs in force on it, the worst's first.
struct NotamMark: Equatable {
    var word: String
    var severity: String
    var label: String
    var notams: [APIRankedNotam]

    /// Closed or not to be used: red; otherwise the caution's colours.
    var unusable: Bool { severity == "unusable" }
    var open: OpenNotams { OpenNotams(ids: notams.map(\.id)) }
}

/// The card's badges by what they are next to: the field and its fuel, its
/// runways, lights and frequencies by their index in the place's lists,
/// its approaches by their chart's address.
struct NotamMarks: Equatable {
    var field: NotamMark?
    var fuel: NotamMark?
    var runway: [Int: NotamMark] = [:]
    var light: [Int: NotamMark] = [:]
    var frequency: [Int: NotamMark] = [:]
    var approach: [String: NotamMark] = [:]
}
