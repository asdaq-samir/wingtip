import Foundation
import WingtipKit

/// The Keychain's jar (SessionCookies) as WingtipKit's gateway keeps it
/// (Gateway.cookies, named at launch).
nonisolated struct KeychainCookies: CookieVault {
    var jar: HTTPCookieStorage { SessionCookies.jar }
    func keep() { SessionCookies.keep() }
}
