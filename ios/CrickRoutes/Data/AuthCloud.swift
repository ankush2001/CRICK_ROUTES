import Foundation
import CRDomain

// Cloud sign-in (stream M, docs/FIREBASE.md): the parts that don't touch the Firebase SDK, so
// they're unit-tested without it. The SDK calls live in `AuthFirebaseBackend.swift` only.
//
// Model: accounts stay *local* (`AccountBook`, `LocalAuthService`), exactly as before. A cloud
// sign-in links the local account to a cloud user (a Firebase Auth uid). The account id, and so
// every session and match stamped with it, doesn't change, and no local data is moved or
// deleted. One cloud user is signed in on the phone at a time: the local account that's
// signed in.

/// The user a cloud sign-in returned.
struct CloudUser: Equatable, Sendable {
    /// Firebase Auth uid. In Firestore, `ownerAccountID` / `scorerAccountIDs` hold these.
    var uid: String
    var provider: CloudProvider
    var displayName: String?
    var email: String?
    /// Only for phone sign-in. Kept in the local account and, when sync writes it, in the
    /// owner-only `users/{uid}/private` subcollection; never in a shared document.
    var phoneNumber: String?
}

enum CloudProvider: String, Codable, Sendable {
    case google = "google.com"
    case phone

    var label: String {
        switch self {
        case .google: "Google"
        case .phone: "phone number"
        }
    }
}

/// A local account linked to a cloud user.
struct CloudLink: Codable, Equatable, Sendable {
    var accountID: AccountID
    var uid: String
    var provider: CloudProvider
    /// What the user recognises the cloud account by (their Google email, or phone number).
    var label: String?
    var linkedAt: Date
}

/// The links on this phone, saved as `Accounts/cloud-links.json` next to the account profiles.
/// uids aren't secrets; the Firebase SDK keeps its own session in the Keychain.
struct CloudLinkStore {
    let file: URL

    init(base: URL = AccountStorage.appSupportBase) {
        file = AccountStorage.accountsDirectory(base: base).appendingPathComponent("cloud-links.json")
    }

    func load() -> [CloudLink] {
        (try? Data(contentsOf: file)).flatMap { try? Self.decoder.decode([CloudLink].self, from: $0) } ?? []
    }

    func save(_ links: [CloudLink]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder.encode(links).write(to: file, options: .atomic)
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

/// What to do with the local accounts after a cloud sign-in returns `user`. Pure, so the
/// migration rules are tested without Firebase.
enum CloudLinkPlan: Equatable {
    /// An account on this phone is already linked to this cloud user: sign into it.
    case signInExisting(AccountID)
    /// The signed-in local account isn't linked yet: link it. This is the migration: the
    /// account keeps its id, profile, sessions and matches.
    case linkCurrent(AccountID)
    /// A guest (or someone whose account is linked to a different cloud user) signed in:
    /// create a local account for the cloud user. The first one on the phone takes over the
    /// existing Me profile, as local accounts always have (`AccountBook.createAccount`).
    case createAccount(displayName: String)

    static func make(user: CloudUser, currentAccount: AccountID?, links: [CloudLink]) -> CloudLinkPlan {
        if let linked = links.first(where: { $0.uid == user.uid }) { return .signInExisting(linked.accountID) }
        if let current = currentAccount, !links.contains(where: { $0.accountID == current }) {
            return .linkCurrent(current)
        }
        return .createAccount(displayName: displayName(for: user))
    }

    /// A name for a new account: the cloud profile's name, else the email's name part, else a
    /// neutral default the user can edit.
    static func displayName(for user: CloudUser) -> String {
        if let name = user.displayName.map(Account.cleanName), !name.isEmpty { return name }
        if let local = user.email?.split(separator: "@").first, !local.isEmpty { return String(local) }
        return "Player"
    }
}

/// Everything that talks to the cloud identity provider. `FirebaseCloudBackend` is the real
/// one; tests use a fake.
@MainActor
protocol CloudAuthBackend: AnyObject {
    /// The cloud user the SDK has signed in on this phone, if any.
    var currentUser: CloudUser? { get }
    func signInWithGoogle() async throws -> CloudUser
    /// Sends an SMS code. Returns the verification id `verifyPhoneCode` needs.
    func sendPhoneCode(to phoneNumber: String) async throws -> String
    func verifyPhoneCode(verificationID: String, code: String) async throws -> CloudUser
    func signOut() throws
    /// Deletes the signed-in user's cloud profile (`users/{uid}` and its `private` documents)
    /// and then the cloud sign-in itself. It makes sure Firebase will accept the last step (a
    /// recent sign-in, asking for one if needed) before deleting anything.
    func deleteCurrentUser() async throws
}

/// Cloud sign-in failures, in words the user can act on.
enum CloudAuthError: Error, Equatable, LocalizedError {
    case notConfigured
    case cancelled
    case offline
    case tooManyAttempts
    case needsRecentSignIn
    case invalidPhoneNumber
    case wrongCode
    case codeExpired
    /// SMS quota or billing: phone sign-in may need the paid Blaze plan.
    case smsUnavailable
    case accountDisabled
    case alreadyLinkedElsewhere
    case providerDisabled
    case appNotAuthorized
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "Cloud sign-in isn't set up in this build yet. Your account works on this phone."
        case .cancelled:
            "Sign-in was cancelled."
        case .offline:
            "No connection. Check your internet and try again. Everything on this phone still works."
        case .tooManyAttempts:
            "Too many attempts. Wait a few minutes, then try again."
        case .needsRecentSignIn:
            "For your security, sign in again, then delete. Nothing has been deleted yet."
        case .invalidPhoneNumber:
            "That phone number doesn't look right. Include the country code, like +91 98765 43210."
        case .wrongCode:
            "That code isn't right. Check the SMS and try again."
        case .codeExpired:
            "That code has expired. Ask for a new one."
        case .smsUnavailable:
            "Text messages can't be sent right now. Use Google sign-in instead."
        case .accountDisabled:
            "This cloud account has been turned off. Your data on this phone is safe."
        case .alreadyLinkedElsewhere:
            "That sign-in is already used by another Crick Routes account."
        case .providerDisabled:
            "This sign-in method isn't switched on for Crick Routes yet."
        case .appNotAuthorized:
            "Crick Routes isn't allowed to use this sign-in yet. The app's cloud setup needs checking."
        case .unknown:
            "Something went wrong signing in. Try again in a moment. Everything on this phone still works."
        }
    }

    /// Maps an SDK error by domain and code, so the mapping is tested without the SDK.
    /// Codes: FirebaseAuth `AuthErrorCode` (FirebaseAuth/Sources/Swift/Utilities/AuthErrors.swift)
    /// and GoogleSignIn `GIDSignInErrorCode` (GIDSignIn.h), as of the pinned versions.
    static func map(_ error: Error) -> CloudAuthError {
        if let cloud = error as? CloudAuthError { return cloud }
        let ns = error as NSError
        switch ns.domain {
        case "FIRAuthErrorDomain":
            switch ns.code {
            case 17020, 17061: return .offline                      // networkError, webNetworkRequestFailed
            case 17010: return .tooManyAttempts                     // tooManyRequests
            case 17014, 17021: return .needsRecentSignIn            // requiresRecentLogin, userTokenExpired
            case 17041, 17042: return .invalidPhoneNumber           // missingPhoneNumber, invalidPhoneNumber
            case 17044: return .wrongCode                           // invalidVerificationCode
            case 17051: return .codeExpired                         // sessionExpired
            case 17052: return .smsUnavailable                      // quotaExceeded
            case 17005: return .accountDisabled                     // userDisabled
            case 17012, 17025: return .alreadyLinkedElsewhere       // accountExistsWithDifferentCredential, credentialAlreadyInUse
            case 17006: return .providerDisabled                    // operationNotAllowed
            case 17028, 17047, 17093: return .appNotAuthorized      // appNotAuthorized, missingAppCredential, missingClientIdentifier
            case 17058: return .cancelled                           // webContextCancelled
            default: return mentionsBilling(ns) ? .smsUnavailable : .unknown("auth \(ns.code)")
            }
        case "com.google.GIDSignIn":
            return ns.code == -5 ? .cancelled : .unknown("google \(ns.code)")  // -5 = canceled
        case NSURLErrorDomain:
            return .offline
        default:
            return mentionsBilling(ns) ? .smsUnavailable : .unknown("\(ns.domain) \(ns.code)")
        }
    }

    /// SMS on the free Spark plan fails with the server's `BILLING_NOT_ENABLED` message inside
    /// an internal error, not a code of its own.
    private static func mentionsBilling(_ error: NSError) -> Bool {
        let text = ([error.localizedDescription] + error.userInfo.values.map { "\($0)" }).joined(separator: " ")
        return text.localizedCaseInsensitiveContains("billing")
    }
}
