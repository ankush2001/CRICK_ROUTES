import Foundation
import os
import Observation
import CRDomain

/// V1 accounts: local to this phone, no server, no password. The identity (who's on this phone
/// and who's signed in) is in the Keychain; profiles are in
/// `Application Support/CrickRoutes/Accounts/` (`directory.json` plus one folder per account).
///
/// If the Keychain refuses a write (it shouldn't: the item uses the app's default access
/// group), the identity falls back to a file next to the profiles so sign-in still works, and
/// `storageIssue` says so.
@Observable
final class LocalAuthService: AuthService {
    private(set) var book: AccountBook
    /// A save that failed, in words the user can act on. `nil` when all is well.
    private(set) var storageIssue: String?

    @ObservationIgnored private let vault: IdentityVault
    @ObservationIgnored private let base: URL
    @ObservationIgnored private var continuations: [UUID: AsyncStream<AuthState>.Continuation] = [:]
    @ObservationIgnored private let fm = FileManager.default

    let provider = AuthProvider.local
    let unavailableReason: String? = nil

    var state: AuthState { book.state }
    var currentAccount: Account? { book.current }
    var accounts: [Account] { book.accounts }
    var legacyProfileOwner: AccountID? { book.legacyProfileOwner }

    init(root: URL? = nil, vault: IdentityVault = KeychainIdentityVault()) {
        let base = root ?? AccountStorage.appSupportBase
        self.base = base
        self.vault = vault
        let dir = AccountStorage.accountsDirectory(base: base)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        #if DEBUG
        if AccountDebug.resetAtLaunch {
            try? vault.clear()
            try? fm.removeItem(at: dir)
            try? fm.removeItem(at: dir.appendingPathComponent("identity-fallback.json"))
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        #endif
        let directory = (try? Data(contentsOf: dir.appendingPathComponent("directory.json")))
            .flatMap { try? Self.decoder.decode(AccountDirectory.self, from: $0) }
        let identity = (try? vault.load()) ?? Self.loadFallbackIdentity(dir)
        book = AccountBook.restore(identity: identity, directory: directory)
        AccountStorage.currentAccountID = book.currentID?.rawValue
        #if DEBUG
        AccountDebug.seedIfAsked(self)
        #endif
    }

    // MARK: AuthService

    func stateChanges() -> AsyncStream<AuthState> {
        let (stream, continuation) = AsyncStream<AuthState>.makeStream(bufferingPolicy: .bufferingNewest(8))
        let id = UUID()
        continuations[id] = continuation
        continuation.yield(state)
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.continuations[id] = nil }
        }
        return stream
    }

    @discardableResult
    func createAccount(_ account: Account, legacyProfileExists: Bool) throws -> AccountBook.Creation {
        let creation = try commit { try $0.createAccount(account, legacyProfileExists: legacyProfileExists) }
        try? fm.createDirectory(at: profileDirectory(for: account.id), withIntermediateDirectories: true)
        return creation
    }

    func signIn(_ id: AccountID) throws { try commit { try $0.switchTo(id) } }
    func continueAsGuest() { commit { $0.continueAsGuest() } }
    func signOut() { commit { $0.signOut() } }
    func update(_ account: Account) throws { try commit { try $0.update(account) } }

    func deleteAccount(_ id: AccountID) throws {
        try commit { try $0.remove(id) }
        try? fm.removeItem(at: profileDirectory(for: id))
    }

    func profileDirectory(for id: AccountID) -> URL {
        AccountStorage.directory(for: id.rawValue, base: base)
    }

    // MARK: Persistence

    private var accountsDir: URL { AccountStorage.accountsDirectory(base: base) }

    /// Applies a transition, then saves both halves and tells listeners.
    @discardableResult
    private func commit<T>(_ change: (inout AccountBook) throws -> T) rethrows -> T {
        var next = book
        let result = try change(&next)
        let changed = next.state != book.state
        book = next
        persist()
        AccountStorage.currentAccountID = book.currentID?.rawValue
        if changed { for c in continuations.values { c.yield(state) } }
        return result
    }

    private func persist() {
        var problems: [String] = []
        do {
            try fm.createDirectory(at: accountsDir, withIntermediateDirectories: true)
            try Self.encoder.encode(book.directory).write(to: accountsDir.appendingPathComponent("directory.json"), options: .atomic)
        } catch {
            problems.append("Your account details couldn't be saved (\(error.localizedDescription)). Free up some space and try again.")
        }
        let fallback = accountsDir.appendingPathComponent("identity-fallback.json")
        do {
            try vault.save(book.identity)
            try? fm.removeItem(at: fallback)
        } catch {
            CloudLog.auth.error("Keychain write failed, using a file instead: \(CloudLog.code(error), privacy: .public)")
            if (try? Self.encoder.encode(book.identity).write(to: fallback, options: .atomic)) == nil {
                problems.append("Who's signed in couldn't be saved, so you may be signed out next time you open the app.")
            }
        }
        storageIssue = problems.isEmpty ? nil : problems.joined(separator: " ")
    }

    private static func loadFallbackIdentity(_ dir: URL) -> AccountIdentity? {
        (try? Data(contentsOf: dir.appendingPathComponent("identity-fallback.json")))
            .flatMap { try? decoder.decode(AccountIdentity.self, from: $0) }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
