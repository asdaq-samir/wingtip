import Foundation

/// An airplane's checklist as the pilot writes it in plain text (the
/// engine's `checklist_read` and `checklist_write`, the web app's
/// lib/checklist): a line starting "#" a section, every other line an
/// item, its challenge and its response split by a dash or a run of dots,
/// as a printed checklist sets them ("Fuel selector -- Both", "Mixture
/// ..... Rich"). An item before any section is in "Checklist". The limits
/// are the gateway's: 40 characters a title, 80 a challenge or a
/// response. The app writes none of its own: the flight manual's is the
/// airplane's.
public enum ChecklistText {
    /// Thrown where the engine cannot answer, which the checklist's screen
    /// says (ChecklistModel.problem).
    public static func parse(_ text: String) throws -> Checklist {
        Checklist(try Engine.checklistRead(text: text))
    }

    public static func text(of checklist: Checklist) throws -> String {
        try Engine.checklistWrite(checklist: checklist)
    }
}

/// The logbook as a CSV file, out and in (the engine's
/// `logbook_csv_write` and `logbook_csv_read`, the web app's
/// lib/logbookCsv): out in ForeFlight's column names where it has the
/// field; in from that file again or from ForeFlight's own export -- an
/// Aircraft Table, then a Flights Table, each a row of field names
/// (ForeFlight Logbook Guide v14.0, "ForeFlight Template"), its names read
/// whatever their spaces or case. All its landings count as day landings
/// for 61.57(a), the night full-stop ones apart (61.57(b)). The entries
/// are the gateway's, camel case, as the engine reads and writes them.
public enum LogbookCSV {
    /// RFC 4180's rows of fields (the engine's `csv_rows`).
    public static func rows(_ text: String) throws -> [[String]] {
        try Engine.csvRows(text: text)
    }

    /// The logbook as a CSV file, oldest flight first; thrown where the
    /// engine cannot write it. The contract takes each entry as the
    /// gateway's JSON object, which the record is.
    public static func csv(_ entries: [LogbookEntry]) throws -> String {
        try Engine.logbookCsvWrite(entries: entries.map { try Engine.recoded($0) })
    }

    public typealias Skipped = EngineContract.LogbookCsvReadAnswerSkippedItem
    public struct Imported: Equatable {
        public var entries: [LogbookEntryRequest]
        public var skipped: [Skipped]

        public nonisolated init(entries: [LogbookEntryRequest], skipped: [Skipped]) {
            self.entries = entries
            self.skipped = skipped
        }
    }

    /// A logbook CSV read: ForeFlight's, or this logbook's own; thrown
    /// where the engine cannot read it, which the logbook says.
    public static func read(_ text: String) throws -> Imported {
        let read = try Engine.logbookCsvRead(text: text)
        // The engine's entries are the gateway's LogbookEntryRequest by
        // name, so each is read again as the request sent.
        return Imported(entries: try read.entries.map { try Engine.recoded($0) }, skipped: read.skipped)
    }

    /// What an import brought in, in a line.
    public static func summary(_ read: Imported, _ result: LogbookImportResult) -> String {
        var parts = ["\(result.added) flight\(result.added == 1 ? "" : "s") added"]
        if result.duplicates > 0 { parts.append("\(result.duplicates) already in your logbook") }
        if !read.skipped.isEmpty {
            let some = read.skipped.prefix(3).map { "line \($0.line): \($0.reason)" }.joined(separator: "; ")
            parts.append("\(read.skipped.count) row\(read.skipped.count == 1 ? "" : "s") left out (\(some)\(read.skipped.count > 3 ? "; …" : ""))")
        }
        return parts.joined(separator: ", ") + "."
    }
}

/// Endorsements as AC 61-65K has them signed (the web app's
/// lib/endorsements and lib/checkride): the gateway's template with its
/// blanks filled, and the signature line every endorsement carries.
public enum Endorsing {
    /// The template's {blanks} filled: {student} with the name as on the
    /// student's certificate, the rest from the form; runs of space made
    /// one (the engine's `endorsement_render`); thrown where it cannot, and
    /// nothing is signed then.
    public static func render(_ template: String, student: String, fields: [String: String]) throws -> String {
        try Engine.endorsementRender(template: template, student: student, fields: fields)
    }

    /// "/s/ 10-13-2026 J. J. Jones 987654321CFI RE 12-31-2027": the date,
    /// name, certificate number and its end, as AC 61-65K asks.
    public static func signatureLine(_ instructor: Instructor, signedOn: String) -> String {
        let kind = instructor.untilKind == "EXP" ? "Exp." : "RE"
        return "/s/ \(Day.acDay(signedOn)) \(instructor.fullName ?? "") \(instructor.certificate ?? "") \(kind) \(Day.acDay(instructor.until ?? ""))"
    }

    /// The warning above "Sign as" once the instructor's date has passed
    /// on the day of signing, or nil; the engine's `endorsement_lapse`,
    /// the web's lib/endorsements lapseWarning word for word. Never a
    /// block: the owner's rule is to make the pilot aware, not restrict
    /// them (2026-10-26), and the gateway signs either way. A certificate
    /// issued on or after 1 Dec 2024 has no expiration date (14 CFR
    /// 61.19(d)(1)) and its date is the end of the recent experience
    /// 61.197(a) asks for in the preceding 24 calendar months; an older
    /// one expires 24 calendar months from issue, renewal or reinstatement
    /// (61.19(d)(2)), and its privileges then wait for reinstatement under
    /// 61.199 (61.197(e)).
    /// Thrown where the engine cannot say, which the signing screen shows.
    public static func lapseWarning(_ instructor: Instructor, signedOn: String) throws -> String? {
        try Engine.endorsementLapse(until: instructor.until, untilKind: instructor.untilKind, signedOn: signedOn)
    }

    /// What the instructor is warned of before signing with these fields,
    /// never a block: an A.13 naming an airport of part 91 appendix D,
    /// section 4, where no student, sport or recreational pilot may take
    /// off or land solo (14 CFR 91.131(b)(2)). The engine's
    /// `endorsement_warnings`, the web's lib/endorsements signingWarnings.
    public static func warnings(_ code: String, fields: [String: String]) throws -> [String] {
        try Engine.endorsementWarnings(code: code, fields: fields)
    }

    /// The latest of each kind signed in the app, not voided and its
    /// instructor borne out by the FAA airmen registry; the
    /// record comes newest first (the engine's `endorsements_in_force`,
    /// which answers each code with its index into the record, a pair the
    /// contract leaves untyped).
    public static func inForce(_ signed: [SignedEndorsement]) throws -> [String: SignedEndorsement] {
        let pairs = try Engine.endorsementsInForce(signed: signed.map { .init(code: $0.code, voided: $0.voided, verified: $0.instructorVerified) })
        var out: [String: SignedEndorsement] = [:]
        for pair in pairs {
            guard pair.count == 2, let code = pair[0].value as? String, let at = pair[1].number,
                  signed.indices.contains(Int(at)) else { continue }
            out[code] = signed[Int(at)]
        }
        return out
    }

    /// A solo cross-country's airports in order: "KUGN KRFD KUGN".
    public static func route(_ r: CrossCountryReview) -> String {
        let f = r.flight
        return ([f.departureIdent] + f.stops + [f.destinationIdent]).joined(separator: " ")
    }

    /// Where a solo cross-country put to an instructor stands.
    public static func state(_ r: CrossCountryReview) -> String {
        if let e = r.endorsement { return "Endorsed \(Day.said(e.signedOn))" }
        if r.answeredAt != nil { return "Not endorsed: \(r.declinedNote ?? "")" }
        return "Waiting for your instructor"
    }

    /// One of 61.93(d)'s determinations: the rule and what it asks.
    public typealias Determination = EngineContract.SoloXcDeterminationsAnswerItem

    /// 14 CFR 61.93(d)(1)-(3): what an instructor must determine of a solo
    /// cross-country themselves before endorsing it, the engine's
    /// (`solo_xc_determinations`); (4) and (5), the student's
    /// endorsements, the record answers. Asked once; a refusal is said on
    /// the signing screen, which then signs no cross-country.
    public static let determinations = Result { try Engine.soloXcDeterminations() }

    /// The airports' blanks of a solo cross-country's endorsement, filled
    /// from the flight put to the instructor, as the web app fills them.
    public static func reviewFields(_ r: CrossCountryReview) -> [String: String] {
        let f = r.flight
        return [
            "from": f.departureIdent, "to": f.destinationIdent, "via": f.stops.isEmpty ? "direct" : f.stops.joined(separator: ", "),
            "landings": (f.stops + [f.destinationIdent]).joined(separator: ", "), "mm": r.makeModel, "date": Day.acDay(r.flightOn),
        ]
    }

    /// The ACS codes in what was pasted -- a report's text, a list, codes in
    /// lower case -- each once, in the order given; a sub-element's letter
    /// lower case, as the ACS writes it (K1a). The engine's `acs_codes`.
    public static func acsCodes(in text: String) throws -> [String] {
        try Engine.acsCodes(text: text)
    }
}

/// The FAA's own words for each ACS code (FAA-S-ACS-6C, -8C), the web
/// app's lib/acs.json, kept in the app's bundle.
public struct AcsTable: Decodable, Sendable {
    public struct TaskWords: Decodable, Sendable { public let area: String; public let task: String }
    public let editions: [String]
    public let tasks: [String: TaskWords]
    public let elements: [String: String]

    public static let bundled: AcsTable? = {
        guard let url = Bundle.main.url(forResource: "acs", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AcsTable.self, from: data)
    }()

    /// A code's task and element in the ACS's words; nil for a code this
    /// edition does not have.
    public func words(_ code: String) -> String? {
        guard let task = tasks[code.split(separator: ".").prefix(3).joined(separator: ".")] else { return nil }
        return elements[code].map { "\(task.task): \($0)" } ?? task.task
    }

    public nonisolated init(editions: [String], tasks: [String: TaskWords], elements: [String: String]) {
        self.editions = editions
        self.tasks = tasks
        self.elements = elements
    }
}

/// The airplane form's fields as typed, checked by the engine as the
/// gateway checks them (AircraftRequest's @NotBlank/@Positive, the web
/// app's form) before the round trip.
public struct AircraftForm: Equatable {
    public var tailNumber = ""
    public var typeDesignator = ""
    public var cruiseTasKt = ""
    public var fuelBurnGph = ""
    public var cruisePowerPct = ""
    public var climbTasKt = ""
    public var climbFuelBurnGph = ""
    public var descentIasKt = ""
    public var descentFuelBurnGph = ""
    public var usableFuelGal = ""
    public var equipment = ""
    public var surveillance = ""
    public var colour = ""

    public init() {}

    public init(_ a: OwnAircraftRecord) {
        func s(_ v: Double?) -> String { v.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? "" }
        tailNumber = a.tailNumber; typeDesignator = a.typeDesignator
        cruiseTasKt = s(a.cruiseTasKt); fuelBurnGph = s(a.fuelBurnGph); cruisePowerPct = s(a.cruisePowerPct)
        climbTasKt = s(a.climbTasKt); climbFuelBurnGph = s(a.climbFuelBurnGph); usableFuelGal = s(a.usableFuelGal)
        descentIasKt = s(a.descentIasKt); descentFuelBurnGph = s(a.descentFuelBurnGph)
        equipment = a.equipment ?? ""; surveillance = a.surveillance ?? ""; colour = a.colour ?? ""
    }

    private static func number(_ s: String) -> Double? { Typed.number(s) }

    /// The key of a problem with the form as a whole, said under it: the
    /// engine could not check the fields, so nothing may be saved.
    public static let formKey = "form"

    /// What is wrong, by field, in the web app's words; empty when it may
    /// be saved. The limits are the engine's (`aircraft_problems`), the
    /// gateway's and the web's own; where the engine cannot answer, the
    /// form says so rather than pass unchecked figures.
    public var problems: [String: String] {
        let answer: EngineContract.AircraftProblemsAnswer
        do {
            answer = try Engine.aircraftProblems(
                tailNumber: tailNumber, typeDesignator: typeDesignator, cruiseTasKt: cruiseTasKt, fuelBurnGph: fuelBurnGph,
                cruisePowerPct: cruisePowerPct, climbTasKt: climbTasKt, climbFuelBurnGph: climbFuelBurnGph,
                descentIasKt: descentIasKt, descentFuelBurnGph: descentFuelBurnGph, usableFuelGal: usableFuelGal, equipment: equipment, surveillance: surveillance, colour: colour)
        } catch {
            Log.engine.error("aircraft_problems: \(error.localizedDescription, privacy: .public)")
            return [Self.formKey: Problems.say("The figures could not be checked", error)]
        }
        let byField: [String: String?] = [
            "tailNumber": answer.tailNumber, "typeDesignator": answer.typeDesignator, "cruiseTasKt": answer.cruiseTasKt,
            "fuelBurnGph": answer.fuelBurnGph, "cruisePowerPct": answer.cruisePowerPct, "climbTasKt": answer.climbTasKt,
            "climbFuelBurnGph": answer.climbFuelBurnGph, "descentIasKt": answer.descentIasKt,
            "descentFuelBurnGph": answer.descentFuelBurnGph, "usableFuelGal": answer.usableFuelGal, "equipment": answer.equipment,
            "surveillance": answer.surveillance, "colour": answer.colour,
        ]
        return byField.compactMapValues { $0 }
    }

    /// The request, when there is nothing wrong.
    public var request: AircraftRequest? {
        guard problems.isEmpty, let tas = Self.number(cruiseTasKt), let burn = Self.number(fuelBurnGph) else { return nil }
        func opt(_ s: String) -> Double? { Self.number(s) }
        func words(_ s: String) -> String? { let t = s.trimmingCharacters(in: .whitespaces); return t.isEmpty ? nil : t }
        return AircraftRequest(
            climbFuelBurnGph: opt(climbFuelBurnGph),
            climbTasKt: opt(climbTasKt),
            colour: words(colour),
            cruisePowerPct: opt(cruisePowerPct),
            cruiseTasKt: tas,
            descentFuelBurnGph: opt(descentFuelBurnGph),
            descentIasKt: opt(descentIasKt),
            equipment: words(equipment)?.uppercased(),
            fuelBurnGph: burn,
            surveillance: words(surveillance)?.uppercased(),
            tailNumber: tailNumber.trimmingCharacters(in: .whitespaces).uppercased(),
            typeDesignator: typeDesignator.trimmingCharacters(in: .whitespaces).uppercased(),
            usableFuelGal: opt(usableFuelGal))
    }
}

/// Two-way radio failure under IFR, the parts that are the rule's words
/// (14 CFR 91.185): the route in the rule's order, VFR's words and when to
/// leave the clearance limit, each the engine's (lost_comms), the web's
/// and the planner's own; the altitude on each segment the engine's too
/// (LostCommsSegmentsSections).
public enum LostComms {
    /// The engine's answer with no segments: its words alone; thrown where
    /// it cannot answer, which the page says (LostCommsView).
    public static func words(approachFix: Bool = false, efc: String = "", eta: String = "") throws -> LostCommsAnswer {
        try Engine.lostComms(segments: [], expectedFrom: 0, approachFix: approachFix, efc: efc, eta: eta)
    }

    /// The rule's words as the page opens: 91.185(c)(1)'s routes in the
    /// rule's order (the first that applies), (b)'s VFR words and (c)(2)'s
    /// altitude rule.
    public static let opening = Result { try words() }

    /// 91.185(c)(3): when to leave the clearance limit, in words.
    public static func leaveLimit(approachFix: Bool, efc: String, eta: String) throws -> String {
        try words(approachFix: approachFix, efc: efc, eta: eta).leave
    }
}
