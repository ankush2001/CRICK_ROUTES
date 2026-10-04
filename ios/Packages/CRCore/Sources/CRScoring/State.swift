import Foundation

/// "14.3" for 87 legal balls of 6.
public func oversText(legalBalls: Int, ballsPerOver: Int) -> String {
    let bpo = max(1, ballsPerOver)
    return "\(legalBalls / bpo).\(legalBalls % bpo)"
}

/// Runs per over, `nil` when no legal ball has been bowled.
func perOver(runs: Int, legalBalls: Int, ballsPerOver: Int) -> Double? {
    guard legalBalls > 0, ballsPerOver > 0 else { return nil }
    return Double(runs) * Double(ballsPerOver) / Double(legalBalls)
}

public struct BatterLine: Sendable, Hashable {
    public var player: PlayerID
    public var runs: Int
    public var balls: Int
    public var fours: Int
    public var sixes: Int
    public var dismissal: Wicket?
    /// The bowler, when the dismissal is credited to them (law 7).
    public var dismissedBy: PlayerID?
    /// Retired hurt: not out, and in V1 does not return.
    public var retiredHurt: Bool
    /// House rules (v0.4): retired not out on reaching `HouseRules.retireAt`, and not (yet) back.
    public var retiredAtCap: Bool

    public init(player: PlayerID, runs: Int = 0, balls: Int = 0, fours: Int = 0, sixes: Int = 0,
                dismissal: Wicket? = nil, dismissedBy: PlayerID? = nil, retiredHurt: Bool = false, retiredAtCap: Bool = false) {
        self.player = player
        self.runs = runs
        self.balls = balls
        self.fours = fours
        self.sixes = sixes
        self.dismissal = dismissal
        self.dismissedBy = dismissedBy
        self.retiredHurt = retiredHurt
        self.retiredAtCap = retiredAtCap
    }

    public var isOut: Bool { dismissal != nil }
    /// Runs per 100 balls; `nil` when `balls == 0`.
    public var strikeRate: Double? { balls > 0 ? Double(runs) * 100 / Double(balls) : nil }
}

public struct BowlerLine: Sendable, Hashable {
    public var player: PlayerID
    public var legalBalls: Int
    public var maidens: Int
    /// Bat runs, wides and no-ball penalties. Byes and leg byes are not charged.
    public var runsConceded: Int
    public var wickets: Int
    /// Number of wides bowled (the runs are in `runsConceded`).
    public var wides: Int
    /// Number of no-balls bowled.
    public var noBalls: Int
    public var ballsPerOver: Int

    public init(player: PlayerID, legalBalls: Int = 0, maidens: Int = 0, runsConceded: Int = 0, wickets: Int = 0,
                wides: Int = 0, noBalls: Int = 0, ballsPerOver: Int = 6) {
        self.player = player
        self.legalBalls = legalBalls
        self.maidens = maidens
        self.runsConceded = runsConceded
        self.wickets = wickets
        self.wides = wides
        self.noBalls = noBalls
        self.ballsPerOver = ballsPerOver
    }

    /// "3.2"
    public var oversText: String { CRScoring.oversText(legalBalls: legalBalls, ballsPerOver: ballsPerOver) }
    /// Runs conceded per over; `nil` when `legalBalls == 0`.
    public var economy: Double? { perOver(runs: runsConceded, legalBalls: legalBalls, ballsPerOver: ballsPerOver) }
}

/// Team extras, in runs.
public struct Extras: Sendable, Hashable {
    /// Wide penalties plus runs run or boundaries off wides.
    public var wides: Int
    /// No-ball penalties only.
    public var noBalls: Int
    /// Byes, including byes/leg byes run off a no-ball (see contract/scoring/README.md).
    public var byes: Int
    public var legByes: Int

    public init(wides: Int = 0, noBalls: Int = 0, byes: Int = 0, legByes: Int = 0) {
        self.wides = wides
        self.noBalls = noBalls
        self.byes = byes
        self.legByes = legByes
    }

    public var total: Int { wides + noBalls + byes + legByes }
}

public struct FallOfWicket: Sendable, Hashable {
    public var wicketNumber: Int
    /// Team score including runs off the dismissal ball.
    public var runs: Int
    /// Legal balls bowled in the innings, including the dismissal ball if it was legal.
    public var ballsIntoInnings: Int
    public var batter: PlayerID

    public init(wicketNumber: Int, runs: Int, ballsIntoInnings: Int, batter: PlayerID) {
        self.wicketNumber = wicketNumber
        self.runs = runs
        self.ballsIntoInnings = ballsIntoInnings
        self.batter = batter
    }
}

public struct OverSummary: Sendable, Hashable {
    /// 1-based.
    public var number: Int
    /// Who bowled the first delivery of the over.
    public var bowler: PlayerID
    /// Everything the batting side scored in the over, extras included.
    public var runs: Int
    public var wickets: Int
    /// Every delivery in order, wides and no-balls included.
    public var balls: [BallEvent]
    /// `ballsPerOver` legal balls have been bowled. The last over of an innings may be partial.
    public var isComplete: Bool
    /// Balls that count towards the over: legal balls, plus no-balls when the house rules say
    /// they aren't re-bowled (v0.4).
    public var legalBalls: Int

    public init(number: Int, bowler: PlayerID, runs: Int = 0, wickets: Int = 0, balls: [BallEvent] = [], isComplete: Bool = false,
                legalBalls: Int? = nil) {
        self.number = number
        self.bowler = bowler
        self.runs = runs
        self.wickets = wickets
        self.balls = balls
        self.isComplete = isComplete
        self.legalBalls = legalBalls ?? balls.filter(\.isLegal).count
    }
}

public struct InningsState: Sendable, Hashable {
    public var battingTeam: TeamID
    public var bowlingTeam: TeamID
    public var runs: Int
    public var wickets: Int
    public var legalBalls: Int
    public var extras: Extras
    /// In batting order.
    public var batting: [BatterLine]
    /// In order of first delivery (the current bowler is listed even before their first ball).
    public var bowling: [BowlerLine]
    public var fallOfWickets: [FallOfWicket]
    /// Completed overs plus the one in progress (last).
    public var overs: [OverSummary]
    /// Second innings only.
    public var target: Int?
    public var isComplete: Bool
    public var ballsPerOver: Int
    /// `oversPerInnings × ballsPerOver`.
    public var maxLegalBalls: Int

    public init(battingTeam: TeamID, bowlingTeam: TeamID, runs: Int = 0, wickets: Int = 0, legalBalls: Int = 0,
                extras: Extras = Extras(), batting: [BatterLine] = [], bowling: [BowlerLine] = [],
                fallOfWickets: [FallOfWicket] = [], overs: [OverSummary] = [], target: Int? = nil,
                isComplete: Bool = false, ballsPerOver: Int = 6, maxLegalBalls: Int) {
        self.battingTeam = battingTeam
        self.bowlingTeam = bowlingTeam
        self.runs = runs
        self.wickets = wickets
        self.legalBalls = legalBalls
        self.extras = extras
        self.batting = batting
        self.bowling = bowling
        self.fallOfWickets = fallOfWickets
        self.overs = overs
        self.target = target
        self.isComplete = isComplete
        self.ballsPerOver = ballsPerOver
        self.maxLegalBalls = maxLegalBalls
    }

    /// "14.3"
    public var oversText: String { CRScoring.oversText(legalBalls: legalBalls, ballsPerOver: ballsPerOver) }
    /// Runs per over; `nil` before the first legal ball.
    public var runRate: Double? { perOver(runs: runs, legalBalls: legalBalls, ballsPerOver: ballsPerOver) }
    /// Legal balls left in the innings.
    public var ballsRemaining: Int { max(0, maxLegalBalls - legalBalls) }
    /// Second innings only: runs still needed to win (`nil` otherwise or once complete).
    public var runsNeeded: Int? {
        guard let target, !isComplete else { return nil }
        return max(0, target - runs)
    }
    /// Second innings only: runs needed per over from the balls left; `nil` once complete.
    public var requiredRunRate: Double? {
        guard let runsNeeded, ballsRemaining > 0 else { return nil }
        return perOver(runs: runsNeeded, legalBalls: ballsRemaining, ballsPerOver: ballsPerOver)
    }

    public func batter(_ id: PlayerID) -> BatterLine? { batting.first { $0.player == id } }
    public func bowler(_ id: PlayerID) -> BowlerLine? { bowling.first { $0.player == id } }
}

/// What the UI must ask the scorer next. `nil` on `MatchState.prompt` means "ready for a ball".
public enum Prompt: String, Sendable, Hashable, CaseIterable { case toss, openers, newBatter, newBowler, matchOver }

public struct MatchState: Sendable, Hashable {
    public var innings: [InningsState]
    public var striker: PlayerID?
    public var nonStriker: PlayerID?
    public var bowler: PlayerID?
    /// What the UI must ask next; `nil` = ready for a ball.
    public var prompt: Prompt?
    public var result: MatchResult?
    /// Batting-side players who have not batted yet, in squad order (the new-batter list). With
    /// `HouseRules.retiredCanReturn`, once everyone has batted: the batters retired at the cap,
    /// in batting order.
    public var yetToBat: [PlayerID]
    /// Bowling-side players allowed to bowl now: excludes whoever bowled the previous over
    /// and anyone at `maxOversPerBowler`.
    public var eligibleBowlers: [PlayerID]
    /// House rules (v0.4): the next delivery is a free hit (only a run out can dismiss).
    public var isFreeHit: Bool
    /// House rules (v0.4): the last batter is batting alone (`nonStriker` is nil, they keep strike).
    public var lastManStanding: Bool

    public init(innings: [InningsState] = [], striker: PlayerID? = nil, nonStriker: PlayerID? = nil, bowler: PlayerID? = nil,
                prompt: Prompt? = nil, result: MatchResult? = nil, yetToBat: [PlayerID] = [], eligibleBowlers: [PlayerID] = [],
                isFreeHit: Bool = false, lastManStanding: Bool = false) {
        self.innings = innings
        self.striker = striker
        self.nonStriker = nonStriker
        self.bowler = bowler
        self.prompt = prompt
        self.result = result
        self.yetToBat = yetToBat
        self.eligibleBowlers = eligibleBowlers
        self.isFreeHit = isFreeHit
        self.lastManStanding = lastManStanding
    }

    /// The innings being played, or the last one played.
    public var currentInnings: InningsState? { innings.last }
    /// The over in progress (or the one just completed).
    public var thisOver: OverSummary? { innings.last?.overs.last }
    public var isMatchOver: Bool { result != nil }
}

public enum MatchResult: Sendable, Hashable {
    case won(team: TeamID, byRuns: Int)
    case wonByWickets(team: TeamID, wickets: Int, ballsRemaining: Int)
    case tie
    /// The chase was ended with `.endInnings` before a result.
    case noResult

    public var winner: TeamID? {
        switch self {
        case let .won(team, _), let .wonByWickets(team, _, _): team
        case .tie, .noResult: nil
        }
    }

    /// "Strikers won by 23 runs", "Strikers won by 4 wickets (12 balls left)", "Match tied", "No result".
    /// The balls-left note is omitted when the chase finished on the last ball.
    public func text(teams: [ScoringTeam]) -> String {
        func name(_ id: TeamID) -> String { teams.first { $0.id == id }?.name ?? id.rawValue }
        func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        switch self {
        case let .won(team, runs):
            return "\(name(team)) won by \(plural(runs, "run"))"
        case let .wonByWickets(team, wickets, balls):
            let base = "\(name(team)) won by \(plural(wickets, "wicket"))"
            return balls > 0 ? "\(base) (\(plural(balls, "ball")) left)" : base
        case .tie:
            return "Match tied"
        case .noResult:
            return "No result"
        }
    }
}

public enum ScoringError: Error, Equatable, Sendable {
    /// e.g. `.ball` while `prompt == .newBatter`.
    case notExpected(MatchEvent)
    /// Not in the squad of the side it was used for.
    case unknownPlayer(PlayerID)
    case playerAlreadyOut(PlayerID)
    case bowlerCannotBowlConsecutiveOvers(PlayerID)
    case bowlerOverLimit(PlayerID)
    /// e.g. caught off a wide, negative runs.
    case invalidBall(String)
    case matchOver
    /// A correction (v0.3) that can't be applied: the reason says why, in words a scorer
    /// understands (`CorrectionRejection.message`).
    case invalidCorrection(CorrectionRejection)

    /// Stable name used by the golden fixtures (`"expectError"`).
    public var code: String {
        switch self {
        case .notExpected: "notExpected"
        case .unknownPlayer: "unknownPlayer"
        case .playerAlreadyOut: "playerAlreadyOut"
        case .bowlerCannotBowlConsecutiveOvers: "bowlerCannotBowlConsecutiveOvers"
        case .bowlerOverLimit: "bowlerOverLimit"
        case .invalidBall: "invalidBall"
        case .matchOver: "matchOver"
        case let .invalidCorrection(reason): "invalidCorrection.\(reason.code)"
        }
    }
}
