import Foundation
import CRDomain

/// Accounts on this phone (docs/SOCIAL.md, stream I). The state machine and its rules live in
/// `CRDomain.AccountBook`; implementations add storage and, later, a real identity provider.
///
/// V1 ships `LocalAuthService` (local accounts, no server). With `GoogleService-Info.plist` in
/// the app, `FirebaseAuthService` wraps it and adds Google sign-in (stream M, see `CloudSetup`). `AppleAuthService` is a stub behind
/// the same protocol: Sign in with Apple needs a paid Apple Developer account, which the free
/// team this app is built with doesn't have.
@MainActor
protocol AuthService: AnyObject {
    var provider: AuthProvider { get }
    /// `nil` when the provider works in this build; otherwise why not, in words the user sees.
    var unavailableReason: String? { get }

    var state: AuthState { get }
    var currentAccount: Account? { get }
    /// Every account on this phone, oldest first (the account switcher).
    var accounts: [Account] { get }
    /// The account the pre-accounts Me profile moved into, if it has.
    var legacyProfileOwner: AccountID? { get }
    /// A save that failed, in words the user can act on. `nil` when all is well.
    var storageIssue: String? { get }

    /// The current state, then every change.
    func stateChanges() -> AsyncStream<AuthState>

    /// Creates an account and signs into it. `legacyProfileExists` feeds the one-time move of
    /// the existing Me profile (see `AccountBook.createAccount`).
    @discardableResult
    func createAccount(_ account: Account, legacyProfileExists: Bool) throws -> AccountBook.Creation
    /// Signs into an account already on this phone (switching people).
    func signIn(_ id: AccountID) throws
    /// Skips onboarding; the app works fully without an account.
    func continueAsGuest()
    /// Signs out to guest. Local data stays: it belongs to this phone.
    func signOut()
    func update(_ account: Account) throws
    /// Removes the account and its profile folder. Deleting sessions and matches is the
    /// caller's job (see `AccountActions.deleteAccountAndData`).
    func deleteAccount(_ id: AccountID) throws
    /// Where an account's own files (its Me profile) live.
    func profileDirectory(for id: AccountID) -> URL
}

extension AuthService {
    var isAvailable: Bool { unavailableReason == nil }
}

/// Where account files live, and the signed-in id for code that builds stores without the
/// environment (e.g. `MeProfileStore()` in the new-analysis flow).
enum AccountStorage {
    /// `Application Support/CrickRoutes` (a test launch's sandbox folder instead, see
    /// `DataLocation`), shared with the session and profile stores.
    static var appSupportBase: URL { DataLocation.folder }

    static func accountsDirectory(base: URL = appSupportBase) -> URL {
        base.appendingPathComponent("Accounts", isDirectory: true)
    }

    static func directory(for id: String, base: URL = appSupportBase) -> URL {
        accountsDirectory(base: base).appendingPathComponent(id, isDirectory: true)
    }

    /// Kept in step by `LocalAuthService`.
    static var currentAccountID: String?
}

/// Sign in with Apple, not enabled: the capability needs a paid Apple Developer account.
/// When there is one, this signs in with `ASAuthorizationAppleIDProvider`, and a server
/// verifies the identity token; the rest of the app already talks to `AuthService`.
final class AppleAuthService: AuthService {
    static let unavailableMessage = "Sign in with Apple — needs a paid Apple Developer account"

    let provider = AuthProvider.apple
    let unavailableReason: String? = AppleAuthService.unavailableMessage
    let state = AuthState.signedOut
    var currentAccount: Account? { nil }
    var accounts: [Account] { [] }
    var legacyProfileOwner: AccountID? { nil }
    var storageIssue: String? { nil }

    func stateChanges() -> AsyncStream<AuthState> {
        AsyncStream { $0.yield(.signedOut); $0.finish() }
    }

    func createAccount(_ account: Account, legacyProfileExists: Bool) throws -> AccountBook.Creation {
        throw AuthError.unavailable(Self.unavailableMessage)
    }
    func signIn(_ id: AccountID) throws { throw AuthError.unavailable(Self.unavailableMessage) }
    func continueAsGuest() {}
    func signOut() {}
    func update(_ account: Account) throws { throw AuthError.unavailable(Self.unavailableMessage) }
    func deleteAccount(_ id: AccountID) throws { throw AuthError.unavailable(Self.unavailableMessage) }
    func profileDirectory(for id: AccountID) -> URL { AccountStorage.directory(for: id.rawValue) }
}
