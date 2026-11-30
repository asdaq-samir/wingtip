import Foundation

/// Where the gateway's session cookies are kept between launches: on the
/// phone the Keychain (the app's SessionCookies, which the widgets read
/// too, through Valet), in a test this process's own jar.
public nonisolated protocol CookieVault: Sendable {
    /// The jar every call to the gateway reads and writes.
    var jar: HTTPCookieStorage { get }
    /// The jar's cookies written where the next launch reads them.
    func keep()
}

/// The jar of this process alone, kept nowhere: a test's, and the app's
/// until it names its own at launch.
public nonisolated struct ProcessCookies: CookieVault {
    public init() {}
    /// A jar of its own, kept by Foundation for this process.
    public var jar: HTTPCookieStorage { HTTPCookieStorage.sharedCookieStorage(forGroupContainerIdentifier: "wingtipkit.process") }
    public func keep() {}
}

public extension Gateway {
    /// The app's vault, named once at launch (WingtipApp) before any call
    /// is made, so the sessions are made over its jar.
    nonisolated(unsafe) static var cookies: any CookieVault = ProcessCookies()
}
