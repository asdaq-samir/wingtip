import AppIntents
import SwiftUI
import TipKit
import WingtipKit

/// Wingtip Maps, native: the FAA chart that works like Apple Maps, and
/// the route, checkpoints and nav log for a flight, on the same planner
/// and gateway as the website (docs/NATIVE.md). The web app stays the
/// product until this one passes the plan's gates.
@main
struct WingtipApp: App {
    @State private var session: Session
    @State private var charts = Charts()
    /// The screens' own models (ScreenModels), one each for the app, the
    /// flight (FlightSession) among them.
    @State private var screens: ScreenModels
    /// iOS's hand-over of the chart downloads finished in the background.
    /// The UI tests' reset of the window (UITestReset), taken only under
    /// their `-uitest` launch argument.
    @State private var reset = UITestReset()
    @UIApplicationDelegateAdaptor(OfflineAppDelegate.self) private var offlineDelegate

    init() {
        // The gateway's session in the Keychain (SessionCookies), named
        // before anything asks a server (WingtipKit's Gateway.cookies).
        Gateway.cookies = KeychainCookies()
        // The UI tests' recorded answers, under their launch argument only.
        RecordedAnswers.installIfAsked()
        // What VoiceOver says of a live alert (WingtipKit's Announce).
        Announce.announcer = VoiceOverAnnouncer()
        // The routes planned kept in the pilot's records (PlanHistory).
        PlanHistory.keeper = RecordsPlanKeeper()
        // The saved flights handed to the widgets (WidgetFeed).
        SavedFlightsModel.widgets = WidgetFeed.shared
        // Apple's own measurements of this app on this phone -- launch,
        // hangs, battery, crashes -- subscribed to from the first moment
        // (Metrics), so the figures the owner steers speed by come from
        // real flights rather than a simulator.
        Metrics.shared.start()
        let screens = ScreenModels()
        _screens = State(initialValue: screens)
        // The intents' share of them, by App Intents' own dependencies.
        AppDependencyManager.shared.add(dependency: screens.briefAsk)
        AppDependencyManager.shared.add(dependency: screens.autoLogbook)
        // Signing out forgets the flight's own records too (Session.signOut).
        let session = Session()
        session.flight = screens.flight
        _session = State(initialValue: session)
        // TipKit's one tip, the FPL toggle's after the first route
        // (FplTip); none under the UI tests' and pictures' launch
        // arguments, where it would cover what they look at.
        if CommandLine.arguments.contains(where: { ["-screen", "-layout", "-fresh", "-card"].contains($0) }) {
            Tips.hideAllTipsForTesting()
        }
        try? Tips.configure()
        // The UI tests' still screen (UITestMotion): UIKit's animations off,
        // the sheets' and pushes' among them.
        if UITestMotion.off { UIView.setAnimationsEnabled(false) }
        HitProbe.start() // TEMPORARY CI diagnostic
    }

    var body: some Scene {
        let flight = screens.flight
        // The app's window, and on an iPad as many as the pilot opens (File
        // > New Window, Stage Manager, an external display), each its own
        // map and cards over the one flight (MainWindow).
        WindowGroup {
            Group {
                if reset.down {
                    // A UI test's reset (UITestReset): the window taken down
                    // first, then, once UIKit has put its sheet away, built
                    // again over new screen models, as a fresh launch builds
                    // it (built at once, the old sheet's search stayed up
                    // over the next card).
                    WhenSheetsAreGone {
                        screens = ScreenModels()
                        session.flight = screens.flight
                        reset.up()
                    }
                } else {
                    MainWindow(session: session, charts: charts, screens: screens)
                        // One window per set of models: new models (a UI
                        // test's reset) build it again whole, its navigator
                        // and its sheet's measures with them, never the old
                        // window's state over the new models' environment.
                        .id(screens.id)
                        // A function, not a closure: a closure written here is
                        // the main actor's, and SwiftUI calls a transaction's
                        // off it while a material animates, which trapped on
                        // the actor check (run 46467894153, SheetPageToggleTests' drag).
                        .transaction(UITestMotion.still)
                }
            }
            .environment(\.uiTestReset, reset)
        }
        .commands { WingtipCommands() }
        .backgroundTask(.appRefresh(WeatherWatch.taskId)) { [watch = flight.weatherWatch] in
            await watch.look()
            await WeatherWatch.schedule()
        }
        // A chart in a window of its own beside the map (PictureWindow),
        // opened from the plate viewer or a chart's row on an iPad. Links,
        // files and Siri go to the app's own window, never to a chart's.
        WindowGroup("Chart", id: PictureRequest.window, for: PictureRequest.self) { $request in
            if let request {
                PictureWindow(request: request)
                    .modifier(AppModels(session: session, charts: charts, nav: Navigator(), screens: screens))
            }
        }
        .handlesExternalEvents(matching: [])
        // A document of the library, or the pilot's own, in a window of its
        // own beside the map (DocumentWindow), as a chart's is; its links
        // go to the app's own window too.
        WindowGroup("Document", id: DocPlace.window, for: DocPlace.self) { $place in
            if let place {
                DocumentWindow(place: place)
                    .modifier(AppModels(session: session, charts: charts, nav: Navigator(), screens: screens))
            }
        }
        .handlesExternalEvents(matching: [])
    }
}

/// No motion under the UI tests (`-uitest-no-motion`, which their launch
/// helper passes unless a test is about motion): every animation, UIKit's
/// and SwiftUI's, ends at once, so a test waits on the screen's state and
/// not on a spring. Never set for a pilot: the argument is the tests'
/// alone, and without it nothing here changes a transaction.
nonisolated enum UITestMotion {
    static let off = CommandLine.arguments.contains("-uitest-no-motion")

    /// SwiftUI's animations in this transaction dropped, when off; called
    /// on whatever thread SwiftUI updates the transaction.
    static func still(_ transaction: inout Transaction) {
        guard off else { return }
        transaction.disablesAnimations = true
        transaction.animation = nil
    }
}
