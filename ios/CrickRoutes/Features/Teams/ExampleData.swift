import Foundation
import CRContract
import CRScoring

/// Example teams, players and completed matches, so a new user can see what stats and
/// leaderboards look like before scoring anything.
///
/// Everything is deterministic (seeded, no `Date()`-dependent randomness) and every match is
/// built through `Match.record`, so the engine validates each ball and the stats shown are the
/// engine's own. All IDs start with `example_` so the set can be recognised and removed.
/// Pure Foundation + CRScoring: no UI, so it can be exercised from a test harness.
enum ExampleData {
    static let idPrefix = "example_"

    static func isExample(_ id: PlayerID) -> Bool { id.rawValue.hasPrefix(idPrefix) }
    static func isExample(_ id: TeamID) -> Bool { id.rawValue.hasPrefix(idPrefix) }
    static func isExample(matchID: String) -> Bool { matchID.hasPrefix(idPrefix) }

    struct Content {
        var players: [ScoringPlayer]
        var teams: [ScoringTeam]
        var matches: [Match]
    }

    /// Two XIs and three completed 20-over matches, played `daysAgo` days before `now`.
    static func make(now: Date) -> Content {
        let rangers = side(key: "rangers", name: "Riverside Rangers", short: "RR", color: TeamPalette.colors[0].hex, roster: rangersRoster)
        let hawks = side(key: "hawks", name: "Harbour Hawks", short: "HH", color: TeamPalette.colors[1].hex, roster: hawksRoster)
        let players = rangers.players + hawks.players
        let fixtures: [(id: String, seed: UInt64, daysAgo: Double, venue: String)] = [
            ("example_match_1", seeds[0], 20, "Riverside Oval"),
            ("example_match_2", seeds[1], 13, "Harbour Park"),
            ("example_match_3", seeds[2], 6, "Riverside Oval"),
        ]
        let matches = fixtures.compactMap { f in
            play(id: f.id, seed: f.seed, date: now.addingTimeInterval(-f.daysAgo * 86_400), venue: f.venue,
                 teams: [rangers.team, hawks.team], players: players)
        }
        return Content(players: players, teams: [rangers.team, hawks.team], matches: matches)
    }

    /// Seeds chosen for a varied set: two close finishes, a win each way and several fifties.
    static let seeds: [UInt64] = [4, 31, 33]

    // MARK: Rosters (batting order)

    private typealias Entry = (name: String, role: PlayerRole, hand: BattingHand, bowling: BowlingStyle)

    private static let rangersRoster: [Entry] = [
        ("Arjun Mehta", .batter, .right, .none),
        ("Tom Whitaker", .wicketKeeper, .left, .none),
        ("Kwame Mensah", .batter, .right, .spin),
        ("Sofia Álvarez", .allRounder, .right, .pace),
        ("Imran Qureshi", .batter, .left, .none),
        ("Liam O'Connor", .allRounder, .right, .spin),
        ("Nikhil Rao", .allRounder, .left, .pace),
        ("Daniel Okafor", .bowler, .right, .pace),
        ("Hiro Tanaka", .bowler, .right, .spin),
        ("Ethan Brooks", .bowler, .right, .pace),
        ("Mateo Silva", .bowler, .left, .pace),
    ]

    private static let hawksRoster: [Entry] = [
        ("Priya Nair", .batter, .right, .none),
        ("James Carter", .batter, .left, .none),
        ("Zain Abbasi", .wicketKeeper, .right, .none),
        ("Ruan van der Merwe", .allRounder, .right, .pace),
        ("Chen Wei", .batter, .right, .spin),
        ("Marcus Johnson", .allRounder, .left, .spin),
        ("Rahul Iyer", .allRounder, .right, .pace),
        ("Oliver Hughes", .bowler, .right, .pace),
        ("Samir Haddad", .bowler, .right, .spin),
        ("Kieran Walsh", .bowler, .left, .pace),
        ("Tendai Moyo", .bowler, .right, .pace),
    ]

    private static func side(key: String, name: String, short: String, color: String, roster: [Entry]) -> (team: ScoringTeam, players: [ScoringPlayer]) {
        let players = roster.enumerated().map { i, e in
            ScoringPlayer(id: PlayerID("\(idPrefix)\(key)_\(i + 1)"), name: e.name, role: e.role,
                          battingHand: e.hand, bowlingStyle: e.bowling)
        }
        let team = ScoringTeam(id: TeamID("\(idPrefix)\(key)"), name: name, shortName: short, colorHex: color,
                               playerIDs: players.map(\.id))
        return (team, players)
    }

    // MARK: Simulation

    /// Plays one 20-over match ball by ball through the engine. Returns nil only if the engine
    /// rejects an event, which would be a bug in this generator.
    static func play(id: String, seed: UInt64, date: Date, venue: String, teams: [ScoringTeam], players: [ScoringPlayer]) -> Match? {
        var rng = SplitMix64(seed: seed)
        let config = MatchConfig(id: id, teamA: teams[0].id, teamB: teams[1].id, oversPerInnings: 20, playersPerSide: 11,
                                 maxOversPerBowler: 4, date: date, venue: venue)
        var match = Match(config: config, teams: teams, players: players)
        let byID = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
        do {
            let tossWinner = teams[rng.roll(2)]
            let decision: TossDecision = rng.roll(10) < 6 ? .bat : .bowl
            try match.record(.toss(winner: tossWinner.id, decision: decision))
            let first = decision == .bat ? tossWinner : teams.first { $0.id != tossWinner.id }!
            let second = teams.first { $0.id != first.id }!
            for (batting, bowling) in [(first, second), (second, first)] {
                let plan = bowlingPlan(bowling, players: byID)
                try match.record(.startInnings(batting: batting.id, striker: batting.playerIDs[0],
                                               nonStriker: batting.playerIDs[1], bowler: plan[0]))
                try playInnings(&match, batting: batting, bowling: bowling, plan: plan, players: byID, rng: &rng)
            }
            return match
        } catch {
            assertionFailure("Example match \(id) didn't replay: \(error)")
            return nil
        }
    }

    /// Up to six bowlers: specialists first, then all-rounders, then part-timers.
    private static func bowlingPlan(_ team: ScoringTeam, players: [PlayerID: ScoringPlayer]) -> [PlayerID] {
        func rank(_ p: ScoringPlayer) -> Int {
            switch p.role { case .bowler: 0; case .allRounder: 1; default: 2 }
        }
        let bowlers = team.playerIDs.compactMap { players[$0] }.filter { ($0.bowlingStyle ?? .none) != .none }
        let ordered = bowlers.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
        return ordered.prefix(6).map(\.element.id)
    }

    private static func playInnings(_ match: inout Match, batting: ScoringTeam, bowling: ScoringTeam, plan: [PlayerID],
                                    players: [PlayerID: ScoringPlayer], rng: inout SplitMix64) throws {
        let keeper = bowling.playerIDs.first { players[$0]?.role == .wicketKeeper }
        for _ in 0..<1_000 {
            let state = try match.state()
            guard let inn = state.currentInnings, !inn.isComplete else { return }
            switch state.prompt {
            case .newBatter:
                try match.record(.newBatter(state.yetToBat[0]))
            case .newBowler:
                // Fewest balls so far in this innings, then plan order.
                let eligible = plan.filter(state.eligibleBowlers.contains)
                let pick = eligible.min { (inn.bowler($0)?.legalBalls ?? 0) < (inn.bowler($1)?.legalBalls ?? 0) }
                    ?? state.eligibleBowlers.first
                guard let pick else { return }
                try match.record(.newBowler(pick))
            case nil:
                guard let striker = state.striker, let bowler = state.bowler else { return }
                let position = batting.playerIDs.firstIndex(of: striker) ?? 10
                let spinner = players[bowler]?.bowlingStyle == .spin
                let fielder = bowling.playerIDs[rng.roll(bowling.playerIDs.count)]
                try match.record(.ball(delivery(position: position, striker: striker, spinner: spinner,
                                                fielder: fielder, keeper: keeper, rng: &rng)))
            default:
                return
            }
        }
    }

    /// One delivery. Top-order batters score faster and get out less often.
    private static func delivery(position: Int, striker: PlayerID, spinner: Bool, fielder: PlayerID, keeper: PlayerID?,
                                 rng: inout SplitMix64) -> BallEvent {
        let r = rng.roll(1_000)
        if r < 24 { return .wide() }
        if r < 32 { return .noBall(bat: rng.roll(2)) }
        if r < 44 { return .legByes(1) }
        if r < 48 { return .byes(1) }

        let outChance = [48, 48, 50, 52, 56, 62, 72, 88, 105, 120, 130][min(position, 10)]
        if rng.roll(1_000) < outChance {
            let k = rng.roll(100)
            if k < 50 { return .out(.caught, striker, fielder: k < 8 ? (keeper ?? fielder) : fielder) }
            if k < 70 { return .out(.bowled, striker) }
            if k < 83 { return .out(.lbw, striker) }
            if k < 92 { return .out(.runOut, striker, fielder: fielder) }
            if spinner, let keeper { return .out(.stumped, striker, fielder: keeper) }
            return .out(.caught, striker, fielder: fielder)
        }

        // Cumulative per-mille: dot, 1, 2, 3, 4, 6.
        let table = position < 6 ? [370, 690, 790, 800, 935, 1_000] : [480, 780, 860, 870, 960, 1_000]
        let x = rng.roll(1_000)
        switch table.firstIndex(where: { x < $0 }) ?? 0 {
        case 0: return .dot
        case 1: return .runs(1)
        case 2: return .runs(2)
        case 3: return .runs(3)
        case 4: return .four
        default: return .six
        }
    }
}

/// Small deterministic PRNG, so example data is identical on every device and run.
struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform-enough integer in `0..<n`.
    mutating func roll(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) }
}
