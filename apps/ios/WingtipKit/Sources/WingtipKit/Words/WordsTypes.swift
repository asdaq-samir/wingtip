import Foundation

/// The briefing and the Go / No-Go in a few plain sentences, each
/// resting on figures the pilot can read raw. The figures are always the
/// engine's or the planner's; the words are Apple's models' (on the
/// phone, or Apple's Private Cloud Compute; AppleModels). A sentence
/// cites the figures it rests on by their ids, and a sentence citing an
/// id it was not given is dropped: the model can cite wrongly, and a
/// sentence resting on nothing is not shown. The model is never asked
/// for a figure, and the screen's own figures are never touched: the
/// words are an addition above them.

/// One figure a sentence can rest on: its id ("metar:KMSN", "taf:KMSN",
/// "hazard:0", "finding:fuel"), the chip's label and the raw text the
/// chip opens.
public nonisolated struct WordsSource: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var text: String

    public init(id: String, label: String, text: String) {
        self.id = id
        self.label = label
        self.text = text
    }
}

/// One sentence and the ids of the figures it rests on.
public nonisolated struct WordsSentence: Codable, Hashable, Sendable {
    public var sources: [String]
    public var text: String

    public init(sources: [String], text: String) {
        self.sources = sources
        self.text = text
    }
}

/// The words as the screens show them: the sentences, the most important
/// first; the sources they cite, in the order given; which model wrote
/// them; and, with no sentences, why not, in words.
public nonisolated struct Words: Codable, Hashable, Sendable {
    public var model: String
    public var sentences: [WordsSentence]
    public var sources: [WordsSource]
    public var unavailable: String?

    public init(model: String, sentences: [WordsSentence], sources: [WordsSource], unavailable: String? = nil) {
        self.model = model
        self.sentences = sentences
        self.sources = sources
        self.unavailable = unavailable
    }
}

nonisolated extension Words {
    /// No words, and why.
    public static func none(_ model: String, _ why: String) -> Words {
        Words(model: model, sentences: [], sources: [], unavailable: why)
    }

    /// The sentences every one of whose cited ids is a figure given, the
    /// first `most` of them, and the figures they cite in the order
    /// given; the rest dropped. A sentence citing nothing rests on nothing
    /// and goes too, as does one citing an id not given, however plausible
    /// it reads: the model can cite wrongly, and a sentence whose chip
    /// would open nothing is not shown.
    public static func checked(_ sentences: [WordsSentence], sources: [WordsSource], model: String, most: Int = 10) -> Words {
        let given = Set(sources.map(\.id))
        var kept: [WordsSentence] = []
        for sentence in sentences {
            let text = sentence.text.trimmingCharacters(in: .whitespacesAndNewlines)
            var ids: [String] = []
            for id in sentence.sources.map({ $0.trimmingCharacters(in: .whitespaces) }) where !id.isEmpty && !ids.contains(id) { ids.append(id) }
            if !text.isEmpty, !ids.isEmpty, ids.allSatisfy(given.contains) {
                kept.append(WordsSentence(sources: ids, text: text))
            } else {
                Log.words.info("dropped a sentence citing \(ids.joined(separator: ","), privacy: .public)")
            }
        }
        kept = Array(kept.prefix(most))
        let cited = Set(kept.flatMap(\.sources))
        return Words(model: model, sentences: kept, sources: sources.filter { cited.contains($0.id) }, unavailable: nil)
    }

    /// A cited figure by its id, for a chip.
    public func source(_ id: String) -> WordsSource? { sources.first { $0.id == id } }
}

/// Which words, and so which instructions the model is given: besides
/// the briefing's, a logbook entry's remark (RemarkDraft) and why the
/// plan flies its altitude (AltitudeWhy).
public nonisolated enum WordsKind: String, Sendable {
    case notams, weather, risk, debrief, changes, remark, altitude
}

/// What the words are asked for: their kind and the figures the phone
/// assembled for them (WordsFigures).
public nonisolated struct WordsAsk: Sendable {
    public let kind: WordsKind
    public let figures: [WordsSource]

    public init(kind: WordsKind, figures: [WordsSource]) {
        self.kind = kind
        self.figures = figures
    }
}

/// Where the words came from, for the caption over them: the pilot
/// should know which model wrote what they read.
public nonisolated enum WordsOrigin: Equatable, Sendable {
    case device, cloud, none

    public var caption: String {
        switch self {
        case .device: "On this iPhone"
        case .cloud: "Apple's Private Cloud Compute"
        case .none: "No words"
        }
    }

    /// Apple's words by the model that wrote them (ModelPlace).
    public static func apple(_ words: Words) -> WordsOrigin { ModelPlace.of(model: words.model) == .cloud ? .cloud : .device }
}

/// Words with where they came from.
public nonisolated struct SaidWords: Equatable, Sendable {
    public let words: Words
    public let origin: WordsOrigin

    public init(words: Words, origin: WordsOrigin) {
        self.words = words
        self.origin = origin
    }
}

/// A source of words: the device, or a fake in a test.
public nonisolated protocol WordsProvider: Sendable {
    func words(_ ask: WordsAsk) async throws -> Words
}

/// Why a provider gave no words, in words a pilot reads.
public nonisolated struct WordsUnavailable: Error, LocalizedError, Equatable {
    public let why: String
    public var errorDescription: String? { why }

    public init(why: String) {
        self.why = why
    }
}

/// Where Apple's model ran (AppleModels).
public nonisolated enum ModelPlace: String, Equatable, Sendable {
    case device, cloud

    /// The model's name on the words it writes (Words.model).
    public var model: String { self == .device ? "apple-on-device" : "apple-pcc" }

    public static func of(model: String) -> ModelPlace { model == ModelPlace.cloud.model ? .cloud : .device }
}

nonisolated extension Log {
    /// The words: a provider that failed, a sentence dropped.
    public static let words = Logger(subsystem: subsystem, category: "words")
}
