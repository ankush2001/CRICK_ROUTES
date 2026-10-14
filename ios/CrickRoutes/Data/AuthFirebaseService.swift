import Foundation
import os
import Observation
import CRDomain

/// Accounts with cloud sign-in (stream M). Conforms to `AuthService`, so every screen that
/// used `LocalAuthService` works unchanged: the local accounts on this phone are still the
/// source of truth (it wraps a `LocalAuthService`), and a cloud sign-in *links* one of them to
/// a Firebase user (see `CloudLinkPlan`). Nothing on the phone is moved or deleted by linking.
///
/// Only used when `CloudSetup` finds `GoogleService-Info.plist`; the SDK calls are behind
/// `CloudAuthBackend`, so this is tested with a fake.
@Observable
final class FirebaseAuthService: AuthService {
    let local: LocalAuthService
    /// Links between local accounts and cloud users on this phone.
    private(set) var links: [CloudLink]
    /// The cloud user the SDK has signed in, if any.
    private(set) var cloudUser: CloudUser?
    /// A cloud problem to show next to the account (a link that couldn't be saved).
    private(set) var cloudIssue: String?

    @ObservationIgnored private let backend: CloudAuthBackend
    @ObservationIgnored private let linkStore: CloudLinkStore
    /// True while `connect` runs: the account it creates belongs to the cloud user who just
    /// signed in, so that creation mustn't sign the cloud out.
    @ObservationIgnored private var isConnecting = false

    init(local: LocalAuthService, backend: CloudAuthBackend, linkStore: CloudLinkStore = CloudLinkStore()) {
        self.local = local
        self.backend = backend
        self.linkStore = linkStore
        self.links = linkStore.load().filter { link in local.accounts.contains { $0.id == link.accountID } }
        self.cloudUser = backend.currentUser
    }

    // MARK: AuthService (local accounts, as before)

    var provider: AuthProvider { local.provider }
    var unavailableReason: String? { nil }
    var state: AuthState { local.state }
    var currentAccount: Account? { local.currentAccount }
    var accounts: [Account] { local.accounts }
    var legacyProfileOwner: AccountID? { local.legacyProfileOwner }
    var storageIssue: String? { [local.storageIssue, cloudIssue].compactMap { $0 }.first }

    func stateChanges() -> AsyncStream<AuthState> { local.stateChanges() }

    @discardableResult
    func createAccount(_ account: Account, legacyProfileExists: Bool) throws -> AccountBook.Creation {
        // A new local account isn't the cloud user's: the cloud session follows the account.
        signOutOfCloud(unless: nil)
        return try local.createAccount(account, legacyProfileExists: legacyProfileExists)
    }

    /// Switching to someone else on this phone signs the cloud out unless the account being
    /// switched to is the one linked to the signed-in cloud user.
    func signIn(_ id: AccountID) throws {
        try local.signIn(id)
        signOutOfCloud(unless: link(for: id)?.uid)
    }

    func continueAsGuest() { local.continueAsGuest() }

    /// Signs out of the cloud as well. Local data stays on the phone, as before.
    func signOut() {
        signOutOfCloud(unless: nil)
        local.signOut()
    }

    func update(_ account: Account) throws { try local.update(account) }

    /// Removes the account from this phone, and its link. Delete the cloud account first with
    /// `deleteCloudAccount(for:)` (`AccountActions.deleteAccountAndData` does).
    func deleteAccount(_ id: AccountID) throws {
        if let link = link(for: id) { signOutOfCloud(unless: nil, onlyIf: link.uid) }
        try local.deleteAccount(id)
        setLinks(links.filter { $0.accountID != id })
    }

    func profileDirectory(for id: AccountID) -> URL { local.profileDirectory(for: id) }

    // MARK: Cloud

    func link(for id: AccountID) -> CloudLink? { links.first { $0.accountID == id } }

    /// The signed-in account's link, if it has one.
    var currentLink: CloudLink? { currentAccount.flatMap { link(for: $0.id) } }

    /// The signed-in account is linked and its cloud session is active.
    var isCloudConnected: Bool {
        guard let link = currentLink, let user = cloudUser else { return false }
        return link.uid == user.uid
    }

    var phoneSignInEnabled: Bool { CloudSetup.phoneSignInEnabled }

    func signInWithGoogle() async throws -> CloudUser {
        do { return try await backend.signInWithGoogle() } catch { throw Self.logged(error, "Google sign-in") }
    }

    func sendPhoneCode(to phoneNumber: String) async throws -> String {
        guard phoneSignInEnabled else { throw CloudAuthError.providerDisabled }
        // Never log the number itself.
        do { return try await backend.sendPhoneCode(to: phoneNumber) } catch { throw Self.logged(error, "Sending the phone code") }
    }

    func verifyPhoneCode(verificationID: String, code: String) async throws -> CloudUser {
        do {
            return try await backend.verifyPhoneCode(verificationID: verificationID, code: code)
        } catch {
            throw Self.logged(error, "Phone code check")
        }
    }

    /// Maps an SDK error for the user and logs it: the mapped case and the SDK's domain and code
    /// publicly, the SDK's own text privately (it can hold the user's email). A cancel is routine.
    private static func logged(_ error: Error, _ what: String) -> CloudAuthError {
        let mapped = CloudAuthError.map(error)
        if mapped == .cancelled {
            CloudLog.auth.debug("\(what, privacy: .public) cancelled")
        } else {
            CloudLog.auth.error("\(what, privacy: .public) failed: \(String(describing: mapped), privacy: .public) (\(CloudLog.code(error), privacy: .public)) \(String(describing: error), privacy: .private)")
        }
        return mapped
    }

    /// Joins a cloud sign-in to the local accounts (the migration, see `CloudLinkPlan`).
    /// `createAccount` makes a new local account (with its Me profile) when one is needed;
    /// `AccountActions.connectCloud` passes the app's usual account creation.
    @discardableResult
    func connect(_ user: CloudUser, createAccount: (String) throws -> Account) throws -> CloudLinkPlan {
        let plan = CloudLinkPlan.make(user: user, currentAccount: currentAccount?.id, links: links)
        isConnecting = true
        defer { isConnecting = false }
        let accountID: AccountID
        switch plan {
        case .signInExisting(let id):
            try local.signIn(id)
            accountID = id
        case .linkCurrent(let id):
            accountID = id
        case .createAccount(let name):
            accountID = try createAccount(name).id
        }
        // Fill in contact details the account doesn't have yet (they stay on this phone).
        if var account = local.accounts.first(where: { $0.id == accountID }),
           (account.email == nil && user.email != nil) || (account.phone == nil && user.phoneNumber != nil) {
            account.email = account.email ?? user.email
            account.phone = account.phone ?? user.phoneNumber
            try? local.update(account)
        }
        let link = CloudLink(accountID: accountID, uid: user.uid, provider: user.provider,
                             label: user.email ?? user.phoneNumber, linkedAt: link(for: accountID)?.linkedAt ?? Date())
        setLinks(links.filter { $0.accountID != accountID && $0.uid != user.uid } + [link])
        cloudUser = user
        return plan
    }

    /// Deletes the cloud side of an account: its cloud profile in Firestore, then the cloud
    /// sign-in. The cloud user must be signed in on this phone; if not, this throws
    /// `.needsRecentSignIn` and nothing changes. Firebase also wants a *recent* sign-in: the
    /// backend asks for one (Google's sheet) before it deletes anything.
    func deleteCloudAccount(for id: AccountID) async throws {
        guard let link = link(for: id) else { return }
        guard cloudUser?.uid == link.uid else { throw CloudAuthError.needsRecentSignIn }
        do { try await backend.deleteCurrentUser() } catch { throw Self.logged(error, "Deleting the cloud account") }
        cloudUser = nil
        setLinks(links.filter { $0.accountID != id })
    }

    // MARK: Private

    private func signOutOfCloud(unless keepUID: String?, onlyIf uid: String? = nil) {
        guard !isConnecting, let user = cloudUser, user.uid != keepUID else { return }
        if let uid, user.uid != uid { return }
        do {
            try backend.signOut()
        } catch {
            CloudLog.auth.error("Cloud sign-out failed: \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
        }
        cloudUser = nil
    }

    private func setLinks(_ new: [CloudLink]) {
        links = new
        do {
            try linkStore.save(new)
            cloudIssue = nil
        } catch {
            cloudIssue = "The link to your cloud sign-in couldn't be saved. Free up some space, then sign in again."
        }
    }
}
