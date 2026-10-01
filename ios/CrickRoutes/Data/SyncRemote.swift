import Foundation

/// Everything sync needs from Firestore, as plain values. `FirestoreSyncRemote` is the real
/// one (the only sync file that imports Firebase); `MemorySyncRemote` stands in for it in
/// tests and in `-fakeCloud` debug launches.
@MainActor
protocol SyncRemote: AnyObject {
    /// The document at `path` ("matches/abc"), or nil if there's none.
    func get(_ path: String) async throws -> CloudFields?
    /// Every document in a collection, optionally ordered by a field.
    func list(_ collection: String, orderBy: String?) async throws -> [CloudDoc]
    /// Documents matching one condition ("my matches").
    func query(_ collection: String, _ filter: SyncQuery) async throws -> [CloudDoc]
    /// Writes atomically (a batch): all or nothing.
    func commit(_ writes: [SyncWrite]) async throws
    /// Calls `onChange` with the document now and on every change, until cancelled.
    func listen(document path: String, _ onChange: @escaping @MainActor (Result<CloudFields?, SyncRemoteError>) -> Void) -> SyncListener
    /// The same for a collection, optionally ordered by a field.
    func listen(collection path: String, orderBy: String?, _ onChange: @escaping @MainActor (Result<[CloudDoc], SyncRemoteError>) -> Void) -> SyncListener
    /// Where the web follow page is hosted (`https://<project>.web.app`).
    var followBaseURL: URL { get }
}

@MainActor
protocol SyncListener: AnyObject {
    func cancel()
}

struct CloudDoc: Equatable, Sendable {
    var id: String
    var fields: CloudFields
}

enum SyncWrite: Equatable, Sendable {
    /// Creates or replaces (or with `merge`, updates the named fields of) a document.
    case set(String, CloudFields, merge: Bool)
    /// Updates fields of a document that must exist.
    case update(String, CloudFields)
    case delete(String)

    var path: String {
        switch self {
        case .set(let p, _, _), .update(let p, _), .delete(let p): p
        }
    }
}

enum SyncQuery: Equatable, Sendable {
    case equals(String, CloudValue)
    case arrayContains(String, CloudValue)
}

/// Failures sync tells apart. Everything else is `.other`.
enum SyncRemoteError: Error, Equatable {
    /// The rules refused it: someone else wrote that event number first, the link expired, or
    /// this account isn't allowed (any more).
    case permissionDenied
    /// No connection (or the server didn't answer in time).
    case offline
    case notFound
    case other(String)

    static func map(_ error: Error) -> SyncRemoteError {
        if let e = error as? SyncRemoteError { return e }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain { return .offline }
        if ns.domain == "FIRFirestoreErrorDomain" {
            switch ns.code {
            case 7: return .permissionDenied      // permissionDenied
            case 14, 4: return .offline           // unavailable, deadlineExceeded
            case 5: return .notFound              // notFound
            default: return .other("firestore \(ns.code)")
            }
        }
        return .other("\(ns.domain) \(ns.code)")
    }
}

/// Firestore paths.
enum SyncPaths {
    static func user(_ uid: String) -> String { "users/\(uid)" }
    static func contact(_ uid: String) -> String { "users/\(uid)/private/contact" }
    static func team(_ id: String) -> String { "teams/\(id)" }
    static func player(_ id: String) -> String { "players/\(id)" }
    static func match(_ id: String) -> String { "matches/\(id)" }
    static func events(_ match: String) -> String { "matches/\(match)/events" }
    static func event(_ match: String, _ seq: Int) -> String { "matches/\(match)/events/\(seq)" }
    static func lineup(_ match: String) -> String { "matches/\(match)/lineup" }
    static func lineup(_ match: String, _ player: String) -> String { "matches/\(match)/lineup/\(player)" }
}

/// "Delete account and data" in the cloud: removes the matches (with their line-ups), teams
/// and players `uid` owns. Event documents can't be deleted through the rules (append-only);
/// once their match is gone nobody can read them, and erasing them needs admin access
/// (docs/FIREBASE.md "Deleting synced data", a decision for the founder).
enum SyncCloudCleanup {
    @MainActor
    static func deleteOwnedData(uid: String, remote: SyncRemote) async throws {
        let me = CloudValue.string(uid)
        for match in try await remote.query("matches", .equals("ownerAccountID", me)) {
            // The line-up rule reads its match, so the line-up goes first.
            let lineup = try await remote.list(SyncPaths.lineup(match.id), orderBy: nil)
            let writes = lineup.map { SyncWrite.delete(SyncPaths.lineup(match.id, $0.id)) }
            for chunk in stride(from: 0, to: writes.count, by: 400) {
                try await remote.commit(Array(writes[chunk..<min(chunk + 400, writes.count)]))
            }
            try await remote.commit([.delete(SyncPaths.match(match.id))])
        }
        var roster: [SyncWrite] = []
        for team in try await remote.query("teams", .equals("ownerAccountID", me)) { roster.append(.delete(SyncPaths.team(team.id))) }
        for player in try await remote.query("players", .equals("ownerAccountID", me)) { roster.append(.delete(SyncPaths.player(player.id))) }
        for chunk in stride(from: 0, to: roster.count, by: 400) {
            try await remote.commit(Array(roster[chunk..<min(chunk + 400, roster.count)]))
        }
    }
}

#if DEBUG
/// An in-memory Firestore for tests and `-fakeCloud` launches. It enforces the parts of
/// firebase/firestore.rules that sync depends on (append-only events with the `lastSeq` bump in
/// the same batch, members-or-live-link reads, owner-only edits), and can go offline, refuse
/// writes or lose an acknowledgement, so retries and conflicts are tested without Firebase.
@MainActor
final class MemorySyncRemote: SyncRemote {
    /// Who the "server" thinks is signed in (`request.auth.uid`). nil = signed out.
    var uid: String?
    var isOnline = true
    var now: () -> Date = Date.init
    /// Errors the next calls fail with, in order.
    var failNext: [SyncRemoteError] = []
    /// The next commit is applied but reported as offline (the answer got lost).
    var loseNextAck = false
    private(set) var docs: [String: CloudFields] = [:]
    private(set) var commits = 0
    let followBaseURL = URL(string: "https://crick-routes-demo.web.app")!

    init(uid: String? = nil) { self.uid = uid }

    // MARK: Reads

    func get(_ path: String) async throws -> CloudFields? {
        try gate()
        guard let fields = docs[path] else {
            // Rules can't evaluate a match that doesn't exist for a non-member: denied, like Firestore.
            if path.hasPrefix("matches/"), !canRead(path) { throw SyncRemoteError.permissionDenied }
            return nil
        }
        guard canRead(path) else { throw SyncRemoteError.permissionDenied }
        return fields
    }

    func list(_ collection: String, orderBy: String?) async throws -> [CloudDoc] {
        try gate()
        guard canRead(collection + "/x") else { throw SyncRemoteError.permissionDenied }
        return children(of: collection, orderBy: orderBy)
    }

    func query(_ collection: String, _ filter: SyncQuery) async throws -> [CloudDoc] {
        try gate()
        return children(of: collection, orderBy: nil).filter { doc in
            switch filter {
            case .equals(let field, let value): doc.fields[field] == value
            case .arrayContains(let field, let value): doc.fields[field]?.array?.contains(value) ?? false
            }
        }.filter { canRead("\(collection)/\($0.id)") }
    }

    // MARK: Writes

    func commit(_ writes: [SyncWrite]) async throws {
        try gate()
        var after = docs
        for write in writes {
            switch write {
            case .set(let path, let fields, let merge):
                let base = merge ? (after[path] ?? [:]) : [:]
                after[path] = base.merging(resolve(fields)) { _, new in new }
            case .update(let path, let fields):
                guard let existing = after[path] else { throw SyncRemoteError.notFound }
                after[path] = existing.merging(resolve(fields)) { _, new in new }
            case .delete(let path):
                after[path] = nil
            }
        }
        for write in writes { try check(write, before: docs, after: after) }
        docs = after
        commits += 1
        notify()
        if loseNextAck {
            loseNextAck = false
            throw SyncRemoteError.offline
        }
    }

    /// Writes without rules (a test's setup, or "another phone").
    func seed(_ path: String, _ fields: CloudFields) {
        docs[path] = resolve(fields)
        notify()
    }

    func remove(_ path: String) {
        docs[path] = nil
        notify()
    }

    // MARK: Listeners

    private final class Listener: SyncListener {
        let fire: @MainActor () -> Void
        var cancelled = false
        init(fire: @escaping @MainActor () -> Void) { self.fire = fire }
        func cancel() { cancelled = true }
    }

    private var listeners: [Listener] = []

    func listen(document path: String, _ onChange: @escaping @MainActor (Result<CloudFields?, SyncRemoteError>) -> Void) -> SyncListener {
        let listener = Listener { [weak self] in
            guard let self else { return }
            if !self.canRead(path) { onChange(.failure(.permissionDenied)) } else { onChange(.success(self.docs[path])) }
        }
        listeners.append(listener)
        listener.fire()
        return listener
    }

    func listen(collection path: String, orderBy: String?, _ onChange: @escaping @MainActor (Result<[CloudDoc], SyncRemoteError>) -> Void) -> SyncListener {
        let listener = Listener { [weak self] in
            guard let self else { return }
            if !self.canRead(path + "/x") { onChange(.failure(.permissionDenied)) } else { onChange(.success(self.children(of: path, orderBy: orderBy))) }
        }
        listeners.append(listener)
        listener.fire()
        return listener
    }

    var activeListeners: Int { listeners.filter { !$0.cancelled }.count }

    private func notify() {
        listeners.removeAll { $0.cancelled }
        for listener in listeners { listener.fire() }
    }

    // MARK: The rules, in miniature

    private func gate() throws {
        if !failNext.isEmpty { throw failNext.removeFirst() }
        if !isOnline { throw SyncRemoteError.offline }
    }

    private func resolve(_ fields: CloudFields) -> CloudFields {
        fields.mapValues { resolve($0) }
    }

    private func resolve(_ value: CloudValue) -> CloudValue {
        switch value {
        case .serverTime: .date(now())
        case .map(let m): .map(m.mapValues { resolve($0) })
        case .array(let a): .array(a.map { resolve($0) })
        default: value
        }
    }

    private func children(of collection: String, orderBy: String?) -> [CloudDoc] {
        let prefix = collection + "/"
        let out = docs.filter { $0.key.hasPrefix(prefix) && !$0.key.dropFirst(prefix.count).contains("/") }
            .map { CloudDoc(id: String($0.key.dropFirst(prefix.count)), fields: $0.value) }
        guard let orderBy else { return out.sorted { $0.id < $1.id } }
        return out.sorted { ($0.fields[orderBy]?.int ?? 0) < ($1.fields[orderBy]?.int ?? 0) }
    }

    private func matchID(_ path: String) -> String? {
        let parts = path.split(separator: "/")
        return parts.first == "matches" && parts.count >= 2 ? String(parts[1]) : nil
    }

    private func isMember(_ match: CloudFields?) -> Bool {
        guard let match, let uid else { return false }
        return match["ownerAccountID"]?.string == uid || (match["scorerAccountIDs"]?.array ?? []).contains(.string(uid))
    }

    private func linkLive(_ match: CloudFields?) -> Bool {
        guard let follow = match?["follow"], follow["enabled"]?.bool == true, let expires = follow["expiresAt"]?.date else { return false }
        return now() < expires
    }

    private func canRead(_ path: String) -> Bool {
        let parts = path.split(separator: "/").map(String.init)
        switch parts.first {
        case "users": return uid != nil && parts.count > 1 && parts[1] == uid
        case "teams", "players":
            guard parts.count > 1, let doc = docs[path] else { return uid != nil }
            return doc["ownerAccountID"]?.string == uid
        case "matches":
            guard let id = matchID(path) else { return false }
            let match = docs[SyncPaths.match(id)]
            return isMember(match) || linkLive(match)
        default: return false
        }
    }

    private func check(_ write: SyncWrite, before: [String: CloudFields], after: [String: CloudFields]) throws {
        guard let uid else { throw SyncRemoteError.permissionDenied }
        let path = write.path
        let parts = path.split(separator: "/").map(String.init)
        let old = before[path], new = after[path]
        switch parts.first {
        case "users":
            guard parts[1] == uid else { throw SyncRemoteError.permissionDenied }
        case "teams", "players":
            if let old, old["ownerAccountID"]?.string != uid { throw SyncRemoteError.permissionDenied }
            if let new, new["ownerAccountID"]?.string != uid { throw SyncRemoteError.permissionDenied }
        case "matches":
            guard let id = matchID(path) else { throw SyncRemoteError.permissionDenied }
            let matchBefore = before[SyncPaths.match(id)], matchAfter = after[SyncPaths.match(id)]
            if parts.count == 2 {
                try checkMatch(old: old, new: new, uid: uid, id: id, after: after)
            } else if parts[2] == "events" {
                guard old == nil, let new, isMember(matchBefore) else { throw SyncRemoteError.permissionDenied }
                let seq = new["seq"]?.int ?? 0
                guard parts[3] == String(seq), (matchBefore?["lastSeq"]?.int ?? -1) == seq - 1,
                      matchAfter?["lastSeq"]?.int == seq, new["authorAccountID"]?.string == uid else {
                    throw SyncRemoteError.permissionDenied
                }
            } else if parts[2] == "lineup" {
                guard (matchBefore ?? matchAfter)?["ownerAccountID"]?.string == uid else { throw SyncRemoteError.permissionDenied }
                // Initials, unless an adult agreed to show their name (`publicNameAllowed`).
                if let new, let name = new["publicName"]?.string,
                   name.range(of: "^[A-Z][A-Z. ]{0,5}$", options: .regularExpression) == nil,
                   !(new["isJunior"]?.bool == false && new["nameConsent"]?.bool == true) {
                    throw SyncRemoteError.permissionDenied
                }
            }
        default:
            throw SyncRemoteError.permissionDenied
        }
    }

    private func checkMatch(old: CloudFields?, new: CloudFields?, uid: String, id: String, after: [String: CloudFields]) throws {
        guard let new else {
            guard old?["ownerAccountID"]?.string == uid else { throw SyncRemoteError.permissionDenied }
            return
        }
        guard let old else {
            guard new["ownerAccountID"]?.string == uid, new["lastSeq"]?.int == 0, new["follow"]?["enabled"]?.bool != true else {
                throw SyncRemoteError.permissionDenied
            }
            return
        }
        let changed = Set(new.keys).union(old.keys).filter { new[$0] != old[$0] }
        let oldSeq = old["lastSeq"]?.int ?? 0, newSeq = new["lastSeq"]?.int ?? 0
        let isBump = newSeq == oldSeq + 1 && after[SyncPaths.event(id, newSeq)] != nil
        if let summary = new["summary"], summary["seq"]?.int != newSeq { throw SyncRemoteError.permissionDenied }
        if old["ownerAccountID"]?.string == uid {
            guard new["ownerAccountID"] == old["ownerAccountID"], newSeq == oldSeq || isBump else { throw SyncRemoteError.permissionDenied }
        } else if isMember(old) {
            let bumpOnly = isBump && changed.isSubset(of: ["lastSeq", "updatedAt", "summary"])
            let followOnly = newSeq == oldSeq && changed.isSubset(of: ["follow", "updatedAt"])
            guard bumpOnly || followOnly else { throw SyncRemoteError.permissionDenied }
        } else {
            throw SyncRemoteError.permissionDenied
        }
        if let follow = new["follow"], follow["enabled"]?.bool == true {
            guard let expires = follow["expiresAt"]?.date, expires > now(), expires <= now().addingTimeInterval(7 * 86_400 + 1) else {
                throw SyncRemoteError.permissionDenied
            }
        }
    }
}
#endif
