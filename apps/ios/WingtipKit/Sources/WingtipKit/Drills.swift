import Foundation

/// Flash-card drills (the web app's lib/drills, kept the same): the
/// tower's light signals (14 CFR 91.125) and the basic VFR weather
/// minimums (91.155), each worded as the regulation words it by the
/// engine (`drill_decks`), gone
/// through by Leitner's boxes -- a card known moves up a box and comes
/// back later, a card missed goes back to the first. Kept on this device.
public enum Drills {
    public enum Light: String, Sendable, Decodable { case green, red, white }

    /// The engine's card (EngineContract.DrillCard) with its lamp's colours
    /// as the app draws them.
    public struct Card: Equatable, Sendable, Identifiable, Decodable {
        public let id: String
        public let prompt: String
        public let answer: String
        public var detail: String?
        public var colours: [Light] = []
        public var flashing = false

        public nonisolated init(id: String, prompt: String, answer: String, detail: String? = nil, colours: [Light] = [], flashing: Bool = false) {
            self.id = id
            self.prompt = prompt
            self.answer = answer
            self.detail = detail
            self.colours = colours
            self.flashing = flashing
        }
    }

    public struct Deck: Sendable, Decodable {
        public let key: String
        public let title: String
        public let source: String
        public let url: URL
        public let cards: [Card]

        public nonisolated init(key: String, title: String, source: String, url: URL, cards: [Card]) {
            self.key = key
            self.title = title
            self.source = source
            self.url = url
            self.cards = cards
        }
    }

    /// Both decks, the engine's (`drill_decks`): 14 CFR 91.125's table and
    /// 91.155(a)'s, worded there once from the rules the airspace column
    /// gives each band. Asked once; a refusal is said where the drills are
    /// listed (PilotGuideView), and each deck is then empty.
    public static let decks = Result {
        try Engine.drillDecks().map { d in
            Deck(key: d.key, title: d.title, source: d.source, url: URL(string: d.url) ?? URL(string: "https://www.ecfr.gov")!,
                 cards: d.cards.map {
                     Card(id: $0.id, prompt: $0.prompt, answer: $0.answer, detail: $0.detail,
                          colours: $0.colours.compactMap(Light.init(rawValue:)), flashing: $0.flashing)
                 })
        }
    }

    private static func deck(_ key: String) -> Deck {
        ((try? decks.get()) ?? []).first { $0.key == key }
            ?? Deck(key: key, title: "", source: "", url: URL(string: "https://www.ecfr.gov")!, cards: [])
    }

    public static var lightGun: Deck { deck("light-gun") }
    public static var vfrMinimums: Deck { deck("vfr-minimums") }

    public static let day: TimeInterval = 86_400

    public struct Standing: Codable, Equatable, Sendable {
        public var box: Int
        public var due: Date

        public nonisolated init(box: Int, due: Date) {
            self.box = box
            self.due = due
        }
    }
    public typealias Progress = [String: Standing]

    /// A card answered: its new box and the days until it comes round
    /// again are the engine's (`drill_next`, Leitner's boxes). Where the
    /// engine cannot answer, the progress is kept as it was, so the card
    /// stays due and comes up again, and the refusal is logged.
    public static func answered(_ progress: Progress, card: String, knew: Bool, now: Date) -> Progress {
        let next: EngineContract.DrillNextAnswer
        do {
            next = try Engine.drillNext(box: progress[card].map { Double($0.box) }, knew: knew)
        } catch {
            Log.engine.error("drill_next: \(error.localizedDescription, privacy: .public)")
            return progress
        }
        var out = progress
        out[card] = Standing(box: Int(next.box), due: now.addingTimeInterval(next.inDays * day))
        return out
    }

    /// The cards due now -- never seen, or past their day -- the lowest
    /// box first, in the deck's order within a box.
    public static func due(_ deck: Deck, _ progress: Progress, now: Date) -> [Card] {
        let at = { (c: Card) in progress[c.id] ?? Standing(box: 0, due: .distantPast) }
        return deck.cards.enumerated()
            .filter { at($0.element).due <= now }
            .sorted { (at($0.element).box, $0.offset) < (at($1.element).box, $1.offset) }
            .map(\.element)
    }

    public static func nextDue(_ deck: Deck, _ progress: Progress, now: Date) -> Date? {
        deck.cards.compactMap { progress[$0.id]?.due }.filter { $0 > now }.min()
    }

    private static func key(_ deck: Deck) -> String { "drill.\(deck.key)" }

    public static func kept(_ deck: Deck) -> Progress {
        UserDefaults.standard.decoded(Progress.self, forKey: key(deck)) ?? [:]
    }

    public static func keep(_ progress: Progress, for deck: Deck) {
        UserDefaults.standard.setEncoded(progress, forKey: key(deck))
    }
}
