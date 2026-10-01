import Foundation
import CRScoring

/// One change waiting to go to the cloud. The outbox is saved on the phone, so changes made
/// offline (or before a crash) are sent later, in order. Every operation is safe to repeat:
/// documents are written whole, and an event carries a `clientEventID`, so a retry after a lost
/// answer recognises its own event instead of writing it twice.
struct SyncOp: Codable, Equatable, Identifiable {
    var id: Int
    var kind: Kind
    /// Failed attempts (not counting "offline", which just waits).
    var attempts = 0

    enum Kind: Codable, Equatable {
        /// Plain document writes in one batch (profile, contact, roster, line-up).
        case writes([SyncWrite], matchID: String?)
        /// Creates the match document (or, if a lost answer means it exists, updates it).
        case createMatch(matchID: String, cloudID: String, fields: CloudFields)
        /// Appends event `seq` and bumps `lastSeq` (and the web summary) in one batch.
        case event(matchID: String, cloudID: String, seq: Int, op: RemoteOp, clientEventID: String)
        /// Removes a match the owner deleted: its line-up, then the match document.
        case deleteMatch(cloudID: String, lineup: [String])
    }

    /// The phone's match this operation belongs to, if any.
    var matchID: String? {
        switch kind {
        case .writes(_, let id): id
        case .createMatch(let id, _, _), .event(let id, _, _, _, _): id
        case .deleteMatch: nil
        }
    }
}

/// How this phone's copy of a match relates to its cloud copy.
struct MatchSyncRecord: Codable, Equatable {
    enum Role: String, Codable { case owner, scorer }

    var cloudID: String
    var role: Role
    /// The last details and line-up queued (to send only what changed).
    var detailsFingerprint: String?
    var lineup: [String: String] = [:]
    /// The events once everything queued has been sent, and the last `seq` queued.
    var queuedEvents: [MatchEvent] = []
    var queuedSeq = 0
    /// The events the cloud has confirmed, and its `lastSeq`.
    var remoteEvents: [MatchEvent] = []
    var remoteSeq = 0
    /// Another phone wrote to this match's log first: nothing more is sent until the user
    /// chooses which copy to keep.
    var conflict: SyncConflict?
    /// Sending this match failed for good (e.g. this account was removed as a scorer).
    var failure: String?
    /// The live follow link's expiry, while it's on.
    var liveUntil: Date?

    var hasPendingEvents: Bool { queuedSeq != remoteSeq }
}

/// Another phone added to a match's cloud log before this phone's changes got there. Two
/// phones can't both write the same match (ordering comes from the sequence number assigned
/// when an event is written), so sync stops for that match and says so instead of guessing.
struct SyncConflict: Codable, Equatable, Identifiable {
    var matchID: String
    var cloudID: String
    var title: String
    /// The cloud's `lastSeq` when the conflict was found.
    var cloudSeq: Int
    /// Changes on this phone that weren't sent.
    var unsent: Int
    var foundAt: Date

    var id: String { matchID }

    var message: String {
        "Another phone added to \(title) in the cloud first. \(unsent) \(unsent == 1 ? "change" : "changes") from this phone \(unsent == 1 ? "wasn't" : "weren't") uploaded. Keep one copy: the other is backed up on this phone first."
    }

    enum Choice: Equatable {
        /// Replace this phone's copy with the cloud's.
        case useCloud
        /// Make the cloud match this phone (a new entry in the log; nothing is rewritten).
        case keepPhone
    }
}

/// Everything sync remembers for one cloud user, saved under `Sync/<uid>/` on the phone.
struct SyncState: Codable, Equatable {
    var uid: String
    /// Random per phone and user: part of every `clientEventID`.
    var deviceID: String
    var nextOpID = 1
    var outbox: [SyncOp] = []
    var userFingerprint: String?
    var contactFingerprint: String?
    /// Local id → fingerprint of what was last queued.
    var teams: [String: String] = [:]
    var players: [String: String] = [:]
    /// Removed on this phone: never pulled back from the cloud.
    var deletedTeams: Set<String> = []
    var deletedPlayers: Set<String> = []
    var deletedCloudMatches: Set<String> = []
    var lastSyncedAt: Date?
    var lastError: String?
    /// Kept in their own files (they hold whole event lists); not part of `state.json`.
    var matches: [String: MatchSyncRecord] = [:]

    init(uid: String, deviceID: String = UUID().uuidString) {
        self.uid = uid
        self.deviceID = deviceID
    }

    private enum CodingKeys: String, CodingKey {
        case uid, deviceID, nextOpID, outbox, userFingerprint, contactFingerprint, teams, players
        case deletedTeams, deletedPlayers, deletedCloudMatches, lastSyncedAt, lastError
    }

    mutating func enqueue(_ kind: SyncOp.Kind) {
        outbox.append(SyncOp(id: nextOpID, kind: kind))
        nextOpID += 1
    }

    func record(cloudID: String) -> (String, MatchSyncRecord)? {
        matches.first { $0.value.cloudID == cloudID }.map { ($0.key, $0.value) }
    }
}

/// Saves `SyncState`: `Sync/<uid>/state.json` (small: the outbox and fingerprints) and one
/// `Sync/<uid>/matches/<id>.json` per match, so a ball rewrites only its own match's file.
struct SyncStateStore {
    let folder: URL

    init(root: URL, uid: String) {
        folder = root.appendingPathComponent("Sync", isDirectory: true)
            .appendingPathComponent(uid.replacingOccurrences(of: "/", with: "-"), isDirectory: true)
    }

    private var mainURL: URL { folder.appendingPathComponent("state.json") }
    private var matchesDir: URL { folder.appendingPathComponent("matches", isDirectory: true) }
    private func matchURL(_ id: String) -> URL {
        matchesDir.appendingPathComponent("\(id.replacingOccurrences(of: "/", with: "-")).json")
    }

    func load(uid: String) -> SyncState {
        var state = (try? Data(contentsOf: mainURL)).flatMap { try? Self.decoder.decode(SyncState.self, from: $0) }
            ?? SyncState(uid: uid)
        let files = (try? FileManager.default.contentsOfDirectory(at: matchesDir, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file), let entry = try? Self.decoder.decode(MatchFile.self, from: data) else { continue }
            state.matches[entry.matchID] = entry.record
        }
        return state
    }

    func save(_ state: SyncState) throws {
        try FileManager.default.createDirectory(at: matchesDir, withIntermediateDirectories: true)
        try Self.encoder.encode(state).write(to: mainURL, options: .atomic)
    }

    func save(_ record: MatchSyncRecord?, for matchID: String) throws {
        try FileManager.default.createDirectory(at: matchesDir, withIntermediateDirectories: true)
        if let record {
            try Self.encoder.encode(MatchFile(matchID: matchID, record: record)).write(to: matchURL(matchID), options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: matchURL(matchID))
        }
    }

    /// Forgets everything (after the account is deleted).
    func erase() { try? FileManager.default.removeItem(at: folder) }

    private struct MatchFile: Codable {
        var matchID: String
        var record: MatchSyncRecord
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

// MARK: - Codable for the stored outbox

extension CloudValue: Codable {
    private enum Keys: String, CodingKey { case t, v }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .t) {
        case "null": self = .null
        case "b": self = .bool(try c.decode(Bool.self, forKey: .v))
        case "i": self = .int(try c.decode(Int.self, forKey: .v))
        case "d": self = .double(try c.decode(Double.self, forKey: .v))
        case "s": self = .string(try c.decode(String.self, forKey: .v))
        case "date": self = .date(try c.decode(Date.self, forKey: .v))
        case "now": self = .serverTime
        case "a": self = .array(try c.decode([CloudValue].self, forKey: .v))
        case "m": self = .map(try c.decode([String: CloudValue].self, forKey: .v))
        case let t: throw DecodingError.dataCorruptedError(forKey: .t, in: c, debugDescription: "Unknown cloud value \(t)")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .null: try c.encode("null", forKey: .t)
        case .bool(let b): try c.encode("b", forKey: .t); try c.encode(b, forKey: .v)
        case .int(let i): try c.encode("i", forKey: .t); try c.encode(i, forKey: .v)
        case .double(let d): try c.encode("d", forKey: .t); try c.encode(d, forKey: .v)
        case .string(let s): try c.encode("s", forKey: .t); try c.encode(s, forKey: .v)
        case .date(let d): try c.encode("date", forKey: .t); try c.encode(d, forKey: .v)
        case .serverTime: try c.encode("now", forKey: .t)
        case .array(let a): try c.encode("a", forKey: .t); try c.encode(a, forKey: .v)
        case .map(let m): try c.encode("m", forKey: .t); try c.encode(m, forKey: .v)
        }
    }
}

extension SyncWrite: Codable {
    private enum Keys: String, CodingKey { case kind, path, fields, merge }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let path = try c.decode(String.self, forKey: .path)
        switch try c.decode(String.self, forKey: .kind) {
        case "set": self = .set(path, try c.decode(CloudFields.self, forKey: .fields), merge: try c.decode(Bool.self, forKey: .merge))
        case "update": self = .update(path, try c.decode(CloudFields.self, forKey: .fields))
        default: self = .delete(path)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(path, forKey: .path)
        switch self {
        case .set(_, let fields, let merge):
            try c.encode("set", forKey: .kind); try c.encode(fields, forKey: .fields); try c.encode(merge, forKey: .merge)
        case .update(_, let fields):
            try c.encode("update", forKey: .kind); try c.encode(fields, forKey: .fields)
        case .delete:
            try c.encode("delete", forKey: .kind)
        }
    }
}

extension RemoteOp: Codable {
    private enum Keys: String, CodingKey { case op, event, events }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .op) {
        case "append": self = .append(try c.decode(MatchEvent.self, forKey: .event))
        case "reset": self = .reset(try c.decode([MatchEvent].self, forKey: .events))
        default: self = .undo
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .append(let e): try c.encode("append", forKey: .op); try c.encode(e, forKey: .event)
        case .undo: try c.encode("undo", forKey: .op)
        case .reset(let all): try c.encode("reset", forKey: .op); try c.encode(all, forKey: .events)
        }
    }
}
