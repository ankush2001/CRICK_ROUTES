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
        do {
            try encoder.encode(match).write(to: matchURL(match.id), options: .atomic)
        } catch {
            loadError = "Couldn't save the match: \(error.localizedDescription)"
        }
    }

    func deleteMatch(_ id: String) {
        matches.removeAll { $0.id == id }
        try? fm.removeItem(at: matchURL(id))
    }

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
                loadError = "Your teams file couldn't be read."
            }
        }
        let files = (try? fm.contentsOfDirectory(at: dir.appendingPathComponent("Matches"), includingPropertiesForKeys: nil)) ?? []
        matches = files.filter { $0.pathExtension == "json" }.compactMap { try? decoder.decode(Match.self, from: Data(contentsOf: $0)) }
    }

    private func persistRoster() {
        do {
            try encoder.encode(Roster(players: players, teams: teams)).write(to: rosterURL, options: .atomic)
        } catch {
            loadError = "Couldn't save your teams: \(error.localizedDescription)"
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
