import Foundation
import Testing
import CRDomain
import CRScoring
@testable import CrickRoutes

// Stream M, part 2 (Leo): cloud sync and live following. Nothing here starts Firebase or needs
// GoogleService-Info.plist: Firestore is replaced by `MemorySyncRemote`, which enforces the
// parts of firebase/firestore.rules sync relies on (append-only events with the lastSeq bump in
// the same batch, members-or-live-link reads, owner-only edits).

/// A signed-in user with a phone's stores, syncing to an in-memory cloud.
@MainActor
final class SyncRig {
    let sb: TestSandbox
    let remote: MemorySyncRemote
    let connectivity = ManualConnectivity()
    var scoring: ScoringStore
    var account = Account(id: "acc_sam", displayName: "Sam Carter", email: "sam@example.com", phone: "+919800000000")
    var uid: String? = "uid_sam"
    /// Other accounts linked on this phone (local id → uid).
    var links: [String: String] = [:]
    let root: URL

    init(_ sb: TestSandbox, remote: MemorySyncRemote? = nil, phone: String = "phoneA") {
        self.sb = sb
        self.remote = remote ?? MemorySyncRemote()
        root = sb.root.appendingPathComponent(phone, isDirectory: true)
        scoring = ScoringStore(root: root.appendingPathComponent("Scoring", isDirectory: true))
    }

    func service() -> CloudSyncService {
        let service = CloudSyncService(
            remote: remote, scoring: scoring,
            identity: { [unowned self] in
                remote.uid = uid
                return uid.map { SyncIdentity(uid: $0, account: account) }
            },
            accounts: { [unowned self] in
                SyncAccountMap(links: links.merging([account.id.rawValue: uid ?? ""]) { a, _ in a })
            },
            connectivity: connectivity, root: root)
        service.operationTimeout = .seconds(5)
        return service
    }

    /// Events in the cloud for a match, in order, replayed.
    func cloudEvents(_ cloudID: String) -> [MatchEvent] {
        let docs = remote.docs.filter { $0.key.hasPrefix("matches/\(cloudID)/events/") }.map(\.value)
        let events = docs.compactMap { try? RemoteEvent(fields: $0) }
        return RemoteOp.replay(RemoteEvent.contiguous(events).map(\.op))
    }

    func cloudMatches() -> [String: CloudFields] {
        remote.docs.filter { $0.key.hasPrefix("matches/") && $0.key.split(separator: "/").count == 2 }
    }

    /// The only cloud match's id.
    func onlyCloudID() throws -> String {
        let ids = cloudMatches().keys.map { String($0.dropFirst("matches/".count)) }
        try #require(ids.count == 1)
        return ids[0]
    }
}

/// A started match owned by the rig's account, with `balls` dots bowled.
@MainActor
func ownedMatch(id: String = "m_sync", balls: Int = 0) throws -> Match {
    var m = try TestMatch.started(id: id, scorers: ["acc_sam"])
    for _ in 0..<balls { try m.record(.ball(.dot)) }
    return m
}

// MARK: - Off without the plist and in test launches

@Suite("Sync is off without Firebase")
@MainActor
struct SyncOffTests {
    @Test func testLaunchesAndBuildsWithoutThePlistNeverSync() throws {
        try withSandbox { sb in
            // The unit-test host is a test launch: auth stays local, so sync is the no-op.
            let auth = sb.withGlobals { CloudSetup.makeAuthService() }
            let sync = SyncSetup.makeSyncService(auth: auth, scoring: sb.scoringStore(), matchAccess: sb.matchAccess())
            #expect(sync is NoSyncService)
            #expect(!sync.isAvailable)
            #expect(sync.status == .unavailable)
            #expect(sync.feed(for: "abcdefghijklmnopqrst") == nil)
            // The environment tests build uses it too.
            let env = try sb.environment()
            #expect(env.sync is NoSyncService)
        }
    }

    @Test func theNoOpServiceRefusesLiveLinksHonestly() async throws {
        let sync = NoSyncService(following: FollowList(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        await #expect(throws: SyncError.unavailable) { _ = try await sync.startLiveLink(for: "m", duration: 3600) }
        #expect(SyncError.unavailable.errorDescription?.contains("isn't set up") == true)
        #expect(SyncStatus.unavailable.detail().contains("stay on this phone"))
        var deleted = false
        try await sync.whileDeletingAccount { deleted = true }
        #expect(deleted)
    }

    @Test func statusWordsForMeAccount() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(SyncStatus.signedOut.title == "Sign in with Google to back up to the cloud")
        #expect(SyncStatus.waitingForConnection(pending: 3).title == "Waiting for connection")
        #expect(SyncStatus.waitingForConnection(pending: 3).detail(now: now).contains("3 changes"))
        #expect(SyncStatus.synced(now.addingTimeInterval(-120)).detail(now: now).hasPrefix("Synced 2 min ago"))
        #expect(SyncStatus.synced(now.addingTimeInterval(-10)).detail(now: now).hasPrefix("Synced just now"))
    }
}

// MARK: - The event log

@Suite("Cloud event log")
struct RemoteOpTests {
    let e: [MatchEvent] = [.toss(winner: "t1", decision: .bat), .ball(.dot), .ball(.four), .ball(.runs(1)), .ball(.six)]

    @Test func appendsUndosAndResets() {
        #expect(RemoteOp.diff(from: Array(e.prefix(2)), to: e) == e.dropFirst(2).map(RemoteOp.append))
        #expect(RemoteOp.diff(from: e, to: Array(e.prefix(4))) == [.undo])
        // Undo then a different ball.
        let edited = Array(e.prefix(4)) + [.ball(.dot)]
        #expect(RemoteOp.diff(from: e, to: edited) == [.undo, .append(.ball(.dot))])
        // A change deep in the past is one reset, not a pile of undos.
        let deep = [e[0], .ball(.runs(2))] + Array(e.dropFirst(2))
        #expect(RemoteOp.diff(from: e, to: deep) == [.reset(deep)])
    }

    @Test func replayingTheDiffAlwaysGivesTheNewEvents() {
        var rng = SystemRandomNumberGenerator()
        let pool: [MatchEvent] = [.ball(.dot), .ball(.four), .ball(.wide()), .swapStrike, .ball(.runs(2))]
        for _ in 0..<200 {
            let a = (0..<Int.random(in: 0...8, using: &rng)).map { _ in pool.randomElement(using: &rng)! }
            var b = Array(a.prefix(Int.random(in: 0...a.count, using: &rng)))
            b += (0..<Int.random(in: 0...4, using: &rng)).map { _ in pool.randomElement(using: &rng)! }
            #expect(RemoteOp.replay(RemoteOp.diff(from: a, to: b), from: a) == b)
        }
    }

    @Test func payloadsRoundTripAndCorrectionNamesBecomeInitials() throws {
        for op in [RemoteOp.append(.ball(.out(.caught, "h1", fielder: "a2"))), .undo, .reset(e)] {
            let decoded = try RemoteOp.decode(type: op.type, payload: try op.payload())
            #expect(decoded == op)
        }
        let correction = Correction(.swapPlayers("h1", "h2"), by: "acc_sam", byName: "Sam Carter", at: Date(timeIntervalSince1970: 1_790_000_000))
        let payload = try RemoteOp.append(.correction(correction)).payload()
        #expect(payload["byName"] == .string("SC"))
        #expect(!CloudJSON.fingerprint(payload).contains("Sam Carter"))
    }

    @Test func eventsAreReadInSeqOrderUpToTheFirstGap() {
        let events = [3, 1, 2, 5].map { RemoteEvent(seq: $0, op: .append(.ball(.dot))) }
        #expect(RemoteEvent.contiguous(events).map(\.seq) == [1, 2, 3])
        #expect(RemoteEvent.contiguous(events, after: 3).isEmpty)
    }
}

// MARK: - What leaves the phone

@Suite("Cloud documents and juniors")
@MainActor
struct SyncDocumentTests {
    @Test func initialsAlwaysPassTheRules() {
        #expect(SyncNames.initials("Rohit Sharma") == "RS")
        #expect(SyncNames.initials("  ana-maría  lópez ") == "AML")
        #expect(SyncNames.initials("") == "X")
        #expect(SyncNames.initials("12") == "X")
        for name in ["राहुल द्रविड़", "Zoë O'Neil", "Mohammed bin Rashid Al Maktoum", "李 明", "Batter 3"] {
            let initials = SyncNames.initials(name)
            #expect(initials.range(of: "^[A-Z][A-Z. ]{0,5}$", options: .regularExpression) != nil, "\(name) → \(initials)")
        }
    }

    @Test func juniorsAreInitialsAndAdultsNeedConsent() {
        let player = ScoringPlayer(id: "p1", name: "Aarav Sharma")
        // Default: ages aren't recorded yet, so everyone is treated as a junior.
        #expect(SyncNames.publicName(player, privacy: .default) == "AS")
        var adult = SyncPrivacy()
        adult.isJunior = { _ in false }
        #expect(SyncNames.publicName(player, privacy: adult) == "AS", "no consent: initials")
        adult.nameConsent = { _ in true }
        #expect(SyncNames.publicName(player, privacy: adult) == "Aarav Sharma")
        var junior = adult
        junior.isJunior = { _ in true }
        #expect(SyncNames.publicName(player, privacy: junior) == "AS", "a junior's consent flag is ignored")
    }

    @Test func theMatchDocumentHasNoNamesNumbersOrLocalAccountIDs() throws {
        let match = try ownedMatch(balls: 2)
        var config = match.config
        config.scorerAccountIDs = ["acc_sam", "acc_ria", "acc_unlinked", "cloud:uid_far"]
        let m = try Match(config: config, teams: match.teams, players: match.players, recording: match.events)
        let map = SyncAccountMap(links: ["acc_sam": "uid_sam", "acc_ria": "uid_ria"])
        let details = try SyncDocuments.matchDetails(m, state: try m.state(), ownerUID: "uid_sam", accounts: map)
        let text = CloudJSON.fingerprint(details)
        #expect(!text.contains("Player H1") && !text.contains("acc_"))
        #expect(details["ownerAccountID"] == .string("uid_sam"))
        #expect(details["scorerAccountIDs"] == .array([.string("uid_sam"), .string("uid_ria"), .string("uid_far")]))
        // Only fields the rules allow (summary is added with each event).
        let allowed: Set = ["ownerAccountID", "scorerAccountIDs", "lastSeq", "follow", "title", "status", "config",
                            "teamNames", "teams", "summary", "schemaVersion", "createdAt", "updatedAt"]
        #expect(Set(SyncDocuments.newMatch(details).keys).isSubset(of: allowed))
        #expect(SyncDocuments.newMatch(details)["lastSeq"] == .int(0))
        #expect(SyncDocuments.newMatch(details)["follow"] == nil, "a new match starts with the link off")

        // Names only in the line-up, and as initials.
        let lineup = SyncDocuments.lineup(m, privacy: .default)
        #expect(lineup["h1"]?["publicName"] == .string("PH"))
        #expect(lineup["h1"]?["isJunior"] == .bool(true))
        #expect(lineup["h1"]?["nameConsent"] == .bool(false))
        #expect(lineup["a3"]?["teamID"] == .string("t_away"))
    }

    @Test func thePhoneNumberGoesOnlyInPrivateContact() {
        let account = Account(id: "acc_sam", displayName: "Sam Carter", email: "sam@example.com", phone: "+919800000000")
        let user = SyncDocuments.user(account)
        #expect(Set(user.keys) == ["displayName", "initials", "localAccountID", "createdAt", "updatedAt"])
        #expect(!CloudJSON.fingerprint(user).contains("98000"))
        #expect(SyncDocuments.contact(account)?["phone"] == .string("+919800000000"))
        #expect(SyncDocuments.contact(Account(id: "acc_x", displayName: "X")) == nil)
        let player = SyncDocuments.player(ScoringPlayer(id: "p1", name: "Aarav Sharma", role: .batter, battingHand: .left), uid: "u", privacy: .default)
        #expect(player["isJunior"] == .bool(true) && player["initials"] == .string("AS"))
        #expect(player["battingHand"] == .string("LEFT"))
        #expect(Set(player.keys).isDisjoint(with: ["phone", "phoneNumber", "mobile", "email", "contacts"]))
    }

    @Test func accountIDsMapBothWays() {
        let map = SyncAccountMap(links: ["acc_sam": "uid_sam"])
        #expect(map.uid(forLocal: "acc_sam") == "uid_sam")
        #expect(map.uid(forLocal: "acc_unknown") == nil)
        #expect(map.uid(forLocal: "cloud:uid_x") == "uid_x")
        #expect(map.local(forUID: "uid_sam") == "acc_sam")
        #expect(map.local(forUID: "uid_x") == "cloud:uid_x")
    }

    @Test func cloudMatchIDsAreLongAndRandom() {
        let ids = Set((0..<100).map { _ in SyncIDs.newMatchID() })
        #expect(ids.count == 100)
        #expect(ids.allSatisfy { $0.count == 20 && SyncIDs.isMatchID($0) })
        #expect(!SyncIDs.isMatchID("m_1790000000_ab12"), "the phone's own ids aren't follow-link ids")
    }

    @Test func liveLinksParse() {
        let url = LiveLink.url(base: URL(string: "https://crick-routes.web.app")!, cloudMatchID: "AbCdEfGhIjKlMnOpQrSt")
        #expect(url.absoluteString == "https://crick-routes.web.app/?m=AbCdEfGhIjKlMnOpQrSt")
        #expect(LiveLink.matchID(from: " \(url.absoluteString) ") == "AbCdEfGhIjKlMnOpQrSt")
        #expect(LiveLink.matchID(from: "AbCdEfGhIjKlMnOpQrSt") == "AbCdEfGhIjKlMnOpQrSt")
        #expect(LiveLink.matchID(from: "https://example.com/m/AbCdEfGhIjKlMnOpQrSt") == "AbCdEfGhIjKlMnOpQrSt")
        #expect(LiveLink.matchID(from: "https://example.com/?m=../../users") == nil)
        #expect(LiveLink.matchID(from: "hello") == nil)
    }

    @Test func theWebSummaryIsWorkedOutByCRScoringWithIDsOnly() throws {
        var m = try ownedMatch()
        try m.record(.ball(.four))
        try m.record(.ball(.out(.caught, "h1", fielder: "a2")))
        let summary = SyncSummary.fields(m, seq: 4)
        #expect(summary["seq"] == .int(4))
        #expect(summary["status"] == .string("live"))
        let inn = try #require(summary["innings"]?.array?.first)
        #expect(inn["runs"] == .int(4) && inn["wickets"] == .int(1) && inn["overs"] == .string("0.2"))
        let h1 = try #require(inn["batters"]?.array?.first)
        #expect(h1["p"] == .string("h1") && h1["r"] == .int(4) && h1["f4"] == .int(1))
        #expect(h1["out"]?["k"] == .string("caught") && h1["out"]?["f"] == .string("a2") && h1["out"]?["by"] == .string("a1"))
        #expect(!CloudJSON.fingerprint(["s": summary]).contains("Player"), "ids only; names come from the line-up")
    }
}

// MARK: - Sync engine

@Suite("Sync engine (in-memory cloud)")
@MainActor
struct SyncEngineTests {
    @Test func signedOutNothingIsUploaded() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.uid = nil
            rig.scoring.save(try ownedMatch(balls: 3))
            let sync = rig.service()
            await sync.syncNow()
            #expect(sync.status == .signedOut)
            #expect(rig.remote.docs.isEmpty)
        }
    }

    @Test func pushesProfileRosterMatchLineupAndEventsInOrder() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.scoring.save(ScoringPlayer(id: "p_roster", name: "Ria Patel", role: .bowler))
            rig.scoring.save(ScoringTeam(id: "t_roster", name: "Rangers", shortName: "RAN", colorHex: "#FF0000", playerIDs: ["p_roster"]))
            let match = try ownedMatch(balls: 3)
            rig.scoring.save(match)
            let sync = rig.service()
            await sync.syncNow()

            guard case .synced = sync.status else { Issue.record("status \(sync.status)"); return }
            let docs = rig.remote.docs
            #expect(docs["users/uid_sam"]?["displayName"] == .string("Sam Carter"))
            #expect(docs["users/uid_sam"]?["localAccountID"] == .string("acc_sam"))
            #expect(docs["users/uid_sam/private/contact"]?["phone"] == .string("+919800000000"))
            #expect(docs["teams/uid_sam_t_roster"]?["name"] == .string("Rangers"))
            #expect(docs["players/uid_sam_p_roster"]?["displayName"] == .string("Ria Patel"))

            let cloudID = try rig.onlyCloudID()
            #expect(cloudID != match.id && SyncIDs.isMatchID(cloudID), "an unguessable cloud id, not the phone's")
            let doc = try #require(docs["matches/\(cloudID)"])
            #expect(doc["lastSeq"] == .int(match.events.count))
            #expect(doc["summary"]?["seq"] == .int(match.events.count))
            #expect(doc["ownerAccountID"] == .string("uid_sam"))
            #expect(rig.cloudEvents(cloudID) == match.events)
            for seq in 1...match.events.count {
                #expect(docs["matches/\(cloudID)/events/\(seq)"]?["authorAccountID"] == .string("uid_sam"))
            }
            #expect(docs["matches/\(cloudID)/lineup/h1"]?["publicName"] == .string("PH"))

            // Nothing changed: nothing is written again.
            let commits = rig.remote.commits
            await sync.syncNow()
            #expect(rig.remote.commits == commits)
        }
    }

    @Test func scoringABallSendsOneEventAndUndoIsANewEntry() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            var match = try ownedMatch(balls: 1)
            rig.scoring.save(match)
            let sync = rig.service()
            await sync.syncNow()
            let cloudID = try rig.onlyCloudID()
            let before = rig.remote.commits

            try match.record(.ball(.six))
            rig.scoring.save(match)
            await sync.syncNow()
            #expect(rig.remote.commits == before + 1, "one batch: the event, lastSeq and the summary")
            #expect(rig.cloudEvents(cloudID) == match.events)

            match.undo()
            rig.scoring.save(match)
            await sync.syncNow()
            let seq = rig.remote.docs["matches/\(cloudID)"]?["lastSeq"]?.int ?? 0
            #expect(rig.remote.docs["matches/\(cloudID)/events/\(seq)"]?["type"] == .string("undo"))
            #expect(rig.cloudEvents(cloudID) == match.events, "history isn't rewritten; replay still matches")
        }
    }

    @Test func offlineChangesWaitInASavedOutboxAndSurviveARelaunch() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.connectivity.isOnline = false
            let match = try ownedMatch(balls: 4)
            rig.scoring.save(match)
            var sync: CloudSyncService? = rig.service()
            await sync!.syncNow()
            #expect(sync!.status == .waitingForConnection(pending: 10))
            #expect(rig.remote.docs.isEmpty)
            #expect(SyncStatus.waitingForConnection(pending: 10).detail().contains("10 changes"))
            sync = nil  // the app is closed

            // Next launch, back online: the saved outbox goes up in order.
            rig.connectivity.isOnline = true
            rig.scoring = ScoringStore(root: rig.root.appendingPathComponent("Scoring", isDirectory: true))
            let relaunched = rig.service()
            await relaunched.syncNow()
            guard case .synced = relaunched.status else { Issue.record("status \(relaunched.status)"); return }
            let cloudID = try rig.onlyCloudID()
            #expect(rig.cloudEvents(cloudID) == match.events)
            #expect(rig.cloudMatches().count == 1, "the saved cloud id was reused, not a second match")
        }
    }

    @Test func aLostAnswerIsRetriedWithoutDuplicates() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            var match = try ownedMatch(balls: 1)
            rig.scoring.save(match)
            let sync = rig.service()
            await sync.syncNow()
            let cloudID = try rig.onlyCloudID()

            try match.record(.ball(.four))
            rig.scoring.save(match)
            rig.remote.loseNextAck = true  // written, but the phone hears "offline"
            await sync.syncNow()
            #expect(rig.remote.docs["matches/\(cloudID)"]?["lastSeq"] == .int(match.events.count))

            // The retry is refused (lastSeq moved on), re-reads it, finds its own event and carries on.
            await sync.syncNow()
            guard case .synced = sync.status else { Issue.record("status \(sync.status)"); return }
            #expect(sync.conflicts.isEmpty)
            #expect(rig.cloudEvents(cloudID) == match.events)
            try match.record(.ball(.runs(2)))
            rig.scoring.save(match)
            await sync.syncNow()
            #expect(rig.cloudEvents(cloudID) == match.events)
        }
    }

    @Test func anotherPhoneWritingFirstIsAConflictNotAMerge() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            var match = try ownedMatch(balls: 1)
            rig.scoring.save(match)
            let sync = rig.service()
            await sync.syncNow()
            let cloudID = try rig.onlyCloudID()
            let seq = match.events.count

            // Another phone appends the next event first.
            rig.remote.seed("matches/\(cloudID)/events/\(seq + 1)",
                            try RemoteEvent.fields(seq: seq + 1, op: .append(.ball(.six)), author: "uid_sam", clientEventID: "other-phone-1"))
            var doc = rig.remote.docs["matches/\(cloudID)"]!
            doc["lastSeq"] = .int(seq + 1)
            doc["summary"] = SyncSummary.fields(match, seq: seq + 1)
            rig.remote.seed("matches/\(cloudID)", doc)

            try match.record(.ball(.dot))
            try match.record(.ball(.dot))
            rig.scoring.save(match)
            await sync.syncNow()
            #expect(sync.conflicts.count == 1)
            #expect(sync.conflicts.first?.unsent == 2)
            #expect(sync.conflicts.first?.message.contains("Another phone") == true)
            #expect(rig.remote.docs["matches/\(cloudID)"]?["lastSeq"] == .int(seq + 1), "nothing of ours was written over it")

            // Keep this phone's: a new entry makes the cloud match the phone; nothing is rewritten.
            try await sync.resolve(sync.conflicts[0], keeping: .keepPhone)
            #expect(sync.conflicts.isEmpty)
            #expect(rig.cloudEvents(cloudID) == match.events)
            #expect(rig.remote.docs["matches/\(cloudID)/events/\(seq + 1)"]?["clientEventID"] == .string("other-phone-1"))
        }
    }

    @Test func choosingTheCloudsCopyReplacesThePhonesAfterABackup() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            var match = try ownedMatch(balls: 1)
            rig.scoring.save(match)
            let sync = rig.service()
            await sync.syncNow()
            let cloudID = try rig.onlyCloudID()
            let seq = match.events.count
            rig.remote.seed("matches/\(cloudID)/events/\(seq + 1)",
                            try RemoteEvent.fields(seq: seq + 1, op: .append(.ball(.six)), author: "uid_sam", clientEventID: "other"))
            var doc = rig.remote.docs["matches/\(cloudID)"]!
            doc["lastSeq"] = .int(seq + 1)
            doc["summary"] = nil
            rig.remote.seed("matches/\(cloudID)", doc)
            try match.record(.ball(.dot))
            rig.scoring.save(match)
            await sync.syncNow()
            let conflict = try #require(sync.conflicts.first)
            let backups = rig.scoring.listBackups().count

            try await sync.resolve(conflict, keeping: .useCloud)
            #expect(rig.scoring.match(match.id)?.events.last == .ball(.six))
            #expect(rig.scoring.listBackups().count > backups, "this phone's copy was backed up first")
            #expect(sync.conflicts.isEmpty)
        }
    }

    @Test func deletingAMatchOnThePhoneRemovesItsCloudCopy() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.scoring.save(try ownedMatch(balls: 2))
            let sync = rig.service()
            await sync.syncNow()
            let cloudID = try rig.onlyCloudID()
            rig.scoring.deleteMatch("m_sync")
            await sync.syncNow()
            #expect(rig.remote.docs["matches/\(cloudID)"] == nil)
            #expect(rig.remote.docs.keys.filter { $0.hasPrefix("matches/\(cloudID)/lineup") }.isEmpty)
            // Events stay (append-only rules); with the match gone nobody can read them.
            #expect(!rig.remote.docs.keys.filter { $0.hasPrefix("matches/\(cloudID)/events") }.isEmpty)
            await sync.syncNow()
            #expect(rig.scoring.matches.isEmpty, "a deleted match isn't pulled back")
        }
    }

    @Test func aNewPhonePullsTheUsersMatchesTeamsAndPlayers() async throws {
        try await withSandbox { sb in
            let first = SyncRig(sb)
            first.scoring.save(ScoringPlayer(id: "h1", name: "Rohit Sharma"))
            first.scoring.save(ScoringTeam(id: "t_roster", name: "Rangers", shortName: "RAN", colorHex: "#FF0000", playerIDs: ["h1"]))
            let match = try ownedMatch(balls: 5)
            first.scoring.save(match)
            await first.service().syncNow()

            // Same Google account, another phone (empty).
            let second = SyncRig(sb, remote: first.remote, phone: "phoneB")
            let sync = second.service()
            await sync.syncNow()
            #expect(second.scoring.team("t_roster")?.name == "Rangers")
            #expect(second.scoring.player("h1")?.name == "Rohit Sharma")
            let pulled = try #require(second.scoring.match(match.id))
            #expect(pulled.events == match.events)
            #expect(pulled.config.ownerAccountID == "acc_sam", "the owner's uid maps back to this phone's account")
            #expect(pulled.name(of: "h1") == "Rohit Sharma", "the owner sees full names from their own players")
            #expect(pulled.name(of: "h2") == "PH", "others come from the line-up: initials")
            let commits = first.remote.commits
            await sync.syncNow()
            #expect(first.remote.commits == commits, "pulling doesn't upload it back")
        }
    }

    @Test func aScorerOnAnotherAccountPullsTheMatchAndAppendsBalls() async throws {
        try await withSandbox { sb in
            let owner = SyncRig(sb)
            owner.links = ["acc_ria": "uid_ria"]   // Ria signed in on this phone once
            var match = try ownedMatch(balls: 1)
            var config = match.config
            config.scorerAccountIDs = ["acc_sam", "acc_ria"]
            match = try Match(config: config, teams: match.teams, players: match.players, recording: match.events)
            owner.scoring.save(match)
            await owner.service().syncNow()
            let cloudID = try owner.onlyCloudID()
            #expect(owner.remote.docs["matches/\(cloudID)"]?["scorerAccountIDs"] == .array([.string("uid_sam"), .string("uid_ria")]))

            let scorer = SyncRig(sb, remote: owner.remote, phone: "riasPhone")
            scorer.account = Account(id: "acc_ria2", displayName: "Ria Patel")
            scorer.uid = "uid_ria"
            let sync = scorer.service()
            await sync.syncNow()
            var pulled = try #require(scorer.scoring.match(match.id))
            #expect(pulled.config.ownerAccountID == "cloud:uid_sam")
            #expect(pulled.config.canScore(accountID: "acc_ria2"), "Ria's uid maps to her account here")

            try pulled.record(.ball(.four))
            scorer.scoring.save(pulled)
            await sync.syncNow()
            #expect(owner.cloudEvents(cloudID) == pulled.events)
            #expect(owner.remote.docs["matches/\(cloudID)/events/\(pulled.events.count)"]?["authorAccountID"] == .string("uid_ria"))
            #expect(owner.remote.docs["matches/\(cloudID)"]?["ownerAccountID"] == .string("uid_sam"), "a scorer can't change the match")

            // The owner's phone catches up on its next sync.
            let ownerSync = owner.service()
            await ownerSync.syncNow()
            #expect(owner.scoring.match(match.id)?.events == pulled.events)
        }
    }

    @Test func aRemovedScorerIsToldHonestly() async throws {
        try await withSandbox { sb in
            let owner = SyncRig(sb)
            owner.links = ["acc_ria": "uid_ria"]
            var match = try ownedMatch(balls: 1)
            var config = match.config
            config.scorerAccountIDs = ["acc_sam", "acc_ria"]
            match = try Match(config: config, teams: match.teams, players: match.players, recording: match.events)
            owner.scoring.save(match)
            await owner.service().syncNow()
            let cloudID = try owner.onlyCloudID()

            let scorer = SyncRig(sb, remote: owner.remote, phone: "riasPhone")
            scorer.uid = "uid_ria"
            let sync = scorer.service()
            await sync.syncNow()
            var doc = owner.remote.docs["matches/\(cloudID)"]!
            doc["scorerAccountIDs"] = .array([.string("uid_sam")])
            owner.remote.seed("matches/\(cloudID)", doc)

            var pulled = try #require(scorer.scoring.match(match.id))
            try pulled.record(.ball(.dot))
            scorer.scoring.save(pulled)
            await sync.syncNow()
            guard case .problem(let message, _) = sync.status else { Issue.record("status \(sync.status)"); return }
            #expect(message.contains("removed as a scorer"))
            #expect(scorer.scoring.match(match.id)?.events == pulled.events, "the ball is safe on the phone")
        }
    }

    @Test func aRefusedOperationIsRetriedThenReported() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.scoring.save(ScoringPlayer(id: "p1", name: "Ria"))
            let sync = rig.service()
            rig.remote.failNext = [.other("boom")]
            await sync.syncNow()
            guard case .problem = sync.status else { Issue.record("status \(sync.status)"); return }
            await sync.syncNow()
            guard case .synced = sync.status else { Issue.record("status \(sync.status)"); return }
            #expect(rig.remote.docs["players/uid_sam_p1"] != nil)
        }
    }

    // MARK: Live links and following

    @Test func aLiveLinkLetsAnyoneFollowUntilItsTurnedOff() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            var match = try ownedMatch(balls: 2)
            rig.scoring.save(match)
            let sync = rig.service()
            #expect(sync.liveLink(for: match.id) == nil)

            let link = try await sync.startLiveLink(for: match.id, duration: LiveLink.defaultDuration)
            let cloudID = try rig.onlyCloudID()
            #expect(link.url.absoluteString.hasSuffix("/?m=\(cloudID)"))
            #expect(abs(link.expiresAt.timeIntervalSinceNow - 24 * 3_600) < 60)
            #expect(rig.remote.docs["matches/\(cloudID)"]?["follow"]?["enabled"] == .bool(true))
            #expect(sync.liveLink(for: match.id) == link)

            // A follower, signed out, on another phone.
            let follower = MemorySyncRemoteView(rig.remote)
            let feed = LiveMatchFeed(cloudMatchID: cloudID, remote: follower.remote)
            follower.signedOut { feed.start() }
            #expect(feed.phase == .live)
            #expect(feed.state?.currentInnings?.legalBalls == 2)
            #expect(feed.match?.name(of: "h1") == "PH", "followers see initials")

            try match.record(.ball(.four))
            rig.scoring.save(match)
            await sync.syncNow()
            follower.signedOut {}
            #expect(feed.state?.currentInnings?.runs == 4, "updates ball by ball")

            try await sync.stopLiveLink(for: match.id)
            follower.signedOut {}
            #expect(feed.phase == .unavailable)
            #expect(sync.liveLink(for: match.id) == nil)
            feed.stop()
        }
    }

    @Test func aLiveLinkLastsAtMostSevenDays() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.scoring.save(try ownedMatch())
            let sync = rig.service()
            let link = try await sync.startLiveLink(for: "m_sync", duration: 30 * 86_400)
            #expect(link.expiresAt.timeIntervalSinceNow <= LiveLink.maxDuration)
            #expect(link.expiresAt.timeIntervalSinceNow > 6.9 * 86_400)
        }
    }

    @Test func liveLinksNeedAConnectionAndASignIn() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.scoring.save(try ownedMatch())
            let sync = rig.service()
            rig.connectivity.isOnline = false
            await #expect(throws: SyncError.offline) { _ = try await sync.startLiveLink(for: "m_sync", duration: 3600) }
            rig.connectivity.isOnline = true
            rig.uid = nil
            await #expect(throws: SyncError.signedOut) { _ = try await sync.startLiveLink(for: "m_sync", duration: 3600) }
        }
    }

    @Test func anExpiredLinkShowsLinkExpired() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.scoring.save(try ownedMatch(balls: 1))
            let sync = rig.service()
            _ = try await sync.startLiveLink(for: "m_sync", duration: 3_600)
            let cloudID = try rig.onlyCloudID()
            rig.remote.now = { Date().addingTimeInterval(2 * 3_600) }  // two hours later
            let follower = MemorySyncRemoteView(rig.remote)
            let feed = LiveMatchFeed(cloudMatchID: cloudID, remote: rig.remote)
            follower.signedOut { feed.start() }
            #expect(feed.phase == .unavailable)
        }
    }

    @Test func theFeedReplaysUndosAndResets() throws {
        let remote = MemorySyncRemote()
        let match = try ownedMatch(balls: 3)
        var details = try SyncDocuments.matchDetails(match, state: try match.state(), ownerUID: "u", accounts: SyncAccountMap(links: [:]))
        details["follow"] = .map(["enabled": .bool(true), "expiresAt": .date(Date().addingTimeInterval(3_600))])
        let ops: [RemoteOp] = match.events.map(RemoteOp.append) + [.undo, .append(.ball(.six)), .reset(match.events)]
        details["lastSeq"] = .int(ops.count)
        remote.seed("matches/c1", details)
        for (i, op) in ops.enumerated() {
            remote.seed("matches/c1/events/\(i + 1)", try RemoteEvent.fields(seq: i + 1, op: op, author: "u", clientEventID: "x\(i)"))
        }
        let feed = LiveMatchFeed(cloudMatchID: "c1", remote: remote)
        feed.start()
        #expect(feed.phase == .live)
        #expect(feed.match?.events == match.events)
        feed.stop()
        #expect(remote.activeListeners == 0)
    }

    @Test func followingIsRememberedOnThePhone() throws {
        try withSandbox { sb in
            let list = FollowList(root: sb.root)
            list.add("AbCdEfGhIjKlMnOpQrSt", title: "Live match")
            list.rename("AbCdEfGhIjKlMnOpQrSt", title: "Rangers v Strikers")
            #expect(FollowList(root: sb.root).entries.map(\.title) == ["Rangers v Strikers"])
            list.remove("AbCdEfGhIjKlMnOpQrSt")
            #expect(FollowList(root: sb.root).entries.isEmpty)
        }
    }

    // MARK: Account deletion

    @Test func deletingTheAccountRemovesItsSyncedDataAndForgetsSyncState() async throws {
        try await withSandbox { sb in
            let rig = SyncRig(sb)
            rig.scoring.save(ScoringPlayer(id: "p1", name: "Ria"))
            rig.scoring.save(ScoringTeam(id: "t1", name: "Rangers", shortName: "RAN", colorHex: "#FF0000", playerIDs: ["p1"]))
            rig.scoring.save(try ownedMatch(balls: 2))
            // Someone else's match stays.
            rig.remote.seed("matches/theirs", ["ownerAccountID": .string("uid_other"), "lastSeq": .int(0)])
            let sync = rig.service()
            await sync.syncNow()
            let cloudID = try rig.cloudMatches().keys.map { String($0.dropFirst(8)) }.first { $0 != "theirs" }!
            let stateFolder = rig.root.appendingPathComponent("Sync/uid_sam")
            #expect(FileManager.default.fileExists(atPath: stateFolder.path))

            // A refused deletion changes nothing and sync carries on.
            struct Refused: Error {}
            await #expect(throws: Refused.self) { try await sync.whileDeletingAccount { throw Refused() } }
            #expect(FileManager.default.fileExists(atPath: stateFolder.path))

            try await sync.whileDeletingAccount {
                try await SyncCloudCleanup.deleteOwnedData(uid: "uid_sam", remote: rig.remote)
            }
            #expect(rig.remote.docs["matches/\(cloudID)"] == nil)
            #expect(rig.remote.docs.keys.filter { $0.contains("/lineup/") }.isEmpty)
            #expect(rig.remote.docs["teams/uid_sam_t1"] == nil && rig.remote.docs["players/uid_sam_p1"] == nil)
            #expect(rig.remote.docs["matches/theirs"] != nil)
            #expect(!rig.remote.docs.keys.filter { $0.hasPrefix("matches/\(cloudID)/events/") }.isEmpty,
                    "events can't be deleted through the rules (admin clean-up)")
            #expect(!FileManager.default.fileExists(atPath: stateFolder.path))
        }
    }
}

/// Lets a test act as a signed-out follower on the same in-memory cloud, then restores the
/// signed-in user (listeners re-check the rules whenever the cloud changes).
@MainActor
struct MemorySyncRemoteView {
    let remote: MemorySyncRemote
    init(_ remote: MemorySyncRemote) { self.remote = remote }

    func signedOut(_ body: () -> Void) {
        let saved = remote.uid
        remote.uid = nil
        body()
        remote.seed("_ping/x", [:])  // fire listeners as the follower
        remote.uid = saved
    }
}
