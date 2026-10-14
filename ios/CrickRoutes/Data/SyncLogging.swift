import Foundation
import os

/// Logging for cloud sign-in, sync and live following (stream M), on `os.Logger`.
///
/// Read it in Console.app, or `log stream --predicate 'subsystem == "app.crickroutes.ios"'`
/// with the phone attached. Categories: `cloud-setup` (local-only vs Firebase), `auth`
/// (sign-in, sign-out, account deletion, the Keychain), `sync` (the outbox, pulls, conflicts, live links)
/// and `follow` (following a live match).
///
/// Privacy rules (docs/FIREBASE.md "Logging"):
/// - Never log a phone number, email, display name, token or Firebase uid, and never a cloud
///   match id (it's the secret part of a follow link). The phone's own match ids are logged
///   `.private` (redacted unless a debugger is attached).
/// - Errors are logged as their domain and code, `.public` (no user data in those), plus the
///   full description `.private`: an SDK error's text can carry the user's email.
/// - Routine progress is `.debug`, which a release build doesn't keep; problems are `.error`
///   (or `.notice` for an expected outcome such as a conflict), which are kept.
enum CloudLog {
    static let subsystem = Bundle.main.bundleIdentifier ?? "app.crickroutes.ios"

    static let setup = Logger(subsystem: subsystem, category: "cloud-setup")
    static let auth = Logger(subsystem: subsystem, category: "auth")
    static let sync = Logger(subsystem: subsystem, category: "sync")
    static let follow = Logger(subsystem: subsystem, category: "follow")

    /// "FIRFirestoreErrorDomain 7": what failed, without anything personal. Safe to log publicly.
    static func code(_ error: Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code)"
    }
}
