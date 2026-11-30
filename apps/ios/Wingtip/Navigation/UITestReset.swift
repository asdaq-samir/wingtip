import SwiftUI

/// One launch shared by the UI tests (WingtipUITests' LaunchReuse): between
/// tests the app is put back to the start a fresh launch gives, without a
/// new process, which cost 15 to 30 seconds a launch on CI's simulators
/// (runs 46467894153, 46477445518). Two links, taken only under the tests'
/// `-uitest` launch argument, never a pilot's:
///
/// - `wingtipmaps://uitest-reset`: the app's window built again over new
///   screen models (WingtipApp), so the cards, the pages, the sheet's
///   size, the search, the selection, the route and the map with its
///   camera are each what a launch with `-fresh` makes, from the same
///   code. The new window shows a start mark (LaunchedScreen), which the
///   test waits for before it goes on, so no test begins on the last
///   one's screen.
/// - `wingtipmaps://uitest-open?arg=-screen&arg=setup`: what the launch's
///   `-screen` or `-card` argument opened, opened now, and the start mark
///   taken away.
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
    /// (never on a launch, whose test opens nothing by a link).
    private(set) var atStart = true

    /// Whether the link was one of the tests', handled here.
    func take(_ url: URL) -> Bool {
        guard Self.on, url.scheme == "wingtipmaps", let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        // The launch's own, without the screen or card it opened.
        var base: [String] = [], at = 0
        let launched = CommandLine.arguments
        while at < launched.count {
            if ["-screen", "-card"].contains(launched[at]) { at += 2 } else { base.append(launched[at]); at += 1 }
        }
        switch parts.host {
        case "uitest-reset":
            arguments = base
            atStart = true
            generation += 1
        case "uitest-open":
            arguments = base + (parts.queryItems ?? []).filter { $0.name == "arg" }.compactMap(\.value)
            atStart = false
            opens += 1
        default:
            return false
        }
        return true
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
