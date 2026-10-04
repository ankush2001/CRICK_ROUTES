import Foundation

/// Career batting, aggregated over matches (docs/SCORING.md §6).
public struct BattingCareer: Sendable, Hashable {
    /// Matches where the player was in either team's squad.
    public var matches: Int
    /// Innings in which the player came to the crease.
    public var innings: Int
    /// Innings not dismissed (retired hurt counts as not out).
    public var notOuts: Int
    public var runs: Int
    public var balls: Int
    public var highest: Int
    /// The highest score was not out (preferred when an out and a not-out innings tie).
    public var highestNotOut: Bool
    public var fours: Int
    public var sixes: Int
    /// Innings of 50–99.
    public var fifties: Int
    /// Innings of 100 or more.
    public var hundreds: Int
    /// Dismissed for 0.
    public var ducks: Int

    public init(matches: Int = 0, innings: Int = 0, notOuts: Int = 0, runs: Int = 0, balls: Int = 0, highest: Int = 0,
                highestNotOut: Bool = false, fours: Int = 0, sixes: Int = 0, fifties: Int = 0, hundreds: Int = 0, ducks: Int = 0) {
        self.matches = matches
        self.innings = innings
        self.notOuts = notOuts
        self.runs = runs
        self.balls = balls
        self.highest = highest
        self.highestNotOut = highestNotOut
        self.fours = fours
        self.sixes = sixes
        self.fifties = fifties
        self.hundreds = hundreds
        self.ducks = ducks
    }

    public var dismissals: Int { innings - notOuts }
    /// Runs per dismissal; `nil` with no dismissals (shown as "—").
    public var average: Double? { dismissals > 0 ? Double(runs) / Double(dismissals) : nil }
    /// Runs per 100 balls; `nil` with no balls faced.
    public var strikeRate: Double? { balls > 0 ? Double(runs) * 100 / Double(balls) : nil }
}

/// Career bowling, aggregated over matches (docs/SCORING.md §6).
public struct BowlingCareer: Sendable, Hashable {
    /// Innings in which the player bowled at least one delivery.
    public var innings: Int
    public var legalBalls: Int
    public var runsConceded: Int
    public var wickets: Int
    public var maidens: Int
    public var fiveWicketHauls: Int
    /// Best figures in one innings: most wickets, then fewest runs. `nil` if never bowled.
    public var bestWickets: Int?
    public var bestRuns: Int?
    /// Overs bowled as a decimal, per match `ballsPerOver` (so 6- and 8-ball overs mix correctly).
    public var oversBowled: Double

    public init(innings: Int = 0, legalBalls: Int = 0, runsConceded: Int = 0, wickets: Int = 0, maidens: Int = 0,
                fiveWicketHauls: Int = 0, bestWickets: Int? = nil, bestRuns: Int? = nil, oversBowled: Double = 0) {
        self.innings = innings
        self.legalBalls = legalBalls
        self.runsConceded = runsConceded
        self.wickets = wickets
        self.maidens = maidens
        self.fiveWicketHauls = fiveWicketHauls
        self.bestWickets = bestWickets
        self.bestRuns = bestRuns
        self.oversBowled = oversBowled
    }

    /// Best figures as `(wickets, runs)`, e.g. `(3, 12)` for "3/12".
    public var best: (wickets: Int, runs: Int)? {
        guard let bestWickets, let bestRuns else { return nil }
        return (bestWickets, bestRuns)
    }

    /// Runs per wicket; `nil` with no wickets.
    public var average: Double? { wickets > 0 ? Double(runsConceded) / Double(wickets) : nil }
    /// Runs per over; `nil` with no legal balls.
    public var economy: Double? { legalBalls > 0 && oversBowled > 0 ? Double(runsConceded) / oversBowled : nil }
    /// Legal balls per wicket; `nil` with no wickets.
    public var strikeRate: Double? { wickets > 0 ? Double(legalBalls) / Double(wickets) : nil }
}

public enum LeaderboardMetric: String, Sendable, Hashable, CaseIterable {
    case runs, wickets, battingAverage, strikeRate, economy

    /// Economy ranks low-to-high; everything else high-to-low.
    public var higherIsBetter: Bool { self != .economy }
}

public enum CareerStats {
    /// Leaderboard minimum sample for batting average and batting strike rate.
    public static let minimumInnings = 3
    /// Leaderboard minimum sample for economy.
    public static let minimumLegalBalls = 30

    public static func batting(_ player: PlayerID, in matches: [Match]) -> BattingCareer {
        batting(player, in: replay(matches))
    }

    public static func bowling(_ player: PlayerID, in matches: [Match]) -> BowlingCareer {
        bowling(player, in: replay(matches))
    }

    /// Players ranked by `metric`, best first, at most `limit`. Players below the minimum
    /// sample (or with no value) are left out; ties keep the order of `players`.
    public static func leaderboard(_ metric: LeaderboardMetric, players: [ScoringPlayer], matches: [Match], limit: Int) -> [(PlayerID, Double)] {
        let replayed = replay(matches)
        return leaderboard(metric, players: players, limit: limit,
                           batting: { batting($0, in: replayed) }, bowling: { bowling($0, in: replayed) })
    }

    // House rules (v0.4): the same numbers over the matches a `StatsFormatFilter` counts, so
    // box and house-rule cricket is never mixed into standard careers silently.

    public static func batting(_ player: PlayerID, in matches: [Match], filter: StatsFormatFilter) -> BattingCareer {
        batting(player, in: filter.apply(matches))
    }

    public static func bowling(_ player: PlayerID, in matches: [Match], filter: StatsFormatFilter) -> BowlingCareer {
        bowling(player, in: filter.apply(matches))
    }

    public static func leaderboard(_ metric: LeaderboardMetric, players: [ScoringPlayer], matches: [Match], limit: Int,
                                   filter: StatsFormatFilter) -> [(PlayerID, Double)] {
        leaderboard(metric, players: players, matches: filter.apply(matches), limit: limit)
    }

    /// The ranking rule, with the career lookups supplied by the caller (so `StatsCache` can
    /// reuse its memoised careers).
    static func leaderboard(_ metric: LeaderboardMetric, players: [ScoringPlayer], limit: Int,
                            batting: (PlayerID) -> BattingCareer, bowling: (PlayerID) -> BowlingCareer) -> [(PlayerID, Double)] {
        var rows: [(index: Int, id: PlayerID, value: Double)] = []
        for (index, player) in players.enumerated() {
            let value: Double?
            switch metric {
            case .runs:
                let b = batting(player.id)
                value = b.innings > 0 ? Double(b.runs) : nil
            case .battingAverage:
                let b = batting(player.id)
                value = b.innings >= minimumInnings ? b.average : nil
            case .strikeRate:
                let b = batting(player.id)
                value = b.innings >= minimumInnings ? b.strikeRate : nil
            case .wickets:
                let b = bowling(player.id)
                value = b.innings > 0 ? Double(b.wickets) : nil
            case .economy:
                let b = bowling(player.id)
                value = b.legalBalls >= minimumLegalBalls ? b.economy : nil
            }
            if let value { rows.append((index, player.id, value)) }
        }
        rows.sort { a, b in
            if a.value != b.value { return metric.higherIsBetter ? a.value > b.value : a.value < b.value }
            return a.index < b.index
        }
        return rows.prefix(max(0, limit)).map { ($0.id, $0.value) }
    }

    // MARK: Internals

    struct Replayed {
        var match: Match
        var state: MatchState
    }

    /// Matches whose events don't replay are skipped rather than counted wrongly.
    static func replay(_ matches: [Match]) -> [Replayed] {
        matches.compactMap { m in (try? m.state()).map { Replayed(match: m, state: $0) } }
    }

    static func batting(_ player: PlayerID, in matches: [Replayed]) -> BattingCareer {
        var c = BattingCareer()
        for r in matches {
            let squads = r.match.currentTeams.filter { $0.id == r.match.config.teamA || $0.id == r.match.config.teamB }
            if squads.contains(where: { $0.playerIDs.contains(player) }) { c.matches += 1 }
            for innings in r.state.innings {
                guard let line = innings.batter(player) else { continue }
                c.innings += 1
                if !line.isOut { c.notOuts += 1 }
                c.runs += line.runs
                c.balls += line.balls
                c.fours += line.fours
                c.sixes += line.sixes
                if line.runs >= 100 { c.hundreds += 1 } else if line.runs >= 50 { c.fifties += 1 }
                if line.isOut && line.runs == 0 { c.ducks += 1 }
                if c.innings == 1 || line.runs > c.highest || (line.runs == c.highest && !line.isOut) {
                    c.highest = line.runs
                    c.highestNotOut = !line.isOut
                }
            }
        }
        return c
    }

    static func bowling(_ player: PlayerID, in matches: [Replayed]) -> BowlingCareer {
        var c = BowlingCareer()
        for r in matches {
            for innings in r.state.innings {
                guard let line = innings.bowler(player), line.legalBalls > 0 || line.wides > 0 || line.noBalls > 0 else { continue }
                c.innings += 1
                c.legalBalls += line.legalBalls
                c.runsConceded += line.runsConceded
                c.wickets += line.wickets
                c.maidens += line.maidens
                c.oversBowled += Double(line.legalBalls) / Double(max(1, line.ballsPerOver))
                if line.wickets >= 5 { c.fiveWicketHauls += 1 }
                if let w = c.bestWickets, let runs = c.bestRuns,
                   line.wickets < w || (line.wickets == w && line.runsConceded >= runs) {
                    continue
                }
                c.bestWickets = line.wickets
                c.bestRuns = line.runsConceded
            }
        }
        return c
    }
}
