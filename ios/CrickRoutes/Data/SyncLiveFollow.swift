import Foundation
import os
import Observation
import CRScoring

/// The live score of a match someone shared a link to (decision #7), on this phone.
///
/// Snapshot listeners on the match, its events (ordered by `seq`) and its line-up; every change
/// replays the event log through `CRScoring`, so the score here is worked out exactly as on the
/// scorer's phone, and it updates ball by ball. (A QR snapshot only ever shows the moment it
/// was shared.) Names come from the line-up: juniors by initials. Reads work signed in or not,
/// while the link is live; when it expires or is switched off, the rules stop the reads and the
/// feed says so.
@MainActor
@Observable
final class LiveMatchFeed: Identifiable {
    enum Phase: Equatable {
        case loading
        case live
        /// Expired, switched off, or no such match: the rules don't say which.
        case unavailable
        case failed(String)
    }

    let cloudMatchID: String
    var id: String { cloudMatchID }
    private(set) var phase: Phase = .loading
    private(set) var match: Match?
    private(set) var state: MatchState?
    /// When the link stops working (nil if the link is off but this account is a member).
    private(set) var expiresAt: Date?
    private(set) var updatedAt: Date?

    @ObservationIgnored private let remote: SyncRemote
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var doc: CloudFields?
    @ObservationIgnored private var lineup: [String: CloudFields] = [:]
    @ObservationIgnored private var events: [RemoteEvent] = []
    @ObservationIgnored private var listeners: [SyncListener] = []

    init(cloudMatchID: String, remote: SyncRemote, now: @escaping () -> Date = Date.init) {
        self.cloudMatchID = cloudMatchID
        self.remote = remote
        self.now = now
    }

    var title: String? { match?.title ?? doc?["title"]?.string }

    /// The link's expiry has passed (the listeners will also be refused on the next change).
    var isExpired: Bool { expiresAt.map { $0 <= now() } ?? false }

    func start() {
        guard listeners.isEmpty else { return }
        listeners.append(remote.listen(document: SyncPaths.match(cloudMatchID)) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let fields):
                guard let fields else { return self.end(.unavailable) }
                self.doc = fields
                let follow = fields["follow"]
                self.expiresAt = follow?["enabled"]?.bool == true ? follow?["expiresAt"]?.date : nil
                self.rebuild()
            case .failure(let error):
                if error == .permissionDenied || error == .notFound {
                    // Expected when a link expires or is turned off: the rules stop the reads.
                    CloudLog.follow.debug("Live match unavailable (link expired, off, or no such match)")
                    self.end(.unavailable)
                } else {
                    CloudLog.follow.error("Live match listener failed: \(String(describing: error), privacy: .public)")
                    self.end(.failed("\(error)"))
                }
            }
        })
        listeners.append(remote.listen(collection: SyncPaths.events(cloudMatchID), orderBy: "seq") { [weak self] result in
            guard let self else { return }
            if case .success(let docs) = result {
                self.events = docs.compactMap { try? RemoteEvent(fields: $0.fields) }
                self.rebuild()
            }
        })
        listeners.append(remote.listen(collection: SyncPaths.lineup(cloudMatchID), orderBy: nil) { [weak self] result in
            guard let self else { return }
            if case .success(let docs) = result {
                self.lineup = Dictionary(docs.map { ($0.id, $0.fields) }, uniquingKeysWith: { a, _ in a })
                self.rebuild()
            }
        })
    }

    func stop() {
        listeners.forEach { $0.cancel() }
        listeners = []
    }

    private func end(_ phase: Phase) {
        self.phase = phase
        if phase == .unavailable { stop() }
    }

    private func rebuild() {
        guard let doc else { return }
        let cloudSeq = doc["lastSeq"]?.int ?? 0
        let ordered = RemoteEvent.contiguous(events)
        // Wait until the events the match document counts have all arrived.
        guard ordered.count >= cloudSeq else { return }
        do {
            let rebuilt = try SyncRebuild.match(doc: doc, lineup: lineup, events: RemoteOp.replay(ordered.prefix(cloudSeq).map(\.op)))
            match = rebuilt
            state = try rebuilt.state()
            phase = .live
            updatedAt = now()
        } catch {
            CloudLog.follow.error("Live match couldn't be rebuilt from \(ordered.count, privacy: .public) events: \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
            phase = .failed("This match's events couldn't be read.")
        }
    }
}

/// Live matches this phone follows through a link, newest first. Saved as
/// `Sync/following.json`; not tied to an account (following needs no sign-in).
@MainActor
@Observable
final class FollowList {
    struct Entry: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var addedAt: Date
    }

    private(set) var entries: [Entry] = []
    @ObservationIgnored private let url: URL

    init(root: URL? = nil) {
        let dir = (root ?? DataLocation.folder).appendingPathComponent("Sync", isDirectory: true)
        url = dir.appendingPathComponent("following.json")
        if let data = try? Data(contentsOf: url), let decoded = try? Self.decoder.decode([Entry].self, from: data) {
            entries = decoded
        }
    }

    func add(_ cloudMatchID: String, title: String, now: Date = Date()) {
        if let i = entries.firstIndex(where: { $0.id == cloudMatchID }) {
            entries[i].title = title
        } else {
            entries.insert(Entry(id: cloudMatchID, title: title, addedAt: now), at: 0)
        }
        save()
    }

    func rename(_ cloudMatchID: String, title: String) {
        guard let i = entries.firstIndex(where: { $0.id == cloudMatchID }), entries[i].title != title else { return }
        entries[i].title = title
        save()
    }

    func remove(_ cloudMatchID: String) {
        entries.removeAll { $0.id == cloudMatchID }
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder.encode(entries).write(to: url, options: .atomic)
        } catch {
            CloudLog.follow.error("Following list couldn't be saved: \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
        }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
