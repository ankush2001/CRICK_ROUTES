import Foundation
import Network
import Observation
import CRDomain

/// Cloud sync and live following (stream M, Leo; docs/FIREBASE.md "Sync").
///
/// The stores on the phone stay the source of truth: sync *mirrors* them to Firestore (profile,
/// teams, players, matches and their ball-by-ball events) through a saved outbox, and pulls
/// back the matches the user owns or scores. Two implementations:
/// - `NoSyncService`: cloud sign-in is off in this build (no `GoogleService-Info.plist`) or
///   this is a test launch. Does nothing, and says why.
/// - `CloudSyncService`: Firestore (or the in-memory fake in tests and `-fakeCloud` launches).
@MainActor
protocol SyncService: AnyObject {
    /// Whether this build can sync at all.
    var isAvailable: Bool { get }
    var status: SyncStatus { get }
    /// Matches another phone wrote to first; each needs the user's choice.
    var conflicts: [SyncConflict] { get }
    /// Live matches this phone follows through a link (someone else's matches).
    var following: FollowList { get }

    /// Sends what's waiting and checks the cloud for matches from other phones.
    func syncNow() async
    func resolve(_ conflict: SyncConflict, keeping choice: SyncConflict.Choice) async throws

    /// The match's live follow link, while it's on.
    func liveLink(for matchID: String) -> LiveLink?
    /// Turns the unlisted live link on for `duration` (at most 7 days; decision #7).
    func startLiveLink(for matchID: String, duration: TimeInterval) async throws -> LiveLink
    func stopLiveLink(for matchID: String) async throws

    /// Live score for a followed match (snapshot listeners, replayed through CRScoring).
    func feed(for cloudMatchID: String) -> LiveMatchFeed?

    /// "Delete account and data": pauses sync while `delete` removes the cloud copy (so nothing
    /// is uploaded again behind it), then forgets this phone's sync state for that user. If
    /// `delete` throws, sync carries on as before.
    func whileDeletingAccount(_ delete: () async throws -> Void) async throws
}

/// A live follow link (decision #7): unlisted, expiring.
struct LiveLink: Equatable {
    var cloudMatchID: String
    var url: URL
    var expiresAt: Date

    /// Lengths offered when turning a link on. 24 hours is the default; 7 days is the most the
    /// rules allow.
    static let durations: [(label: String, seconds: TimeInterval)] = [
        ("3 hours", 3 * 3_600), ("24 hours", 24 * 3_600), ("3 days", 3 * 86_400), ("7 days", 7 * 86_400),
    ]
    static let defaultDuration: TimeInterval = 24 * 3_600
    static let maxDuration: TimeInterval = 7 * 86_400
    /// Kept under the rules' 7-day limit so a phone clock a little ahead still passes.
    static let clockMargin: TimeInterval = 10 * 60

    static func url(base: URL, cloudMatchID: String) -> URL {
        var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) ?? URLComponents()
        if parts.path.isEmpty { parts.path = "/" }
        parts.queryItems = [URLQueryItem(name: "m", value: cloudMatchID)]
        return parts.url ?? base
    }

    /// The cloud match id in a follow link (`https://…/?m=<id>`), or a bare id. nil if there's none.
    static func matchID(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if SyncIDs.isMatchID(trimmed) { return trimmed }
        guard let parts = URLComponents(string: trimmed) else { return nil }
        if let m = parts.queryItems?.first(where: { $0.name == "m" })?.value, SyncIDs.isMatchID(m) { return m }
        let last = parts.path.split(separator: "/").last.map(String.init) ?? ""
        return SyncIDs.isMatchID(last) ? last : nil
    }
}

/// Sync's state in words for Me › Account.
enum SyncStatus: Equatable {
    /// This build can't sync (no cloud setup, or a test launch).
    case unavailable
    /// Cloud sign-in is on, but nobody is signed in with Google.
    case signedOut
    case waitingForConnection(pending: Int)
    case syncing(pending: Int)
    case synced(Date)
    case problem(String, pending: Int)

    var title: String {
        switch self {
        case .unavailable: "Cloud backup isn't set up yet"
        case .signedOut: "Sign in with Google to back up to the cloud"
        case .waitingForConnection: "Waiting for connection"
        case .syncing: "Syncing…"
        case .synced: "Synced"
        case .problem: "Not everything is synced"
        }
    }

    /// "Synced 2 min ago" and friends.
    func detail(now: Date = Date()) -> String {
        switch self {
        case .unavailable:
            return "Your teams, players and matches stay on this phone. Backup and live links arrive when Crick Routes is connected to its cloud service."
        case .signedOut:
            return "Your teams, players and matches stay on this phone until you do. Videos are never uploaded."
        case .waitingForConnection(let n):
            return n == 0 ? "Everything is saved on this phone. It syncs when you're back online."
                : "\(Self.changes(n)) saved on this phone, waiting to upload when you're back online."
        case .syncing(let n):
            return n == 0 ? "Checking the cloud." : "Uploading \(Self.changes(n))."
        case .synced(let date):
            return "Synced \(Self.ago(date, now: now)). Teams, players and matches are backed up; videos stay on this phone."
        case .problem(let message, let n):
            return n == 0 ? message : "\(message) \(Self.changes(n)) waiting."
        }
    }

    static func changes(_ n: Int) -> String { "\(n) \(n == 1 ? "change" : "changes")" }

    static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 60 { return "just now" }
        if seconds < 3_600 { return "\(Int(seconds / 60)) min ago" }
        if seconds < 86_400 { let h = Int(seconds / 3_600); return "\(h) \(h == 1 ? "hour" : "hours") ago" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

/// Sync failures shown to the user.
enum SyncError: Error, Equatable, LocalizedError {
    case unavailable
    case signedOut
    case offline
    /// The match hasn't reached the cloud yet.
    case notUploadedYet
    case notAllowed
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable: "Live links need Crick Routes' cloud service, which isn't set up in this build yet."
        case .signedOut: "Sign in with Google (Me › Account) to share a live link."
        case .offline: "No connection. Live links need the internet; the match keeps saving on this phone."
        case .notUploadedYet: "This match is still uploading. Try again in a moment."
        case .notAllowed: "This account can't change this match's live link."
        case .failed: "Something went wrong. Try again in a moment; the match is safe on this phone."
        }
    }
}

/// Who sync acts for: the signed-in account and its cloud uid.
struct SyncIdentity: Equatable {
    var uid: String
    var account: Account
}

// MARK: - Off

/// Used when cloud sign-in is off in this build and in every test launch: nothing leaves the
/// phone, and Me › Account says so.
@MainActor
@Observable
final class NoSyncService: SyncService {
    let isAvailable = false
    let status = SyncStatus.unavailable
    let conflicts: [SyncConflict] = []
    let following: FollowList

    init(following: FollowList? = nil) {
        self.following = following ?? FollowList()
    }

    func syncNow() async {}
    func resolve(_ conflict: SyncConflict, keeping choice: SyncConflict.Choice) async throws { throw SyncError.unavailable }
    func liveLink(for matchID: String) -> LiveLink? { nil }
    func startLiveLink(for matchID: String, duration: TimeInterval) async throws -> LiveLink { throw SyncError.unavailable }
    func stopLiveLink(for matchID: String) async throws { throw SyncError.unavailable }
    func feed(for cloudMatchID: String) -> LiveMatchFeed? { nil }
    func whileDeletingAccount(_ delete: () async throws -> Void) async throws { try await delete() }
}

// MARK: - Connectivity

@MainActor
protocol SyncConnectivity: AnyObject {
    var isOnline: Bool { get }
    var onChange: (() -> Void)? { get set }
}

/// The phone's network path (`NWPathMonitor`).
@MainActor
final class NetworkConnectivity: SyncConnectivity {
    private(set) var isOnline = true
    var onChange: (() -> Void)?
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                guard let self, self.isOnline != online else { return }
                self.isOnline = online
                self.onChange?()
            }
        }
        monitor.start(queue: DispatchQueue(label: "app.crickroutes.sync.network"))
    }

    deinit { monitor.cancel() }
}

/// Fixed connectivity for tests and `-fakeCloud` launches.
@MainActor
final class ManualConnectivity: SyncConnectivity {
    var isOnline: Bool { didSet { if isOnline != oldValue { onChange?() } } }
    var onChange: (() -> Void)?
    init(online: Bool = true) { isOnline = online }
}

// MARK: - Setup

enum SyncSetup {
    /// The app's sync service: Firestore when cloud sign-in is on, otherwise `NoSyncService`.
    /// Test launches never sync (`CloudSetup` keeps them local-only), except a DEBUG
    /// `-fakeCloud` launch, which syncs to an in-memory cloud for UI tests and screenshots.
    @MainActor
    static func makeSyncService(auth: any AuthService, scoring: ScoringStore, matchAccess: MatchAccessStore) -> any SyncService {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakeCloud") {
            return fakeCloud(auth: auth, scoring: scoring, matchAccess: matchAccess)
        }
        #endif
        guard let cloud = auth as? FirebaseAuthService else { return NoSyncService() }
        let service = CloudSyncService(
            remote: FirestoreSyncRemote(),
            scoring: scoring,
            identity: {
                guard cloud.isCloudConnected, let link = cloud.currentLink, let account = cloud.currentAccount else { return nil }
                return SyncIdentity(uid: link.uid, account: account)
            },
            accounts: { SyncAccountMap(cloud.links) },
            excluded: { matchAccess.access($0) == .snapshot },
            connectivity: NetworkConnectivity())
        service.start()
        return service
    }

    #if DEBUG
    @MainActor
    private static func fakeCloud(auth: any AuthService, scoring: ScoringStore, matchAccess: MatchAccessStore) -> any SyncService {
        let remote = MemorySyncRemote()
        let service = CloudSyncService(
            remote: remote,
            scoring: scoring,
            identity: {
                guard let account = auth.currentAccount else { remote.uid = nil; return nil }
                remote.uid = "uid-" + account.id.rawValue
                return SyncIdentity(uid: "uid-" + account.id.rawValue, account: account)
            },
            accounts: { SyncAccountMap(links: Dictionary(uniqueKeysWithValues: auth.accounts.map { ($0.id.rawValue, "uid-" + $0.id.rawValue) })) },
            excluded: { matchAccess.access($0) == .snapshot },
            connectivity: ManualConnectivity())
        service.start()
        return service
    }
    #endif
}
