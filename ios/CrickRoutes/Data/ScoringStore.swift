import Foundation
import Observation
import CRScoring

/// The user's cricket world for scoring: the roster of players and teams they manage, and
/// every match they've scored. Stored as JSON in Application Support, offline-first.
///
/// Matches embed their own copy of teams and players (see `Match`), so editing a team
/// later never changes an old scorecard. Shared by streams C (matches) and D (teams & stats).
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
    @ObservationIgnored private let dir: URL
    @ObservationIgnored private let fm = FileManager.default

    init(root: URL? = nil) {
        let base = root ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CrickRoutes/Scoring", isDirectory: true)
        dir = base
        try? fm.createDirectory(at: base.appendingPathComponent("Matches"), withIntermediateDirectories: true)
        load()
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

    /// Saves after every recorded ball, so a match survives the app being closed mid-over.
    func save(_ match: Match) {
        if let i = matches.firstIndex(where: { $0.id == match.id }) { matches[i] = match } else { matches.append(match) }
        stats.invalidate(matchID: match.id)
        do {
            try encoder.encode(match).write(to: matchURL(match.id), options: .atomic)
            saveError = nil
        } catch {
            saveError = "The last ball couldn't be saved (\(error.localizedDescription)). It's still on screen; free up some space on your phone, then score the next ball to save again."
        }
    }

    func deleteMatch(_ id: String) {
        matches.removeAll { $0.id == id }
        stats.invalidate(matchID: id)
        try? fm.removeItem(at: matchURL(id))
    }

    // MARK: Cached stats

    /// The match's replayed state (nil if its events don't replay). Cached until it's saved.
    func state(of match: Match) -> MatchState? { timed { stats.state(of: match) } }

    /// A stored match is live until its replay has a result.
    func isLive(_ match: Match) -> Bool { state(of: match).map { $0.result == nil } ?? false }

    /// The first live match, newest first (Home's "resume" card).
    var liveMatch: Match? { matchesByDate.first(where: isLive) }

    func batting(_ player: PlayerID) -> BattingCareer { timed { stats.batting(player, in: matches) } }
    func bowling(_ player: PlayerID) -> BowlingCareer { timed { stats.bowling(player, in: matches) } }

    /// `CareerStats.leaderboard` over every stored match, from cached careers.
    func leaderboard(_ metric: LeaderboardMetric, players: [ScoringPlayer], limit: Int) -> [(PlayerID, Double)] {
        timed { stats.leaderboard(metric, players: players, matches: matches, limit: limit) }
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

    // MARK: Persistence

    private struct Roster: Codable {
        var players: [ScoringPlayer]
        var teams: [ScoringTeam]
    }

    private var rosterURL: URL { dir.appendingPathComponent("roster.json") }
    private func matchURL(_ id: String) -> URL { dir.appendingPathComponent("Matches/\(id).json") }

    private func load() {
        if let data = try? Data(contentsOf: rosterURL) {
            do {
                let roster = try decoder.decode(Roster.self, from: data)
                players = roster.players
                teams = roster.teams
            } catch {
                // Keep a copy before anything can overwrite it, so the data isn't lost for good.
                let backup = dir.appendingPathComponent("roster.unreadable-\(Int(Date().timeIntervalSince1970)).json")
                try? fm.copyItem(at: rosterURL, to: backup)
                loadError = "Your teams and players file couldn't be read, so Teams starts empty. A copy was kept on this phone. Matches and their scorecards are unaffected."
            }
        }
        let files = (try? fm.contentsOfDirectory(at: dir.appendingPathComponent("Matches"), includingPropertiesForKeys: nil)) ?? []
        let jsons = files.filter { $0.pathExtension == "json" }
        matches = jsons.compactMap { try? decoder.decode(Match.self, from: Data(contentsOf: $0)) }
        let unreadable = jsons.count - matches.count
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
            try encoder.encode(Roster(players: players, teams: teams)).write(to: rosterURL, options: .atomic)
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
