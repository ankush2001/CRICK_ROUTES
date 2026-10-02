import Foundation
import Observation
import CRScoring

// "Why I got out", stage 1 (Cycle 1 #19): a batter, or the match's owner or a scorer, links
// net clips (analysed video sessions, or single balls in one) to a wicket from a scored match.
// Links are manual. Nothing here says *why* anyone got out; the profile shows the dismissal next
// to the clips someone chose, and plain counts with their sample size.

/// One dismissal: the match, and the index in `Match.events` of the ball the wicket fell on
/// (`CRScoring.Delivery.eventIndex`, the same index a correction targets). Events are never
/// rewritten, so the key keeps pointing at the same ball through every later edit; what that ball
/// *is now* (still a wicket? whose?) is read from the match each time (see `DismissalLinkStatus`).
struct DismissalKey: Codable, Hashable, Sendable {
    var matchID: String
    var eventIndex: Int

    /// "match_id#42", for dictionaries and accessibility identifiers.
    var storageKey: String { "\(matchID)#\(eventIndex)" }
}

/// A net clip: a whole analysed session, or one ball in it.
struct NetClipRef: Codable, Hashable, Sendable, Identifiable {
    var sessionID: String
    /// The ball (`CRContract.Delivery.id`), or nil for the whole session.
    var deliveryID: String?

    var id: String { deliveryID.map { "\(sessionID)/\($0)" } ?? sessionID }

    init(sessionID: String, deliveryID: String? = nil) {
        self.sessionID = sessionID
        self.deliveryID = deliveryID
    }
}

/// The clips linked to one dismissal.
struct DismissalLinkRecord: Codable, Hashable, Sendable, Identifiable {
    var key: DismissalKey
    /// Who was out when the clips were linked (a `PlayerID` raw value). The clips are of this
    /// batter, so if an edit later says someone else was out, they are not moved to that player.
    var batterID: String
    /// How they were out when the clips were linked, so the profile can say when an edit changed it.
    var kindWhenLinked: DismissalKind
    var clips: [NetClipRef]
    var updatedAt: Date

    var id: String { Self.id(key, batterID) }

    static func id(_ key: DismissalKey, _ batterID: String) -> String { "\(key.storageKey)#\(batterID)" }
}

/// Dismissal links, **on this phone only** (a small JSON file next to the other stores; not part
/// of the match JSON, QR snapshots, backups' match files or cloud sync). Cloud sync of links is a
/// later follow-up for Platform (Leo).
///
/// Links are only removed when someone removes them. When an edit removes a dismissal (or the
/// match is deleted), its links stay here and the profile lists them as "dismissal removed".
@Observable
final class DismissalLinkStore {
    /// The app's store, in `DataLocation.folder` (the test sandbox under `-uiTesting`).
    static let shared = DismissalLinkStore()

    private(set) var records: [String: DismissalLinkRecord] = [:]
    /// Set when the file couldn't be written; the last change is kept in memory.
    private(set) var saveError: String?

    @ObservationIgnored let url: URL

    private struct File: Codable {
        var version: Int
        var links: [DismissalLinkRecord]
    }

    init(root: URL? = nil) {
        let dir = root ?? DataLocation.folder.appendingPathComponent("Dismissals", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("dismissal-links.json")
        if let data = try? Data(contentsOf: url), let file = try? Self.decoder.decode(File.self, from: data) {
            records = Dictionary(file.links.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        }
    }

    /// Records are per dismissal *and* batter: if an edit says someone else was out on that ball,
    /// links made for them never overwrite the first batter's.
    func record(for key: DismissalKey, batter: PlayerID) -> DismissalLinkRecord? {
        records[DismissalLinkRecord.id(key, batter.rawValue)]
    }

    func clips(for key: DismissalKey, batter: PlayerID) -> [NetClipRef] { record(for: key, batter: batter)?.clips ?? [] }

    /// Every record whose clips are of `batterID`, whatever has happened to the dismissal since.
    func records(forBatter batterID: String) -> [DismissalLinkRecord] {
        records.values.filter { $0.batterID == batterID }.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Replaces the clips linked to `key` (duplicates dropped, order kept). An empty list removes
    /// the record.
    func setClips(_ clips: [NetClipRef], for key: DismissalKey, batter: PlayerID, kind: DismissalKind, now: Date = Date()) {
        var seen = Set<NetClipRef>()
        let unique = clips.filter { seen.insert($0).inserted }
        let id = DismissalLinkRecord.id(key, batter.rawValue)
        if unique.isEmpty {
            records.removeValue(forKey: id)
        } else {
            records[id] = DismissalLinkRecord(key: key, batterID: batter.rawValue, kindWhenLinked: kind,
                                                          clips: unique, updatedAt: now)
        }
        save()
    }

    /// Unlinks one clip from `batter`'s dismissal at `key`.
    func remove(_ clip: NetClipRef, from key: DismissalKey, batter: PlayerID, now: Date = Date()) {
        let id = DismissalLinkRecord.id(key, batter.rawValue)
        guard var record = records[id] else { return }
        record.clips.removeAll { $0 == clip }
        record.updatedAt = now
        if record.clips.isEmpty { records.removeValue(forKey: id) } else { records[id] = record }
        save()
    }

    /// Unlinks every clip of one record (e.g. after an edit removed the dismissal).
    func removeLinks(_ record: DismissalLinkRecord) {
        guard records.removeValue(forKey: record.id) != nil else { return }
        save()
    }

    /// Removes every link (deleting all data on this phone).
    func removeAll() {
        records = [:]
        save()
    }

    private func save() {
        do {
            let file = File(version: 1, links: records.values.sorted { $0.id < $1.id })
            try Self.encoder.encode(file).write(to: url, options: .atomic)
            saveError = nil
        } catch {
            saveError = "Links couldn't be saved on this phone: \(error.localizedDescription)"
        }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
