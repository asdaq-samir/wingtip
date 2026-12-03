import SwiftUI

/// One launch shared by the UI tests (WingtipUITests' LaunchReuse): between
/// tests the app is put back to the start a fresh launch gives, without a
/// new process, which cost 15 to 30 seconds a launch on CI's simulators
/// (runs 46467894153, 46477445518). The test asks by a line written to a
/// command file the app watches (`-uitest-commands <file>`, with the
/// tests' `-uitest`; never a pilot's launch): a link opened by
/// XCUIApplication.open took 7 to 10 s each (run 46494668460), a file's
/// line is read at once.
///
/// - `reset`: the app's window built again over new screen models
///   (WingtipApp), so the cards, the pages, the sheet's size, the search,
///   the selection, the route and the map with its camera are each what a
///   launch with `-fresh` makes, from the same code. The new window shows
///   a start mark (LaunchedScreen), which the test waits for before it
///   goes on, so no test begins on the last one's screen.
/// - `open -screen setup` (or `-card +map`): what the launch's `-screen`
///   or `-card` argument opened, opened now, and the start mark taken away.
/// - `exit`: the app ends itself, between tests (WingtipUITests'
///   Launch.end), in place of XCTest's terminate.
///
/// What a launch argument sets in UserDefaults (`-layout`, `-look`, the
/// text size) is the process's and is not changed here: the tests' helper
/// launches again when those differ. One for the app, owned by WingtipApp
/// and handed down in the environment (`uiTestReset`).
@MainActor
@Observable
final class UITestReset {
    nonisolated static let on = CommandLine.arguments.contains("-uitest")

    /// The resets so far: the window's build and its start mark's number.
    private(set) var generation = 0
    /// The opens so far: LaunchedScreen opens the arguments' screen on each.
    private(set) var opens = 0
    /// The `-screen` and `-card` arguments the root opens: the launch's,
    /// then the last reset's or open's.
    private(set) var arguments = CommandLine.arguments
    /// Whether the start mark shows: from a reset until the next open
    /// (never on a launch, whose test opens nothing by a command).
    private(set) var atStart = true

    /// Whether the window is down for a reset (WingtipApp), until `up`.
    private(set) var down = false

    /// The window built again after a reset.
    func up() { down = false }

    /// The command file's watch and how much of it has been read.
    @ObservationIgnored private var watch: (any DispatchSourceFileSystemObject)?
    @ObservationIgnored private var read: UInt64 = 0

    init() {
        let launched = CommandLine.arguments
        guard Self.on, let at = launched.firstIndex(of: "-uitest-commands"), at + 1 < launched.count else { return }
        let path = launched[at + 1]
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend], queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.readCommands(path) } }
        source.setCancelHandler { close(fd) }
        source.resume()
        watch = source
        readCommands(path)
    }

    /// The lines written since the last read, each run.
    private func readCommands(_ path: String) {
        guard let file = FileHandle(forReadingAtPath: path) else { return }
        defer { try? file.close() }
        try? file.seek(toOffset: read)
        guard let data = try? file.readToEnd(), let end = data.lastIndex(of: UInt8(ascii: "\n")) else { return }
        read += UInt64(end + 1)
        for line in String(decoding: data[...end], as: UTF8.self).split(separator: "\n") {
            run(line.split(separator: " ").map(String.init))
        }
    }

    /// A test's command: `reset`, or `open` and the arguments to open.
    private func run(_ words: [String]) {
        // The launch's own arguments, without the screen or card it opened.
        var base: [String] = [], at = 0
        let launched = CommandLine.arguments
        while at < launched.count {
            if ["-screen", "-card"].contains(launched[at]) { at += 2 } else { base.append(launched[at]); at += 1 }
        }
        switch words.first {
        case "reset":
            arguments = base
            atStart = true
            generation += 1
            down = true
        case "open":
            arguments = base + words.dropFirst()
            atStart = false
            opens += 1
        case "exit":
            // The test's app ended by itself (WingtipUITests' Launch.end),
            // not by XCTest's terminate, which xcodebuild carries out and
            // which ran past XCTest's 60 s while the simulator was busy.
            exit(0)
        default:
            break
        }
    }
}

extension EnvironmentValues {
    /// The UI tests' reset (UITestReset): WingtipApp's, none in a preview.
    @Entry var uiTestReset: UITestReset?
}

/// The screen or card a launch names (`-screen airport`, for CI's pictures
/// and the UI tests; `-card @KOSH`, `-card +map`, a card as a scene keeps
/// it, for CardRuleTests), opened again on each of a UI test's opens in
/// the launch it shares, with the start mark: an element the tests find
/// by its identifier (`uitest-start-<generation>`), up while the window
/// is at its start and none of its cards is open. Nothing is drawn, and
/// nothing at all without `-uitest`.
struct LaunchedScreen: ViewModifier {
    let screen: (Screen) -> Void
    @Environment(\.uiTestReset) private var reset
    @Environment(Navigator.self) private var nav

    func body(content: Content) -> some View {
        content
            .onChange(of: reset?.opens) {
                if let reset { _ = Self.open(reset.arguments, screen: screen, card: { nav.open($0) }) }
            }
            .overlay(alignment: .topLeading) {
                if UITestReset.on, let reset, reset.generation > 0, reset.atStart, nav.stored.isEmpty {
                    Color.clear.frame(width: 1, height: 1)
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: "start"))
                        .accessibilityIdentifier("uitest-start-\(reset.generation)")
                        .allowsHitTesting(false)
                }
            }
    }

    /// The screen or card the arguments name opened; whether there was one.
    static func open(_ arguments: [String], screen: (Screen) -> Void, card: (SheetPage) -> Void) -> Bool {
        func value(_ flag: String) -> String? {
            guard let at = arguments.lastIndex(of: flag), at + 1 < arguments.count else { return nil }
            return arguments[at + 1]
        }
        if let named = value("-screen").flatMap(Screen.init(rawValue:)) {
            screen(named)
        } else if let page = value("-card").flatMap(SheetPage.init(stored:)) {
            card(page)
        } else {
            return false
        }
        return true
    }
}

/// An empty view that calls `then` once no sheet is up over its window:
/// the old window's sheet put away by UIKit before a reset's new window
/// is built (WingtipApp), looked at every 50 ms for at most 5 s.
struct WhenSheetsAreGone: UIViewRepresentable {
    let then: @MainActor () -> Void

    func makeUIView(context: Context) -> Probe { Probe(then: then) }
    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        private let then: @MainActor () -> Void
        private var looking = false

        init(then: @escaping @MainActor () -> Void) {
            self.then = then
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !looking else { return }
            looking = true
            look(tries: 100)
        }

        private func look(tries: Int) {
            guard tries > 0, window?.rootViewController?.presentedViewController != nil else {
                // On the main queue's next turn, never inside the view update
                // that moved this view to its window: the new models and the
                // window's rebuild then land in one update together.
                DispatchQueue.main.async { MainActor.assumeIsolated { self.then() } }
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                MainActor.assumeIsolated { self.look(tries: tries - 1) }
            }
        }
    }
}
