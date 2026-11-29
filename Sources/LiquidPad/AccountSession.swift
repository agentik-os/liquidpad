import AppKit
import WebKit

/// The open-source build has no LiquidPad account: no sign-in, no server, no network.
/// This stand-in keeps the same surface so the rest of the app compiles unchanged;
/// it is always signed out and every feature is unlocked.
final class AccountSession: NSObject {
    static let shared = AccountSession()

    struct Account { let email: String; let firstName: String; let imageUrl: String; let plan: String }

    let account: Account? = nil
    let avatar: NSImage? = nil
    var isSignedIn: Bool { false }
    var isPro: Bool { true }

    var onChange: () -> Void = {}
    var onWillSignOut: ((String) -> Void)?
    var onSignedIn: ((String) -> Void)?

    /// Web apps keep their own logins in the default website data store.
    var webDataStore: WKWebsiteDataStore { .default() }

    func refresh(force: Bool = false) {}
    func presentSignIn() {}
    func signOut() {}
    func showDiagnostic() {}
    func refreshSubscription(completion: @escaping (Bool) -> Void) { completion(true) }
}
