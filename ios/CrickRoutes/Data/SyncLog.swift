import Foundation
import CRScoring

/// One entry of a match's cloud event log (`matches/{id}/events/{seq}`).
///
/// On the phone a match's events can lose their last entry (Undo) or, for a shot placement,
/// have one swapped for an identical-scoring copy. The cloud log is append-only (the rules
/// refuse updates and deletes), so the phone's changes are written as operations, in order,
/// the same three kinds as the crash-safe journal (`MatchJournal`):
/// - `append`: one event recorded (any `MatchEvent`, corrections included); its `type` is the
///   event's own type ("ball", "correction", …) and its payload is the event's contract JSON;
/// - `undo`: the last event removed;
/// - `reset`: the whole event list replaced (rare: a shot placement on an old ball, or "keep
///   this phone's copy" after a conflict). Nothing earlier is rewritten.
///
/// Replaying the operations in `seq` order gives the phone's event list; replaying that through
/// `CRScoring` gives the score. Followers (the app and the web page) never see a rewritten
/// history, only later entries.
enum RemoteOp: Equatable, Sendable {
    case append(MatchEvent)
    case undo
    case reset([MatchEvent])

    static let undoType = "undo"
    static let resetType = "reset"

    /// More undos than this in one change are written as one `reset` instead.
    static let maxUndosBeforeReset = 2

    /// The event document's `type`.
    var type: String {
        switch self {
        case .append(let e): e.type
        case .undo: Self.undoType
        case .reset: Self.resetType
        }
    }

    /// The smallest list of operations that turns `old` into `new`.
    static func diff(from old: [MatchEvent], to new: [MatchEvent]) -> [RemoteOp] {
        let common = zip(old, new).prefix { $0 == $1 }.count
        let undos = old.count - common
        let appends = new[common...]
        if undos == 0 { return appends.map(RemoteOp.append) }
        if undos > maxUndosBeforeReset { return [.reset(new)] }
        return Array(repeating: .undo, count: undos) + appends.map(RemoteOp.append)
    }

    /// `events` after this operation. An undo of nothing is ignored.
    func apply(to events: [MatchEvent]) -> [MatchEvent] {
        switch self {
        case .append(let e): events + [e]
        case .undo: Array(events.dropLast())
        case .reset(let all): all
        }
    }

    static func replay(_ ops: [RemoteOp], from start: [MatchEvent] = []) -> [MatchEvent] {
        ops.reduce(start) { $1.apply(to: $0) }
    }

    // MARK: Payloads

    /// The event document's `payload`. Correction events carry the corrector's name for the
    /// change log; the cloud log is readable through a follow link, so only initials go up.
    func payload() throws -> CloudFields {
        switch self {
        case .append(let event): return try Self.eventPayload(event)
        case .undo: return [:]
        case .reset(let events): return ["events": .array(try events.map { .map(try Self.eventPayload($0)) })]
        }
    }

    static func eventPayload(_ event: MatchEvent) throws -> CloudFields {
        guard var fields = try CloudJSON.value(event).map else { throw SyncDocumentError.unreadable("event") }
        if case .correction = event, let name = fields["byName"]?.string {
            fields["byName"] = .string(SyncNames.initials(name))
        }
        return fields
    }

    /// Reads an event document's `type` and `payload`.
    static func decode(type: String, payload: CloudFields) throws -> RemoteOp {
        switch type {
        case undoType: return .undo
        case resetType:
            let list = payload["events"]?.array ?? []
            return .reset(try list.map { try CloudJSON.decode(MatchEvent.self, from: $0) })
        default:
            return .append(try CloudJSON.decode(MatchEvent.self, from: .map(payload)))
        }
    }
}

enum SyncDocumentError: Error, Equatable {
    case unreadable(String)
}

/// One event document as read from the cloud.
struct RemoteEvent: Equatable, Sendable {
    var seq: Int
    var op: RemoteOp
    var authorAccountID: String?
    var clientEventID: String?

    init(seq: Int, op: RemoteOp, authorAccountID: String? = nil, clientEventID: String? = nil) {
        self.seq = seq
        self.op = op
        self.authorAccountID = authorAccountID
        self.clientEventID = clientEventID
    }

    init(fields: CloudFields) throws {
        guard let seq = fields["seq"]?.int, let type = fields["type"]?.string else { throw SyncDocumentError.unreadable("event") }
        self.seq = seq
        op = try RemoteOp.decode(type: type, payload: fields["payload"]?.map ?? [:])
        authorAccountID = fields["authorAccountID"]?.string
        clientEventID = fields["clientEventID"]?.string
    }

    /// The document the rules accept: the next `seq`, the writer as author, server time.
    static func fields(seq: Int, op: RemoteOp, author uid: String, clientEventID: String) throws -> CloudFields {
        ["seq": .int(seq), "type": .string(op.type), "payload": .map(try op.payload()),
         "authorAccountID": .string(uid), "createdAt": .serverTime, "clientEventID": .string(clientEventID)]
    }

    /// The operations in `seq` order, stopping at the first gap (a listener can deliver a later
    /// event before an earlier one has arrived; the rules make gaps impossible once settled).
    static func contiguous(_ events: [RemoteEvent], after start: Int = 0) -> [RemoteEvent] {
        var out: [RemoteEvent] = []
        var next = start + 1
        for event in events.sorted(by: { $0.seq < $1.seq }) where event.seq >= next {
            guard event.seq == next else { break }
            out.append(event)
            next += 1
        }
        return out
    }
}
