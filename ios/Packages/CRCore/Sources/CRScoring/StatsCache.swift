import Foundation

/// Memoises the expensive part of stats: replaying a match's events into a `MatchState`, and
/// the career lines built from those replays. Lists (players, leaderboards, Home, Me) ask for
/// the same numbers on every render; with the cache each match is replayed once per change.
///
/// Rules:
/// - A match's state is keyed by its id. Call `invalidate(matchID:)` whenever that match is
///   saved or deleted; it also drops every career line, since careers span all matches.
/// - Career lines are built for a set of matches. Asking with a different set (a match added,
///   removed or reordered) rebuilds them, so a missed invalidation can't mix two sets.
/// - Matches whose events don't replay are remembered as `nil` (and skipped by careers), the
///   same as `CareerStats`.
///
/// Match ids must be unique within a set (the app stores one file per id).
///
/// Results are identical to `CareerStats` and `Match.state()`; only the work is shared.
public struct StatsCache {
    private var states: [String: MatchState?] = [:]
    private var careerKey: [String]?
    private var replayed: [CareerStats.Replayed] = []
    private var batting: [PlayerID: BattingCareer] = [:]
    private var bowling: [PlayerID: BowlingCareer] = [:]

    /// How many match replays the cache has run (for tests and timing logs).
    public private(set) var replays = 0

    public init() {}

    /// The replayed state, or nil if the match's events don't replay.
    public mutating func state(of match: Match) -> MatchState? {
        if let cached = states[match.id] { return cached }
        replays += 1
        let state = try? match.state()
        states.updateValue(state, forKey: match.id)
        return state
    }

    public mutating func batting(_ player: PlayerID, in matches: [Match]) -> BattingCareer {
        prepareCareers(for: matches)
        if let c = batting[player] { return c }
        let c = CareerStats.batting(player, in: replayed)
        batting[player] = c
        return c
    }

    public mutating func bowling(_ player: PlayerID, in matches: [Match]) -> BowlingCareer {
        prepareCareers(for: matches)
        if let c = bowling[player] { return c }
        let c = CareerStats.bowling(player, in: replayed)
        bowling[player] = c
        return c
    }

    /// Same ranking as `CareerStats.leaderboard`, from cached careers.
    public mutating func leaderboard(_ metric: LeaderboardMetric, players: [ScoringPlayer], matches: [Match], limit: Int) -> [(PlayerID, Double)] {
        prepareCareers(for: matches)
        // Fill the memo first so the ranking closure doesn't need to mutate `self`.
        for p in players {
            switch metric {
            case .runs, .battingAverage, .strikeRate: _ = batting(p.id, in: matches)
            case .wickets, .economy: _ = bowling(p.id, in: matches)
            }
        }
        let bat = batting, bowl = bowling
        return CareerStats.leaderboard(metric, players: players, limit: limit,
                                       batting: { bat[$0] ?? BattingCareer() }, bowling: { bowl[$0] ?? BowlingCareer() })
    }

    /// Forget one match (saved or deleted) and every career line.
    public mutating func invalidate(matchID: String) {
        states.removeValue(forKey: matchID)
        invalidateCareers()
    }

    /// Forget everything (e.g. after reloading from disk).
    public mutating func invalidateAll() {
        states.removeAll()
        invalidateCareers()
    }

    private mutating func invalidateCareers() {
        careerKey = nil
        replayed = []
        batting.removeAll()
        bowling.removeAll()
    }

    private mutating func prepareCareers(for matches: [Match]) {
        let key = matches.map(\.id)
        guard key != careerKey else { return }
        invalidateCareers()
        careerKey = key
        replayed = matches.compactMap { m in state(of: m).map { CareerStats.Replayed(match: m, state: $0) } }
    }
}
