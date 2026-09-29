import Foundation
import Observation
import CRScoring

/// Who may score which match **on this phone**, beyond the match's own roles.
///
/// V1 has no server, so a match received as a read-only snapshot, or handed over to another
/// phone, is marked here (a small local file, not part of the match JSON). Nothing stops a
/// second phone scoring the same match; the UI says so. See docs/SOCIAL.md, Roles and QR.
@Observable
final class MatchAccessStore {
    enum Access: String, Codable {
        /// Imported from a match QR: a snapshot to read, not to score.
        case snapshot
        /// This phone showed a handover QR and gave scoring away.
        case handedOver
        /// Scoring was handed to this phone.
        case receivedHandover
    }

    struct Entry: Codable, Hashable {
        var access: Access
        var since: Date
    }

    private(set) var entries: [String: Entry] = [:]

    @ObservationIgnored private let url: URL

    init(root: URL? = nil) {
        let dir = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CrickRoutes/Sharing", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("match-access.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let decoded = try? decoder.decode([String: Entry].self, from: data) {
            entries = decoded
        }
    }

    func access(_ matchID: String) -> Access? { entries[matchID]?.access }

    /// Snapshots and handed-over matches are view only here.
    func isViewOnly(_ matchID: String) -> Bool {
        switch access(matchID) {
        case .snapshot, .handedOver: true
        case .receivedHandover, nil: false
        }
    }

    func set(_ access: Access?, for matchID: String) {
        if let access { entries[matchID] = Entry(access: access, since: Date()) } else { entries.removeValue(forKey: matchID) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try? encoder.encode(entries).write(to: url, options: .atomic)
    }
}
