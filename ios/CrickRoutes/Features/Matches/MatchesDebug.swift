#if DEBUG
import Foundation
import CRScoring

/// Debug-only launch flags for deterministic screenshots of the Matches tab, e.g.
/// `-tab matches -demoLiveMatch -openScoring`
///
/// - `-demoLiveMatch`: seeds a T10 chase in progress ("demo_live") if it isn't in the store.
/// - `-demoPrompt newBowler|newBatter|openers`: re-seeds "demo_live" stopped at that prompt.
/// - `-demoFinishedMatch`: seeds a completed match ("demo_done") if it isn't in the store.
/// - `-openScoring`: opens the scoring screen of the first live match.
/// - `-openScorecard`: opens the scorecard of the first live match (else the most recent).
/// - `-openNewMatch`: opens the new-match setup.
///
/// Demo matches are saved as matches only; their teams aren't added to the roster.
enum MatchesDebug {
    @MainActor private static var didRun = false

    @MainActor
    static func prepare(store: ScoringStore) -> [MatchRoute]? {
        guard !didRun else { return nil }
        didRun = true
        let args = ProcessInfo.processInfo.arguments
        func flag(_ name: String) -> Bool { args.contains(name) }
        func value(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
            return args[i + 1]
        }

        let prompt = value("-demoPrompt").flatMap(Prompt.init(rawValue:))
        if flag("-demoLiveMatch") || prompt != nil, store.match("demo_live") == nil || prompt != nil {
            if let match = demoMatch(id: "demo_live", chaseBalls: 38, stopAt: prompt) { store.save(match) }
        }
        if flag("-demoFinishedMatch"), store.match("demo_done") == nil,
           let match = demoMatch(id: "demo_done", chaseBalls: nil, stopAt: nil, daysAgo: 2) {
            store.save(match)
        }

        let live = store.matchesByDate.first { $0.isLive }
        if flag("-openNewMatch") { return [.setup] }
        if flag("-openScoring"), let live { return [.scoring(live.id)] }
        if flag("-openScorecard"), let match = live ?? store.matchesByDate.first { return [.scorecard(match.id)] }
        return nil
    }

    // MARK: Demo match

    private static let strikers = ["Asha", "Ben", "Chen", "Dev", "Eli", "Farah", "Gus", "Hana", "Ivan", "Jai", "Kofi"]
    private static let titans = ["Leo", "Mira", "Nate", "Omar", "Priya", "Quinn", "Ravi", "Sam", "Tara", "Uma", "Vik"]
    /// Deliveries cycled through to script an innings.
    private static let firstInnings = ["1", "0", "4", "1", "0", "2", "wd", "6", "0", "1", "W:caught", "1", "4", "0", "lb1",
                                       "2", "1", "0", "6", "W:bowled", "1", "0", "2", "4", "nb", "1", "0", "1", "b2", "4",
                                       "0", "1", "W:lbw", "2", "1", "6", "0", "1"]
    private static let chase = ["0", "1", "1", "4", "0", "W:bowled", "1", "2", "0", "wd1", "1", "6", "0", "1", "W:caught",
                                "0", "2", "1", "4", "nb4", "0", "1", "1", "lb2", "0", "W:stumped", "1", "3"]

    /// A T10 between two demo sides, the first innings complete and the chase stopped after
    /// `chaseBalls` legal balls (or at `stopAt`), or played out when `chaseBalls` is nil.
    static func demoMatch(id: String, chaseBalls: Int?, stopAt: Prompt?, daysAgo: Double = 0) -> Match? {
        let a = TeamID("demo_strikers"), b = TeamID("demo_titans")
        let aPlayers = strikers.map { ScoringPlayer(id: PlayerID("demo_\($0.lowercased())"), name: $0) }
        let bPlayers = titans.map { ScoringPlayer(id: PlayerID("demo_\($0.lowercased())"), name: $0) }
        let teams = [
            ScoringTeam(id: a, name: "Strikers", shortName: "STR", colorHex: "#F97316", playerIDs: aPlayers.map(\.id)),
            ScoringTeam(id: b, name: "Titans", shortName: "TTN", colorHex: "#38BDF8", playerIDs: bPlayers.map(\.id)),
        ]
        let config = MatchConfig(id: id, teamA: a, teamB: b, oversPerInnings: 10, playersPerSide: 11, maxOversPerBowler: 2,
                                 date: Date().addingTimeInterval(-daysAgo * 86_400 - 3_600), venue: "Riverside Oval")
        var match = Match(config: config, teams: teams, players: aPlayers + bPlayers)
        do {
            try match.record(.toss(winner: b, decision: .bowl))
            try match.record(.startInnings(batting: a, striker: aPlayers[0].id, nonStriker: aPlayers[1].id, bowler: bPlayers[10].id))
            try play(&match, tokens: firstInnings, maxLegal: nil, stopAt: nil)
            if stopAt == .openers { return match }
            try match.record(.startInnings(batting: b, striker: bPlayers[0].id, nonStriker: bPlayers[1].id, bowler: aPlayers[10].id))
            try play(&match, tokens: chase, maxLegal: chaseBalls, stopAt: stopAt)
            return match
        } catch {
            assertionFailure("Demo match didn't replay: \(error)")
            return nil
        }
    }

    /// Plays `tokens` (cycled) through the engine until the innings ends, answering prompts
    /// with the first player yet to bat and the last eligible bowler.
    private static func play(_ match: inout Match, tokens: [String], maxLegal: Int?, stopAt: Prompt?) throws {
        var i = 0
        for _ in 0..<600 {
            let state = try match.state()
            guard let inn = state.currentInnings, !inn.isComplete else { return }
            let pastLimit = maxLegal.map { inn.legalBalls >= $0 } ?? false
            switch state.prompt {
            case .newBatter:
                if pastLimit && stopAt == .newBatter { return }
                try match.record(.newBatter(state.yetToBat[0]))
                continue
            case .newBowler:
                if pastLimit && stopAt == .newBowler { return }
                guard let bowler = state.eligibleBowlers.last else { return }
                try match.record(.newBowler(bowler))
                continue
            case nil:
                if pastLimit && stopAt == nil { return }
            default:
                return
            }
            let fielders = match.team(inn.bowlingTeam)?.playerIDs ?? []
            try match.record(.ball(ball(tokens[i % tokens.count], striker: state.striker!, fielder: fielders[(i * 7) % fielders.count])))
            i += 1
        }
    }

    private static func ball(_ token: String, striker: PlayerID, fielder: PlayerID) -> BallEvent {
        if token.hasPrefix("W:") {
            let kind = DismissalKind(rawValue: String(token.dropFirst(2))) ?? .bowled
            return .out(kind, striker, fielder: kind == .caught || kind == .stumped ? fielder : nil)
        }
        if token.hasPrefix("wd") { return .wide(Int(token.dropFirst(2)) ?? 0) }
        if token.hasPrefix("nb") {
            let bat = Int(token.dropFirst(2)) ?? 0
            return .noBall(bat: bat, boundary: bat == 4 || bat == 6)
        }
        if token.hasPrefix("lb") { return .legByes(Int(token.dropFirst(2)) ?? 1) }
        if token.hasPrefix("b") { return .byes(Int(token.dropFirst(1)) ?? 1) }
        let runs = Int(token) ?? 0
        return runs == 4 ? .four : runs == 6 ? .six : .runs(runs)
    }
}
#endif
