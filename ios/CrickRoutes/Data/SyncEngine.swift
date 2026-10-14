import Foundation
import os
import Observation
import UIKit
import CRContract
import CRScoring

/// Cloud sync (stream M, Leo): mirrors the phone's teams, players and matches to Firestore and
/// pulls back the matches the user owns or scores. docs/FIREBASE.md "Sync" explains the model.
///
/// - **The phone is the source of truth.** Sync watches `ScoringStore` (it doesn't change how
///   scoring saves) and the signed-in account, works out what changed since it last looked, and
///   queues it in a saved outbox (`SyncState`). The outbox drains in order whenever there's a
///   connection; offline changes wait.
/// - **Idempotent.** Documents are written whole with stable ids; events carry a
///   `clientEventID`. If an answer gets lost, the retry finds its own write and moves on.
/// - **One scorer writes at a time.** Each event goes in one batch with the match's `lastSeq`
///   bump, so the rules refuse a second phone writing the same number. On a refusal sync re-reads
///   `lastSeq`: if the event there is its own, it carries on; if another phone's, it stops
///   syncing that match and reports a conflict for the user to settle (`resolve`).
@MainActor
@Observable
final class CloudSyncService: SyncService {
    let isAvailable = true
    private(set) var status: SyncStatus = .signedOut
    private(set) var conflicts: [SyncConflict] = []
    let following: FollowList
    /// Bumped when a live link changes, so views showing one refresh.
    private(set) var linksVersion = 0

    @ObservationIgnored let remote: SyncRemote
    @ObservationIgnored let scoring: ScoringStore
    @ObservationIgnored let connectivity: SyncConnectivity
    @ObservationIgnored var privacy = SyncPrivacy.default
    @ObservationIgnored var now: () -> Date = Date.init
    /// How long one cloud call may take before it counts as "offline" (it's retried later).
    @ObservationIgnored var operationTimeout: Duration = .seconds(30)
    /// Failed attempts before an operation is given up on (and reported).
    @ObservationIgnored var maxAttempts = 3

    @ObservationIgnored private let identity: () -> SyncIdentity?
    @ObservationIgnored private let accounts: () -> SyncAccountMap
    @ObservationIgnored private let excluded: (String) -> Bool
    @ObservationIgnored private let root: URL
    @ObservationIgnored private var state: SyncState?
    @ObservationIgnored private var store: SyncStateStore?
    /// `ScoringStore.revision(of:)` when each match was last looked at, so a ball only diffs its
    /// own match.
    @ObservationIgnored private var seenRevisions: [String: Int] = [:]
    /// Users whose cloud matches were already pulled this launch.
    @ObservationIgnored private var pulled: Set<String> = []
    @ObservationIgnored private var passTask: Task<Void, Never>?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var againPull = false
    @ObservationIgnored private var suspendedUID: String?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(remote: SyncRemote, scoring: ScoringStore, identity: @escaping () -> SyncIdentity?,
         accounts: @escaping () -> SyncAccountMap = { SyncAccountMap(links: [:]) },
         excluded: @escaping (String) -> Bool = { _ in false },
         connectivity: SyncConnectivity, root: URL? = nil, following: FollowList? = nil) {
        self.remote = remote
        self.scoring = scoring
        self.identity = identity
        self.accounts = accounts
        self.excluded = excluded
        self.connectivity = connectivity
        self.root = root ?? DataLocation.folder
        self.following = following ?? FollowList(root: root)
    }

    /// Starts watching the stores, the account and the network. Tests drive `syncNow()` instead.
    func start() {
        observe()
        connectivity.onChange = { [weak self] in self?.requestPass() }
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.requestPass(pull: true) }
        })
        requestPass(pull: true)
    }

    private func observe() {
        withObservationTracking {
            _ = identity()
            _ = scoring.matches
            _ = scoring.teams
            _ = scoring.players
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.observe()
                self?.requestPass(delay: .milliseconds(300))
            }
        }
    }

    // MARK: Passes

    func syncNow() async {
        await requestPass(pull: true).value
    }

    /// Runs a sync pass, or asks the running one to go again. Passes never overlap.
    @discardableResult
    func requestPass(pull: Bool = false, delay: Duration? = nil) -> Task<Void, Never> {
        if pull { againPull = true }
        if let passTask {
            again = true
            return passTask
        }
        let task = Task { @MainActor [weak self] in
            if let delay { try? await Task.sleep(for: delay) }
            await self?.runPasses()
        }
        passTask = task
        return task
    }

    private func runPasses() async {
        repeat {
            again = false
            let pull = againPull
            againPull = false
            await pass(pull: pull)
        } while again
        passTask = nil
    }

    private func pass(pull: Bool) async {
        guard let id = identity(), id.uid != suspendedUID else {
            unload()
            status = suspendedUID == nil ? .signedOut : status
            return
        }
        load(uid: id.uid)
        enqueueLocalChanges(id)
        guard connectivity.isOnline else { return updateStatus() }
        status = .syncing(pending: state?.outbox.count ?? 0)
        var done = await drain(id)
        if done, pull || !pulled.contains(id.uid) {
            if await pullRemote(id) { pulled.insert(id.uid) }
            enqueueLocalChanges(id)
            done = await drain(id)
        }
        if done, state?.uid == id.uid, state?.outbox.isEmpty == true {
            state?.lastSyncedAt = now()
            state?.lastError = nil
        }
        saveMain()
        updateStatus()
    }

    private func load(uid: String) {
        guard state?.uid != uid else { return }
        let store = SyncStateStore(root: root, uid: uid)
        self.store = store
        state = store.load(uid: uid)
        seenRevisions = [:]
        refreshConflicts()
    }

    private func unload() {
        state = nil
        store = nil
        seenRevisions = [:]
        conflicts = []
    }

    private func updateStatus() {
        guard let s = state else {
            status = identity() == nil ? .signedOut : status
            return
        }
        let pending = s.outbox.count
        let failures = s.matches.values.compactMap(\.failure)
        if !connectivity.isOnline {
            status = .waitingForConnection(pending: pending)
        } else if let error = s.lastError {
            status = .problem(error, pending: pending)
        } else if let failure = failures.first {
            status = .problem(failures.count == 1 ? failure : "\(failures.count) matches couldn't be uploaded. \(failure)", pending: pending)
        } else if pending > 0 || s.lastSyncedAt == nil {
            status = .syncing(pending: pending)
        } else if let at = s.lastSyncedAt {
            status = .synced(at)
        }
    }

    // MARK: Local changes → outbox

    /// Compares the stores with what was last queued and queues the differences.
    func enqueueLocalChanges(_ id: SyncIdentity) {
        guard var s = state, s.uid == id.uid else { return }
        let uid = id.uid
        var touched: Set<String> = []

        let user = SyncDocuments.user(id.account)
        let userPrint = SyncDocuments.fingerprint(user)
        if userPrint != s.userFingerprint {
            s.enqueue(.writes([.set(SyncPaths.user(uid), user, merge: true)], matchID: nil))
            s.userFingerprint = userPrint
        }
        let contact = SyncDocuments.contact(id.account)
        let contactPrint = contact.map(SyncDocuments.fingerprint) ?? ""
        if contactPrint != (s.contactFingerprint ?? "") {
            s.enqueue(.writes([contact.map { .set(SyncPaths.contact(uid), $0, merge: false) } ?? .delete(SyncPaths.contact(uid))], matchID: nil))
            s.contactFingerprint = contactPrint
        }

        var roster: [SyncWrite] = []
        for team in scoring.teams {
            let fields = SyncDocuments.team(team, uid: uid)
            let print = SyncDocuments.fingerprint(fields)
            guard s.teams[team.id.rawValue] != print else { continue }
            roster.append(.set(SyncPaths.team(SyncIDs.rosterDocID(uid: uid, localID: team.id.rawValue)), fields, merge: false))
            s.teams[team.id.rawValue] = print
            s.deletedTeams.remove(team.id.rawValue)
        }
        for teamID in s.teams.keys.sorted() where scoring.team(TeamID(teamID)) == nil {
            roster.append(.delete(SyncPaths.team(SyncIDs.rosterDocID(uid: uid, localID: teamID))))
            s.teams[teamID] = nil
            s.deletedTeams.insert(teamID)
        }
        for player in scoring.players {
            let fields = SyncDocuments.player(player, uid: uid, privacy: privacy)
            let print = SyncDocuments.fingerprint(fields)
            guard s.players[player.id.rawValue] != print else { continue }
            roster.append(.set(SyncPaths.player(SyncIDs.rosterDocID(uid: uid, localID: player.id.rawValue)), fields, merge: false))
            s.players[player.id.rawValue] = print
            s.deletedPlayers.remove(player.id.rawValue)
        }
        for playerID in s.players.keys.sorted() where scoring.player(PlayerID(playerID)) == nil {
            roster.append(.delete(SyncPaths.player(SyncIDs.rosterDocID(uid: uid, localID: playerID))))
            s.players[playerID] = nil
            s.deletedPlayers.insert(playerID)
        }
        for chunk in stride(from: 0, to: roster.count, by: 400) {
            s.enqueue(.writes(Array(roster[chunk..<min(chunk + 400, roster.count)]), matchID: nil))
        }

        let map = accounts()
        for match in scoring.matches {
            let matchID = match.id
            let revision = scoring.revision(of: matchID)
            if s.matches[matchID] != nil, seenRevisions[matchID] == revision { continue }
            seenRevisions[matchID] = revision
            if var record = s.matches[matchID] {
                guard record.conflict == nil, record.failure == nil else { continue }
                if record.role == .owner { queueDetails(match, &record, &s, id: id, map: map, isNew: false) }
                queueEvents(match, &record, &s)
                s.matches[matchID] = record
                touched.insert(matchID)
            } else if !excluded(matchID), owns(match, id) {
                var record = MatchSyncRecord(cloudID: SyncIDs.newMatchID(), role: .owner)
                guard queueDetails(match, &record, &s, id: id, map: map, isNew: true) else { continue }
                queueEvents(match, &record, &s)
                s.matches[matchID] = record
                touched.insert(matchID)
            }
        }
        for (matchID, record) in s.matches where scoring.match(matchID) == nil {
            s.outbox.removeAll { $0.matchID == matchID }
            if record.role == .owner {
                s.enqueue(.deleteMatch(cloudID: record.cloudID, lineup: record.lineup.keys.sorted()))
                s.deletedCloudMatches.insert(record.cloudID)
            }
            s.matches[matchID] = nil
            seenRevisions[matchID] = nil
            touched.insert(matchID)
        }

        state = s
        saveMain()
        for matchID in touched { saveRecord(matchID) }
        refreshConflicts()
    }

    /// The signed-in account owns `match` (or nobody does: scored as a guest on this phone).
    private func owns(_ match: Match, _ id: SyncIdentity) -> Bool {
        guard let owner = match.config.ownerAccountID else { return true }
        return owner == id.account.id.rawValue
    }

    /// Queues the match document (created the first time) and its line-up, if they changed.
    @discardableResult
    private func queueDetails(_ match: Match, _ record: inout MatchSyncRecord, _ s: inout SyncState,
                              id: SyncIdentity, map: SyncAccountMap, isNew: Bool) -> Bool {
        guard let details = try? SyncDocuments.matchDetails(match, state: scoring.state(of: match), ownerUID: id.uid, accounts: map) else {
            return false
        }
        let print = SyncDocuments.fingerprint(details)
        if isNew {
            s.enqueue(.createMatch(matchID: match.id, cloudID: record.cloudID, fields: SyncDocuments.newMatch(details)))
        } else if print != record.detailsFingerprint {
            s.enqueue(.writes([.update(SyncPaths.match(record.cloudID), details)], matchID: match.id))
        }
        record.detailsFingerprint = print

        var writes: [SyncWrite] = []
        let lineup = SyncDocuments.lineup(match, privacy: privacy)
        for (playerID, fields) in lineup.sorted(by: { $0.key < $1.key }) {
            let print = SyncDocuments.fingerprint(fields)
            guard record.lineup[playerID] != print else { continue }
            writes.append(.set(SyncPaths.lineup(record.cloudID, playerID), fields, merge: false))
            record.lineup[playerID] = print
        }
        for playerID in record.lineup.keys.sorted() where lineup[playerID] == nil {
            writes.append(.delete(SyncPaths.lineup(record.cloudID, playerID)))
            record.lineup[playerID] = nil
        }
        if !writes.isEmpty { s.enqueue(.writes(writes, matchID: match.id)) }
        return true
    }

    private func queueEvents(_ match: Match, _ record: inout MatchSyncRecord, _ s: inout SyncState) {
        for op in RemoteOp.diff(from: record.queuedEvents, to: match.events) {
            record.queuedSeq += 1
            s.enqueue(.event(matchID: match.id, cloudID: record.cloudID, seq: record.queuedSeq, op: op,
                             clientEventID: "\(s.deviceID)-\(s.nextOpID)"))
            record.queuedEvents = op.apply(to: record.queuedEvents)
        }
    }

    // MARK: Outbox → cloud

    private enum MatchFailure: Error {
        case conflict(cloudSeq: Int)
        case failed(String)
    }

    /// Sends queued operations in order. True when the outbox is empty.
    private func drain(_ id: SyncIdentity) async -> Bool {
        while let op = state?.outbox.first {
            guard identity()?.uid == id.uid, id.uid != suspendedUID, connectivity.isOnline else { return false }
            do {
                try await withTimeout { try await self.perform(op, uid: id.uid) }
                state?.outbox.removeAll { $0.id == op.id }
                saveMain()
            } catch let failure as MatchFailure {
                guard let matchID = op.matchID, var record = state?.matches[matchID] else {
                    state?.outbox.removeAll { $0.id == op.id }
                    continue
                }
                switch failure {
                case .conflict(let cloudSeq):
                    let phoneSeq = record.remoteSeq
                    CloudLog.sync.notice("Match \(matchID, privacy: .private): another phone wrote first (cloud at seq \(cloudSeq, privacy: .public), this phone at \(phoneSeq, privacy: .public)). Paused for the user to settle.")
                    record.conflict = SyncConflict(matchID: matchID, cloudID: record.cloudID,
                                                   title: scoring.match(matchID)?.title ?? "A match", cloudSeq: cloudSeq,
                                                   unsent: max(1, record.queuedSeq - record.remoteSeq), foundAt: now())
                case .failed(let reason):
                    // `reason` is the app's own sentence, with no names in it.
                    CloudLog.sync.error("Match \(matchID, privacy: .private) stopped syncing (\(Self.kindName(op), privacy: .public)): \(reason, privacy: .public)")
                    record.failure = reason
                }
                state?.outbox.removeAll { $0.matchID == matchID }
                state?.matches[matchID] = record
                saveMain()
                saveRecord(matchID)
                refreshConflicts()
            } catch {
                let remoteError = SyncRemoteError.map(error)
                if remoteError == .offline {
                    CloudLog.sync.debug("Offline while sending \(Self.kindName(op), privacy: .public); \(self.state?.outbox.count ?? 0, privacy: .public) change(s) wait")
                    return false
                }
                guard let i = state?.outbox.firstIndex(where: { $0.id == op.id }) else { continue }
                state?.outbox[i].attempts += 1
                let attempts = state?.outbox[i].attempts ?? 0
                CloudLog.sync.error("Sending \(Self.kindName(op), privacy: .public) failed (attempt \(attempts, privacy: .public) of \(self.maxAttempts, privacy: .public)): \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
                if attempts >= maxAttempts {
                    // Give up on this one so the rest can go; say so.
                    state?.outbox.remove(at: i)
                    if let matchID = op.matchID, state?.matches[matchID] != nil {
                        state?.matches[matchID]?.failure = "\(scoring.match(matchID)?.title ?? "A match") couldn't be uploaded. It's safe on this phone."
                        state?.outbox.removeAll { $0.matchID == matchID }
                        saveRecord(matchID)
                    } else {
                        state?.lastError = "A change couldn't be uploaded. Everything is still on this phone."
                    }
                    saveMain()
                    continue
                }
                state?.lastError = "Couldn't reach the cloud. Your changes are saved on this phone and will be retried."
                saveMain()
                return false
            }
        }
        return true
    }

    /// What an outbox entry is, for the log: no ids, names or paths.
    nonisolated private static func kindName(_ op: SyncOp) -> String {
        switch op.kind {
        case .writes(let writes, _): "\(writes.count) write(s)"
        case .createMatch: "match creation"
        case .event(_, _, let seq, let remoteOp, _): "event \(seq) (\(remoteOp.type))"
        case .deleteMatch: "match deletion"
        }
    }

    private func perform(_ op: SyncOp, uid: String) async throws {
        switch op.kind {
        case .writes(let writes, _):
            try await remote.commit(writes)

        case .createMatch(_, let cloudID, let fields):
            do {
                try await remote.commit([.set(SyncPaths.match(cloudID), fields, merge: false)])
            } catch where SyncRemoteError.map(error) == .permissionDenied {
                // An earlier try may have created it and lost the answer: update it instead.
                var details = fields
                details["lastSeq"] = nil
                details["createdAt"] = nil
                do { try await remote.commit([.update(SyncPaths.match(cloudID), details)]) } catch where SyncRemoteError.map(error) == .permissionDenied {
                    throw MatchFailure.failed("A match couldn't be uploaded: the cloud refused it.")
                }
            }

        case .event(let matchID, let cloudID, let seq, let remoteOp, let clientEventID):
            try await append(matchID: matchID, cloudID: cloudID, seq: seq, op: remoteOp, clientEventID: clientEventID, uid: uid)

        case .deleteMatch(let cloudID, let lineup):
            let doc: CloudFields?
            do { doc = try await remote.get(SyncPaths.match(cloudID)) } catch {
                // Already gone (a missing match reads as "denied" under the rules).
                if [.permissionDenied, .notFound].contains(SyncRemoteError.map(error)) { return }
                throw error
            }
            guard doc != nil else { return }
            let remoteLineup = (try? await remote.list(SyncPaths.lineup(cloudID), orderBy: nil).map(\.id)) ?? []
            let players = Set(lineup + remoteLineup).sorted()
            try await remote.commit(players.map { .delete(SyncPaths.lineup(cloudID, $0)) } + [.delete(SyncPaths.match(cloudID))])
        }
    }

    /// Event `seq` and the `lastSeq` bump (with the web summary), in one batch.
    private func append(matchID: String, cloudID: String, seq: Int, op: RemoteOp, clientEventID: String, uid: String) async throws {
        guard let record = state?.matches[matchID] else { return }
        let after = op.apply(to: record.remoteEvents)
        let writes: [SyncWrite] = [
            .set(SyncPaths.event(cloudID, seq), try RemoteEvent.fields(seq: seq, op: op, author: uid, clientEventID: clientEventID), merge: false),
            .update(SyncPaths.match(cloudID), ["lastSeq": .int(seq), "updatedAt": .serverTime, "summary": summary(matchID, events: after, seq: seq)]),
        ]
        do {
            try await remote.commit(writes)
        } catch where SyncRemoteError.map(error) == .permissionDenied {
            // Refused: re-read lastSeq to find out why.
            let doc: CloudFields?
            do { doc = try await remote.get(SyncPaths.match(cloudID)) } catch where SyncRemoteError.map(error) == .permissionDenied {
                throw MatchFailure.failed(record.role == .owner
                    ? "A match is no longer in the cloud, so its new balls can't be uploaded. It's safe on this phone."
                    : "This account can't add balls to a match in the cloud any more (were you removed as a scorer?). It's safe on this phone.")
            }
            guard let cloudSeq = doc?["lastSeq"]?.int else { throw MatchFailure.failed("A match is no longer in the cloud. It's safe on this phone.") }
            if cloudSeq >= seq {
                // Something is already at our number. Ours (an answer that got lost) is fine.
                let existing = try await remote.get(SyncPaths.event(cloudID, seq))
                guard existing?["clientEventID"]?.string == clientEventID else { throw MatchFailure.conflict(cloudSeq: cloudSeq) }
            } else if cloudSeq == seq - 1 {
                // Nobody else wrote: try once more, then give up on this match.
                do { try await remote.commit(writes) } catch where SyncRemoteError.map(error) == .permissionDenied {
                    throw MatchFailure.failed("This account can't add balls to a match in the cloud any more (were you removed as a scorer?). It's safe on this phone.")
                }
            } else {
                throw MatchFailure.conflict(cloudSeq: cloudSeq)
            }
        }
        // Apply once, even if a slow earlier attempt finished too.
        guard var current = state?.matches[matchID], current.remoteSeq == seq - 1 else { return }
        current.remoteEvents = after
        current.remoteSeq = seq
        state?.matches[matchID] = current
        saveRecord(matchID)
    }

    /// The web page's score after `events` (the phone's own replay, so it can't disagree).
    private func summary(_ matchID: String, events: [MatchEvent], seq: Int) -> CloudValue {
        guard let local = scoring.match(matchID) else { return .map(["v": .int(SyncSummary.version), "seq": .int(seq), "status": .string("unreadable")]) }
        if local.events == events { return SyncSummary.fields(local, seq: seq) }
        guard let match = try? Match(config: local.config, teams: local.teams, players: local.players, recording: events) else {
            return .map(["v": .int(SyncSummary.version), "seq": .int(seq), "status": .string("unreadable")])
        }
        return SyncSummary.fields(match, seq: seq)
    }

    // MARK: Cloud → phone

    /// Brings in matches (and roster entries) this user has in the cloud but this phone doesn't,
    /// and catches up matches another phone moved on.
    private func pullRemote(_ id: SyncIdentity) async -> Bool {
        do {
            let me = CloudValue.string(id.uid)
            var docs: [String: CloudFields] = [:]
            for doc in try await remote.query("matches", .equals("ownerAccountID", me)) { docs[doc.id] = doc.fields }
            for doc in try await remote.query("matches", .arrayContains("scorerAccountIDs", me)) { docs[doc.id] = doc.fields }
            let players = try await remote.query("players", .equals("ownerAccountID", me))
            let teams = try await remote.query("teams", .equals("ownerAccountID", me))
            guard identity()?.uid == id.uid else { return false }
            importRoster(players: players, teams: teams, uid: id.uid)
            var names: [String: String] = [:]
            for doc in players {
                if let local = doc.fields["localID"]?.string, let name = doc.fields["displayName"]?.string { names[local] = name }
            }
            for (cloudID, doc) in docs.sorted(by: { $0.key < $1.key }) {
                guard identity()?.uid == id.uid else { return false }
                try await pullMatch(cloudID: cloudID, doc: doc, id: id, names: names)
            }
            return true
        } catch {
            if SyncRemoteError.map(error) != .offline {
                CloudLog.sync.error("Pull from the cloud failed: \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
                state?.lastError = "Couldn't check the cloud for your other matches. It'll try again."
            }
            return false
        }
    }

    private func importRoster(players: [CloudDoc], teams: [CloudDoc], uid: String) {
        guard var s = state else { return }
        for doc in players {
            guard let localID = doc.fields["localID"]?.string, scoring.player(PlayerID(localID)) == nil,
                  s.players[localID] == nil, !s.deletedPlayers.contains(localID),
                  let name = doc.fields["displayName"]?.string else { continue }
            let player = ScoringPlayer(id: PlayerID(localID), name: name,
                                       role: doc.fields["role"]?.string.flatMap(PlayerRole.init(rawValue:)),
                                       battingHand: doc.fields["battingHand"].flatMap { try? CloudJSON.decode(BattingHandBox.self, from: .map(["v": $0])).v },
                                       bowlingStyle: doc.fields["bowlingStyle"]?.string.flatMap(BowlingStyle.init(rawValue:)))
            s.players[localID] = SyncDocuments.fingerprint(SyncDocuments.player(player, uid: uid, privacy: privacy))
            state = s
            scoring.save(player)
        }
        for doc in teams {
            guard let localID = doc.fields["localID"]?.string, scoring.team(TeamID(localID)) == nil,
                  s.teams[localID] == nil, !s.deletedTeams.contains(localID),
                  let name = doc.fields["name"]?.string else { continue }
            let team = ScoringTeam(id: TeamID(localID), name: name, shortName: doc.fields["shortName"]?.string ?? "",
                                   colorHex: doc.fields["colorHex"]?.string ?? "#888888",
                                   playerIDs: (doc.fields["playerIDs"]?.array ?? []).compactMap(\.string).map { PlayerID($0) })
            s.teams[localID] = SyncDocuments.fingerprint(SyncDocuments.team(team, uid: uid))
            state = s
            scoring.save(team)
        }
        state = s
        saveMain()
    }

    private func events(of cloudID: String) async throws -> [RemoteEvent] {
        try await remote.list(SyncPaths.events(cloudID), orderBy: "seq").map { try RemoteEvent(fields: $0.fields) }
    }

    private func pullMatch(cloudID: String, doc: CloudFields, id: SyncIdentity, names: [String: String]) async throws {
        let cloudSeq = doc["lastSeq"]?.int ?? 0
        let isOwner = doc["ownerAccountID"]?.string == id.uid

        if let (matchID, record) = state?.record(cloudID: cloudID) {
            // Known here: catch up if another phone moved it on and this phone has nothing unsent.
            guard record.conflict == nil, record.failure == nil, !record.hasPendingEvents, cloudSeq > record.remoteSeq,
                  let local = scoring.match(matchID) else { return }
            let newer = RemoteEvent.contiguous(try await events(of: cloudID), after: record.remoteSeq)
            guard newer.last?.seq == cloudSeq, let latest = state?.matches[matchID], !latest.hasPendingEvents else { return }
            let revision = scoring.revision(of: matchID)
            let caughtUp = RemoteOp.replay(newer.map(\.op), from: local.events)
            let rebuilt = try Match(config: local.config, teams: local.teams, players: local.players, recording: caughtUp)
            guard scoring.save(rebuilt, ifRevision: revision) != nil else { return }  // scored meanwhile: next pass
            var updated = latest
            updated.queuedEvents = caughtUp
            updated.remoteEvents = caughtUp
            updated.queuedSeq = cloudSeq
            updated.remoteSeq = cloudSeq
            state?.matches[matchID] = updated
            seenRevisions[matchID] = scoring.revision(of: matchID)
            saveRecord(matchID)
            return
        }
        guard state?.deletedCloudMatches.contains(cloudID) == false else { return }

        let list = RemoteEvent.contiguous(try await events(of: cloudID))
        guard list.count == cloudSeq else { return }  // still arriving; next time
        let remoteEvents = RemoteOp.replay(list.map(\.op))
        let lineup = Dictionary(try await remote.list(SyncPaths.lineup(cloudID), orderBy: nil).map { ($0.id, $0.fields) },
                                uniquingKeysWith: { a, _ in a })
        let rebuilt = try SyncRebuild.match(doc: doc, lineup: lineup, events: remoteEvents,
                                            names: isOwner ? names : [:], accounts: accounts())
        guard state?.uid == id.uid else { return }
        var record = MatchSyncRecord(cloudID: cloudID, role: isOwner ? .owner : .scorer)
        record.queuedSeq = cloudSeq
        record.remoteSeq = cloudSeq

        if let local = scoring.match(rebuilt.id) {
            // Already on this phone (e.g. its sync state was lost): link the two copies.
            let normalised = local.events.map(Self.normalised)
            if normalised.starts(with: remoteEvents.map(Self.normalised)) {
                let shared = Array(local.events.prefix(remoteEvents.count))
                record.queuedEvents = shared
                record.remoteEvents = shared
            } else {
                record.queuedEvents = remoteEvents
                record.remoteEvents = remoteEvents
                record.conflict = SyncConflict(matchID: local.id, cloudID: cloudID, title: local.title, cloudSeq: cloudSeq,
                                               unsent: max(1, local.events.count - remoteEvents.count), foundAt: now())
            }
            seenRevisions[local.id] = nil
        } else {
            record.queuedEvents = remoteEvents
            record.remoteEvents = remoteEvents
            if isOwner, let details = try? SyncDocuments.matchDetails(rebuilt, state: try? rebuilt.state(), ownerUID: id.uid, accounts: accounts()) {
                record.detailsFingerprint = SyncDocuments.fingerprint(details)
                record.lineup = SyncDocuments.lineup(rebuilt, privacy: privacy).mapValues(SyncDocuments.fingerprint)
            }
            scoring.save(rebuilt)
            seenRevisions[rebuilt.id] = scoring.revision(of: rebuilt.id)
        }
        state?.matches[rebuilt.id] = record
        saveRecord(rebuilt.id)
        refreshConflicts()
    }

    /// An event as the cloud stores it (a correction's name becomes initials).
    private static func normalised(_ event: MatchEvent) -> MatchEvent {
        guard case .correction = event, let fields = try? RemoteOp.eventPayload(event),
              let back = try? CloudJSON.decode(MatchEvent.self, from: .map(fields)) else { return event }
        return back
    }

    // MARK: Conflicts

    private func refreshConflicts() {
        conflicts = (state?.matches.values.compactMap(\.conflict) ?? []).sorted { $0.foundAt < $1.foundAt }
    }

    func resolve(_ conflict: SyncConflict, keeping choice: SyncConflict.Choice) async throws {
        guard let id = identity() else { throw SyncError.signedOut }
        guard connectivity.isOnline else { throw SyncError.offline }
        guard var record = state?.matches[conflict.matchID] else { return }
        let doc: CloudFields?
        let list: [RemoteEvent]
        do {
            doc = try await remote.get(SyncPaths.match(record.cloudID))
            list = RemoteEvent.contiguous(try await events(of: record.cloudID))
        } catch {
            throw SyncRemoteError.map(error) == .offline ? SyncError.offline : SyncError.failed("\(error)")
        }
        guard let cloudSeq = doc?["lastSeq"]?.int, list.count == cloudSeq else { throw SyncError.failed("incomplete") }
        let cloudEvents = RemoteOp.replay(list.map(\.op))
        switch choice {
        case .useCloud:
            guard let local = scoring.match(conflict.matchID) else { break }
            _ = try? scoring.backUpNow()
            guard let rebuilt = try? Match(config: local.config, teams: local.teams, players: local.players, recording: cloudEvents) else {
                throw SyncError.failed("The cloud copy couldn't be read.")
            }
            scoring.save(rebuilt)
        case .keepPhone:
            break  // the next pass sends this phone's events after the cloud's (a reset if needed)
        }
        record.queuedEvents = cloudEvents
        record.remoteEvents = cloudEvents
        record.queuedSeq = cloudSeq
        record.remoteSeq = cloudSeq
        record.conflict = nil
        state?.outbox.removeAll { $0.matchID == conflict.matchID }
        state?.matches[conflict.matchID] = record
        seenRevisions[conflict.matchID] = nil
        saveRecord(conflict.matchID)
        saveMain()
        refreshConflicts()
        guard identity()?.uid == id.uid else { return }
        await syncNow()
    }

    // MARK: Live links (decision #7)

    func liveLink(for matchID: String) -> LiveLink? {
        _ = linksVersion
        guard let record = state?.matches[matchID], let until = record.liveUntil, until > now() else { return nil }
        return LiveLink(cloudMatchID: record.cloudID, url: LiveLink.url(base: remote.followBaseURL, cloudMatchID: record.cloudID), expiresAt: until)
    }

    func startLiveLink(for matchID: String, duration: TimeInterval) async throws -> LiveLink {
        guard identity() != nil else { throw SyncError.signedOut }
        guard connectivity.isOnline else { throw SyncError.offline }
        await syncNow()
        guard let record = state?.matches[matchID], record.conflict == nil, record.failure == nil,
              state?.outbox.contains(where: { $0.matchID == matchID }) == false else { throw SyncError.notUploadedYet }
        let length = min(max(duration, 60), LiveLink.maxDuration - LiveLink.clockMargin)
        let until = now().addingTimeInterval(length)
        try await setFollow(record.cloudID, ["enabled": .bool(true), "expiresAt": .date(until)])
        state?.matches[matchID]?.liveUntil = until
        saveRecord(matchID)
        linksVersion += 1
        return LiveLink(cloudMatchID: record.cloudID, url: LiveLink.url(base: remote.followBaseURL, cloudMatchID: record.cloudID), expiresAt: until)
    }

    func stopLiveLink(for matchID: String) async throws {
        guard identity() != nil else { throw SyncError.signedOut }
        guard let record = state?.matches[matchID] else { return }
        try await setFollow(record.cloudID, ["enabled": .bool(false)])
        state?.matches[matchID]?.liveUntil = nil
        saveRecord(matchID)
        linksVersion += 1
    }

    private func setFollow(_ cloudID: String, _ follow: CloudFields) async throws {
        do {
            try await withTimeout {
                try await self.remote.commit([.update(SyncPaths.match(cloudID), ["follow": .map(follow), "updatedAt": .serverTime])])
            }
        } catch {
            CloudLog.sync.error("Changing a live link failed: \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
            switch SyncRemoteError.map(error) {
            case .offline: throw SyncError.offline
            case .permissionDenied: throw SyncError.notAllowed
            default: throw SyncError.failed("\(error)")
            }
        }
    }

    // MARK: Following

    func feed(for cloudMatchID: String) -> LiveMatchFeed? {
        LiveMatchFeed(cloudMatchID: cloudMatchID, remote: remote, now: now)
    }

    // MARK: Account deletion

    /// Stops syncing while `delete` removes the cloud copy (so nothing is re-uploaded behind it),
    /// then forgets this phone's sync state. If `delete` fails, syncing carries on as before.
    func whileDeletingAccount(_ delete: () async throws -> Void) async throws {
        guard let uid = identity()?.uid else { return try await delete() }
        suspendedUID = uid
        await passTask?.value
        do {
            try await delete()
        } catch {
            suspendedUID = nil
            requestPass()
            throw error
        }
        SyncStateStore(root: root, uid: uid).erase()
        unload()
        pulled.remove(uid)
        suspendedUID = nil
        status = .signedOut
    }

    // MARK: Saving

    private func saveMain() {
        guard let state, let store else { return }
        do { try store.save(state) } catch {
            CloudLog.sync.error("Sync state couldn't be saved: \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
        }
    }

    private func saveRecord(_ matchID: String) {
        guard let store else { return }
        do { try store.save(state?.matches[matchID], for: matchID) } catch {
            CloudLog.sync.error("Sync state of match \(matchID, privacy: .private) couldn't be saved: \(CloudLog.code(error), privacy: .public) \(String(describing: error), privacy: .private)")
        }
    }

    // MARK: Timeouts

    @MainActor private final class Once {
        var done = false
    }

    /// Runs `work`, but gives up after `operationTimeout` (as "offline"). A Firestore write
    /// waits for a connection instead of failing, so without this a lost connection would stall
    /// the outbox. A write that completes after the timeout is harmless: the retry finds it.
    private func withTimeout(_ work: @escaping @MainActor () async throws -> Void) async throws {
        let timeout = operationTimeout
        let once = Once()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let finish: @MainActor (Result<Void, Error>) -> Void = { result in
                guard !once.done else { return }
                once.done = true
                continuation.resume(with: result)
            }
            Task { @MainActor in
                do { try await work(); finish(.success(())) } catch { finish(.failure(error)) }
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                finish(.failure(SyncRemoteError.offline))
            }
        }
    }
}

/// Decodes a `BattingHand` (its contract raw values) from a cloud value.
private struct BattingHandBox: Decodable {
    var v: BattingHand
}
