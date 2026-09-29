import Foundation

// Accounts on this phone (docs/SOCIAL.md, stream I).
//
// V1 accounts are local: nothing is verified by a server. The model is split the way the app
// stores it: the *identity* (which accounts exist on this phone and who is signed in) lives in
// the Keychain, the *profile* (name, optional contact details) in Application Support. The
// rules for combining them, the sign-in state machine, the one-time move of an existing Me
// profile into the first account, and what "Delete account and data" removes all live here so
// they're tested without a simulator.

/// Stable account identifier, e.g. `acc_3f9c2a71d0e84b5c`. Stamped on sessions and matches the
/// account creates so a future server can sync ownership.
public struct AccountID: RawRepresentable, Hashable, Codable, Sendable, Comparable, CustomStringConvertible, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    public var description: String { rawValue }
    public static func < (a: AccountID, b: AccountID) -> Bool { a.rawValue < b.rawValue }

    public static func generate() -> AccountID {
        AccountID("acc_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16).lowercased())
    }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

/// Who vouches for the account. Only `.local` works in V1; `.apple` needs a paid Apple
/// Developer account (Sign in with Apple isn't available to the free team).
public enum AuthProvider: String, Codable, Sendable {
    case local, apple
}

/// A person using the app on this phone.
public struct Account: Codable, Equatable, Identifiable, Sendable {
    public var id: AccountID
    public var displayName: String
    /// Optional, never required. Stays on this phone.
    public var email: String?
    /// Optional, never required. Stays on this phone.
    public var phone: String?
    public var createdAt: Date
    public var provider: AuthProvider
    /// Index into the app's avatar palette (`Account.paletteSize` colours).
    public var colorIndex: Int

    public static let paletteSize = 6

    public init(id: AccountID = .generate(), displayName: String, email: String? = nil, phone: String? = nil,
                createdAt: Date = Date(), provider: AuthProvider = .local, colorIndex: Int? = nil) {
        self.id = id
        self.displayName = Account.cleanName(displayName)
        self.email = Account.cleanContact(email)
        self.phone = Account.cleanContact(phone)
        self.createdAt = createdAt
        self.provider = provider
        self.colorIndex = colorIndex ?? Account.colorIndex(for: id)
    }

    /// Up to two initials from the display name, e.g. "Sam Carter" → "SC". "?" if there's no name.
    public var initials: String {
        let letters = displayName.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }

    /// A stable colour for an id (the same account always gets the same colour).
    public static func colorIndex(for id: AccountID) -> Int {
        id.rawValue.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % paletteSize
    }

    /// Trims the name and collapses runs of spaces.
    public static func cleanName(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Blank contact details mean "not given".
    public static func cleanContact(_ value: String?) -> String? {
        guard let t = value?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    enum CodingKeys: String, CodingKey {
        case id, displayName, email, phone, createdAt, provider, colorIndex
    }

    /// Tolerant decoding: an account file written by an older build keeps opening.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(AccountID.self, forKey: .id)
        displayName = Account.cleanName(try c.decodeIfPresent(String.self, forKey: .displayName) ?? "")
        email = Account.cleanContact(try c.decodeIfPresent(String.self, forKey: .email))
        phone = Account.cleanContact(try c.decodeIfPresent(String.self, forKey: .phone))
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(timeIntervalSince1970: 0)
        provider = try c.decodeIfPresent(AuthProvider.self, forKey: .provider) ?? .local
        let index = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? Account.colorIndex(for: id)
        colorIndex = (0..<Account.paletteSize).contains(index) ? index : Account.colorIndex(for: id)
    }
}

/// Whether someone is signed in.
public enum AuthState: Equatable, Sendable {
    /// First launch: nobody has chosen yet, so onboarding shows.
    case signedOut
    /// Using the app without an account (skipped onboarding or signed out). Everything works.
    case guest
    case signedIn(Account)

    public var account: Account? {
        if case .signedIn(let a) = self { return a }
        return nil
    }
}

public enum AuthError: Error, Equatable, Sendable {
    case emptyName
    case unknownAccount(AccountID)
    /// The provider can't be used in this build, with the reason shown to the user.
    case unavailable(String)
}

// MARK: Stored halves

/// The Keychain half: which accounts exist on this phone and who is signed in.
public struct AccountIdentity: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var id: AccountID
        public var provider: AuthProvider
        public init(id: AccountID, provider: AuthProvider) {
            self.id = id
            self.provider = provider
        }
    }

    public var currentID: AccountID?
    public var entries: [Entry]

    public init(currentID: AccountID? = nil, entries: [Entry] = []) {
        self.currentID = currentID
        self.entries = entries
    }
}

/// The Application Support half: account profiles and one-time flags.
public struct AccountDirectory: Codable, Equatable, Sendable {
    public var accounts: [Account]
    /// Onboarding was finished or skipped. Onboarding shows on first launch only.
    public var onboardingCompleted: Bool
    /// The account the pre-accounts Me profile moved into, once it has (see `AccountBook.createAccount`).
    public var legacyProfileOwner: AccountID?

    public init(accounts: [Account] = [], onboardingCompleted: Bool = false, legacyProfileOwner: AccountID? = nil) {
        self.accounts = accounts
        self.onboardingCompleted = onboardingCompleted
        self.legacyProfileOwner = legacyProfileOwner
    }

    enum CodingKeys: String, CodingKey { case accounts, onboardingCompleted, legacyProfileOwner }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accounts = try c.decodeIfPresent([Account].self, forKey: .accounts) ?? []
        onboardingCompleted = try c.decodeIfPresent(Bool.self, forKey: .onboardingCompleted) ?? false
        legacyProfileOwner = try c.decodeIfPresent(AccountID.self, forKey: .legacyProfileOwner)
    }
}

// MARK: State machine

/// Every account on this phone plus who's signed in: the sign-in state machine.
///
/// ```
/// signedOut ──continueAsGuest──▶ guest
///     │                            │  ▲
///     └──createAccount──▶ signedIn ◀┘  │ signOut / delete current
///                          │  ▲  └─────┘
///                          └──┘ switchTo (another account on this phone)
/// ```
public struct AccountBook: Equatable, Sendable {
    public private(set) var accounts: [Account]
    public private(set) var currentID: AccountID?
    public private(set) var onboardingCompleted: Bool
    public private(set) var legacyProfileOwner: AccountID?

    public init(accounts: [Account] = [], currentID: AccountID? = nil, onboardingCompleted: Bool = false,
                legacyProfileOwner: AccountID? = nil) {
        self.accounts = accounts
        self.currentID = currentID.flatMap { id in accounts.contains { $0.id == id } ? id : nil }
        self.onboardingCompleted = onboardingCompleted || !accounts.isEmpty
        self.legacyProfileOwner = legacyProfileOwner
    }

    public var state: AuthState {
        if let current { return .signedIn(current) }
        return onboardingCompleted ? .guest : .signedOut
    }

    public var current: Account? { currentID.flatMap(account) }

    public func account(_ id: AccountID) -> Account? { accounts.first { $0.id == id } }

    /// Accounts other than the signed-in one (the switcher list), oldest first.
    public var others: [Account] { accounts.filter { $0.id != currentID } }

    /// Onboarding shows only while nobody has chosen yet.
    public var needsOnboarding: Bool { state == .signedOut }

    // MARK: Transitions

    /// Creates an account and signs into it. The first account created while a pre-accounts Me
    /// profile exists takes that profile over (`Creation.movesLegacyProfile`); it happens once.
    @discardableResult
    public mutating func createAccount(_ account: Account, legacyProfileExists: Bool = false) throws -> Creation {
        guard !account.displayName.isEmpty else { throw AuthError.emptyName }
        let moves = AccountBook.shouldMoveLegacyProfile(legacyProfileExists: legacyProfileExists,
                                                        alreadyMovedTo: legacyProfileOwner)
        if let i = accounts.firstIndex(where: { $0.id == account.id }) { accounts[i] = account } else { accounts.append(account) }
        currentID = account.id
        onboardingCompleted = true
        if moves { legacyProfileOwner = account.id }
        return Creation(account: account, movesLegacyProfile: moves)
    }

    public struct Creation: Equatable, Sendable {
        public var account: Account
        /// Move the existing Me profile into this account now.
        public var movesLegacyProfile: Bool
    }

    /// The migration rule: an existing Me profile moves into the first account signed into
    /// after the update, and only once. Later accounts start with a blank profile.
    public static func shouldMoveLegacyProfile(legacyProfileExists: Bool, alreadyMovedTo owner: AccountID?) -> Bool {
        legacyProfileExists && owner == nil
    }

    /// Skips onboarding. Only meaningful from `signedOut`; a signed-in account stays signed in.
    public mutating func continueAsGuest() {
        onboardingCompleted = true
    }

    /// Signs out to guest. The account stays on this phone so it can be picked again, and
    /// nothing it created is deleted.
    public mutating func signOut() {
        currentID = nil
        onboardingCompleted = true
    }

    /// Signs into another account on this phone (the switcher). No password in V1: local
    /// accounts separate people sharing a phone; they don't protect data from each other.
    public mutating func switchTo(_ id: AccountID) throws {
        guard account(id) != nil else { throw AuthError.unknownAccount(id) }
        currentID = id
        onboardingCompleted = true
    }

    /// Updates an account's profile fields. The id and creation date can't change.
    public mutating func update(_ account: Account) throws {
        guard let i = accounts.firstIndex(where: { $0.id == account.id }) else { throw AuthError.unknownAccount(account.id) }
        guard !account.displayName.isEmpty else { throw AuthError.emptyName }
        var updated = account
        updated.createdAt = accounts[i].createdAt
        updated.provider = accounts[i].provider
        accounts[i] = updated
    }

    /// Removes an account from this phone. Deleting the signed-in account leaves a guest.
    public mutating func remove(_ id: AccountID) throws {
        guard account(id) != nil else { throw AuthError.unknownAccount(id) }
        accounts.removeAll { $0.id == id }
        if currentID == id { currentID = nil }
        onboardingCompleted = true
    }

    // MARK: Persistence

    public var identity: AccountIdentity {
        AccountIdentity(currentID: currentID, entries: accounts.map { .init(id: $0.id, provider: $0.provider) })
    }

    public var directory: AccountDirectory {
        AccountDirectory(accounts: accounts, onboardingCompleted: onboardingCompleted, legacyProfileOwner: legacyProfileOwner)
    }

    /// Rebuilds the book from its two stored halves, which can disagree:
    /// - **Keychain entry without a profile** (the app was deleted and reinstalled; the Keychain
    ///   outlives the app): dropped. A fresh install starts at onboarding.
    /// - **Profile without a Keychain entry** (a backup restored to another phone; identity is
    ///   device-only): kept in the switcher but not signed in.
    /// - The signed-in account must be one that's kept; otherwise the phone is on guest.
    public static func restore(identity: AccountIdentity?, directory: AccountDirectory?) -> AccountBook {
        guard let directory else { return AccountBook() }
        let current = identity?.currentID.flatMap { id in
            identity?.entries.contains { $0.id == id } == true ? id : nil
        }
        return AccountBook(accounts: directory.accounts, currentID: current,
                           onboardingCompleted: directory.onboardingCompleted,
                           legacyProfileOwner: directory.legacyProfileOwner)
    }
}

// MARK: Delete account and data

/// What "Delete account and data" removes. Sessions carry the `accountID` that created them;
/// teams, players and matches are shared by everyone on the phone.
public struct AccountDeletionPlan: Equatable, Sendable {
    /// Remove every session, video, team, player and match on this phone (the only account).
    public var deletesEverything: Bool
    /// When others use this phone: just the sessions this account created.
    public var sessionIDs: [String]

    /// - Parameters:
    ///   - sessions: every stored session's id and the account that created it (`nil` for
    ///     sessions saved as a guest or before accounts existed).
    public static func make(deleting id: AccountID, in book: AccountBook,
                            sessions: [(id: String, accountID: String?)]) -> AccountDeletionPlan {
        let othersRemain = book.accounts.contains { $0.id != id }
        if !othersRemain { return AccountDeletionPlan(deletesEverything: true, sessionIDs: sessions.map(\.id)) }
        return AccountDeletionPlan(deletesEverything: false,
                                   sessionIDs: sessions.filter { $0.accountID == id.rawValue }.map(\.id))
    }
}
