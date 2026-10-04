import Foundation
import Observation
import CRScoring

/// The user's cricket world for scoring: the roster of players and teams they manage, and
/// every match they've scored. Stored as JSON in Application Support, offline-first.
///
/// Matches embed their own copy of teams and players (see `Match`), so editing a team
/// later never changes an old scorecard. Shared by streams C (matches) and D (teams & stats).
///
/// Never lose a match (Cycle 1 #5): every save is journaled and flushed to disk before the match
/// file is replaced, a launch recovers from the journal, and every write goes through one lock
/// (`ScoringFiles`). Rolling backups of the roster and matches stay on this phone (`ScoringBackups`).
@Observable
final class ScoringStore {
    private(set) var players: [ScoringPlayer] = []
    private(set) var teams: [ScoringTeam] = []
    private(set) var matches: [Match] = []
    private(set) var loadError: String?
    /// The last failed write (the change is still in memory), until the user dismisses it.
    private(set) var saveError: String?

    /// Replayed match states and career lines, so lists don't replay every match on every
    /// render. Invalidated on every match save and delete (see `StatsCache`).
    @ObservationIgnored private var stats = StatsCache()
    @ObservationIgnored let files: ScoringFiles
    @ObservationIgnored let backups: ScoringBackups
    /// Bumped on every save of a match, so a scoring pad can tell cheaply whether its copy is
    /// still the stored one (`revision(of:)`).
    @ObservationIgnored private var revisions: [String: Int] = [:]
    @ObservationIgnored private var revisionCounter = 0
    /// Matches rebuilt from their journal at launch (the match file was missing, damaged or older).
    @ObservationIgnored private(set) var recoveredMatchIDs: [String] = []
    /// When the newest backup was made (cached, so saves don't list the folder).
    @ObservationIgnored private var lastBackupAt: Date?
    /// The clock, for tests.
    @ObservationIgnored var now: () -> Date = Date.init

    /// A launch backs up when the newest backup is older than this; a save, when it's older than
    /// `periodicBackupInterval`. A match that finishes always backs up.
    static let launchBackupInterval: TimeInterval = 12 * 3_600
    static let periodicBackupInterval: TimeInterval = 6 * 3_600

    init(root: URL? = nil) {
        let base = root ?? DataLocation.folder.appendingPathComponent("Scoring", isDirectory: true)
        files = ScoringFiles(root: base)
        backups = ScoringBackups(folder: files.backupsDir, unreadableFolder: files.unreadableDir)
        load()
        lastBackupAt = backups.newest?.header.createdAt
        autoBackup(.launch)
    }

    // MARK: Roster

    func player(_ id: PlayerID) -> ScoringPlayer? { players.first { $0.id == id } }
    func team(_ id: TeamID) -> ScoringTeam? { teams.first { $0.id == id } }
    func players(in team: ScoringTeam) -> [ScoringPlayer] { team.playerIDs.compactMap(player) }

    func save(_ player: ScoringPlayer) {
        upsert(&players, player)
        persistRoster()
    }

    func save(_ team: ScoringTeam) {
        upsert(&teams, team)
        persistRoster()
    }

    /// Removes a team from the roster. Past matches keep their own copy of it.
    func deleteTeam(_ id: TeamID) {
        teams.removeAll { $0.id == id }
        persistRoster()
    }

    /// Removes a player from the roster and from every team. Past matches are untouched.
    func deletePlayer(_ id: PlayerID) {
        players.removeAll { $0.id == id }
        for i in teams.indices { teams[i].playerIDs.removeAll { $0 == id } }
        persistRoster()
    }

    // MARK: Matches

    /// Newest first.
    var matchesByDate: [Match] { matches.sorted { $0.config.date > $1.config.date } }

    func match(_ id: String) -> Match? { matches.first { $0.id == id } }

    /// Saves after every recorded ball, so a match survives the app being closed mid-over: the
    /// change is journaled and flushed to disk before this returns. Returns the match's new
    /// revision.
    @discardableResult
    func save(_ match: Match) -> Int {
        let old = self.match(match.id)
        let wasFinished = old.map { stats.state(of: $0)?.result != nil } ?? false
        if let i = matches.firstIndex(where: { $0.id == match.id }) { matches[i] = match } else { matches.append(match) }
        stats.invalidate(matchID: match.id)
        revisionCounter += 1
        revisions[match.id] = revisionCounter
        do {
            try files.save(match)
            saveError = nil
        } catch {
            saveError = "The last ball couldn't be saved (\(error.localizedDescription)). It's still on screen; free up some space on your phone, then score the next ball to save again."
        }
        autoBackup(!wasFinished && stats.state(of: match)?.result != nil ? .matchFinished : .periodic)
        return revisionCounter
    }

    /// Saves `match` only if the stored copy is still at `revision` (nobody saved it in between).
    /// Returns the new revision, or nil when the caller's copy is stale and must reload first.
    func save(_ match: Match, ifRevision revision: Int) -> Int? {
        guard self.revision(of: match.id) == revision else { return nil }
        return save(match)
    }

    /// The stored match's revision: it changes on every save of that match (0 = not saved since launch).
    func revision(of matchID: String) -> Int { revisions[matchID] ?? 0 }

    func deleteMatch(_ id: String) {
        matches.removeAll { $0.id == id }
        stats.invalidate(matchID: id)
        revisionCounter += 1
        revisions[id] = revisionCounter
        files.delete(id)
    }

    // MARK: Cached stats

    /// The match's replayed state (nil if its events don't replay). Cached until it's saved.
    func state(of match: Match) -> MatchState? { timed { stats.state(of: match) } }

    /// A stored match is live until its replay has a result.
    func isLive(_ match: Match) -> Bool { state(of: match).map { $0.result == nil } ?? false }

    /// The first live match, newest first (Home's "resume" card).
    var liveMatch: Match? { matchesByDate.first(where: isLive) }

    // Careers count standard cricket only unless asked otherwise: box and house-rule matches are
    // never mixed in silently (Cycle 2 #6, `StatsFormatFilter`).

    func batting(_ player: PlayerID, filter: StatsFormatFilter = .default) -> BattingCareer {
        timed { stats.batting(player, in: matches, filter: filter) }
    }
    func bowling(_ player: PlayerID, filter: StatsFormatFilter = .default) -> BowlingCareer {
        timed { stats.bowling(player, in: matches, filter: filter) }
    }

    /// `CareerStats.leaderboard` over the stored matches `filter` counts, from cached careers.
    func leaderboard(_ metric: LeaderboardMetric, players: [ScoringPlayer], limit: Int,
                     filter: StatsFormatFilter = .default) -> [(PlayerID, Double)] {
        timed { stats.leaderboard(metric, players: players, matches: matches, limit: limit, filter: filter) }
    }

    /// Debug builds log each replay the cache runs, with its time, under `-logStatsCache`.
    private func timed<T>(_ work: () -> T) -> T {
        #if DEBUG
        guard Self.logStats else { return work() }
        let before = stats.replays
        let start = ContinuousClock.now
        let result = work()
        if stats.replays > before {
            NSLog("[stats] %d replay(s) in %@, %d total", stats.replays - before, "\(ContinuousClock.now - start)", stats.replays)
        }
        return result
        #else
        work()
        #endif
    }

    #if DEBUG
    private static let logStats = ProcessInfo.processInfo.arguments.contains("-logStatsCache")
    #endif

    static func newID(_ prefix: String) -> String {
        "\(prefix)_\(Int(Date().timeIntervalSince1970))_\(String(UInt16.random(in: .min ... .max), radix: 16))"
    }

    // MARK: Backups

    /// Every backup on this phone, newest first.
    func listBackups() -> [ScoringBackups.Info] { backups.list() }

    /// Backs up the roster and matches now. Returns nil if nothing changed since the newest backup.
    @discardableResult
    func backUpNow() throws -> ScoringBackups.Info? {
        try backUp(.manual)
    }

    /// Replaces the roster and every match with `backup`'s. The current data is backed up first,
    /// so a restore can itself be undone; if that backup fails, nothing is changed.
    func restore(_ backup: ScoringBackups.Info) throws {
        let content = try backups.read(backup)
        try files.serialized {
            try backUp(.beforeRestore)
            try files.writeRoster(encoder.encode(Roster(players: content.players, teams: content.teams)))
            let keep = Set(content.matches.map(\.id))
            for match in matches where !keep.contains(match.id) { files.delete(match.id) }
            for match in content.matches { try files.save(match) }
        }
        let touched = Set(matches.map(\.id)).union(content.matches.map(\.id))
        players = content.players
        teams = content.teams
        matches = content.matches
        stats = StatsCache()
        for id in touched.sorted() {
            revisionCounter += 1
            revisions[id] = revisionCounter
        }
        saveError = nil
    }

    /// Removes every backup (only for "Delete account and data").
    func deleteAllBackups() {
        backups.deleteAll()
        lastBackupAt = nil
    }

    @discardableResult
    private func backUp(_ reason: ScoringBackups.Reason) throws -> ScoringBackups.Info? {
        let content = ScoringBackups.Content(players: players, teams: teams, matches: matches)
        let info = try backups.write(content, reason: reason, now: now())
        lastBackupAt = now()
        return info
    }

    /// Automatic backups: at launch (when the newest is older than 12 hours), when a match
    /// finishes, and on a save when the newest is older than 6 hours. Never of nothing.
    private func autoBackup(_ reason: ScoringBackups.Reason) {
        guard !players.isEmpty || !teams.isEmpty || !matches.isEmpty else { return }
        let age = lastBackupAt.map { now().timeIntervalSince($0) } ?? .infinity
        switch reason {
        case .launch: guard age >= Self.launchBackupInterval else { return }
        case .periodic: guard age >= Self.periodicBackupInterval else { return }
        case .matchFinished, .manual, .beforeRestore: break
        }
        do {
            try backUp(reason)
        } catch {
            NSLog("[scoring] automatic backup failed: %@", "\(error)")
        }
    }

    // MARK: Persistence

    private struct Roster: Codable {
        var players: [ScoringPlayer]
        var teams: [ScoringTeam]
    }

    private func load() {
        if let data = try? Data(contentsOf: files.rosterURL) {
            do {
                let roster = try decoder.decode(Roster.self, from: data)
                players = roster.players
                teams = roster.teams
            } catch {
                // Keep a copy before anything can overwrite it, so the data isn't lost for good.
                files.keepUnreadableRoster()
                loadError = "Your teams and players file couldn't be read, so Teams starts empty. A copy was kept on this phone. Matches and their scorecards are unaffected."
            }
        }
        let loaded = files.loadMatches()
        matches = loaded.matches
        recoveredMatchIDs = loaded.recovered
        if !loaded.recovered.isEmpty {
            NSLog("[scoring] recovered %d match(es) from their journal: %@", loaded.recovered.count, loaded.recovered.joined(separator: ", "))
        }
        let unreadable = loaded.unreadable
        if unreadable > 0 {
            let note = "\(unreadable) saved \(unreadable == 1 ? "match" : "matches") couldn't be read and \(unreadable == 1 ? "is" : "are") hidden. The \(unreadable == 1 ? "file is" : "files are") kept, so nothing else is affected."
            loadError = loadError.map { "\($0) \(note)" } ?? note
        }
    }

    /// The user has seen the storage message.
    func dismissLoadError() { loadError = nil }
    func dismissSaveError() { saveError = nil }

    private func persistRoster() {
        do {
            try files.writeRoster(encoder.encode(Roster(players: players, teams: teams)))
            autoBackup(.periodic)
        } catch {
            saveError = "Your teams couldn't be saved (\(error.localizedDescription)). Free up some space on your phone and try the change again."
        }
    }

    private func upsert<T: Identifiable>(_ list: inout [T], _ item: T) {
        if let i = list.firstIndex(where: { $0.id == item.id }) { list[i] = item } else { list.append(item) }
    }

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
