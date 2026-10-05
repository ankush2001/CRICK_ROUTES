package app.crickroutes.core.scoring

// The derived state of a match: scorecard lines, innings, prompts and the result.
// Swift: CRScoring/State.swift. Every type here is immutable; the reducer builds new values.

/** "14.3" for 87 legal balls of 6. */
public fun oversText(legalBalls: Int, ballsPerOver: Int): String {
    val bpo = maxOf(1, ballsPerOver)
    return "${legalBalls / bpo}.${legalBalls % bpo}"
}

/** Runs per over, null when no legal ball has been bowled. */
internal fun perOver(runs: Int, legalBalls: Int, ballsPerOver: Int): Double? {
    if (legalBalls <= 0 || ballsPerOver <= 0) return null
    return runs.toDouble() * ballsPerOver.toDouble() / legalBalls.toDouble()
}

public data class BatterLine(
    val player: PlayerID,
    val runs: Int = 0,
    val balls: Int = 0,
    val fours: Int = 0,
    val sixes: Int = 0,
    val dismissal: Wicket? = null,
    /** The bowler, when the dismissal is credited to them (law 7). */
    val dismissedBy: PlayerID? = null,
    /** Retired hurt: not out, and in V1 does not return. */
    val retiredHurt: Boolean = false,
    /** House rules (v0.4): retired not out on reaching `HouseRules.retireAt`, and not (yet) back. */
    val retiredAtCap: Boolean = false,
) {
    val isOut: Boolean get() = dismissal != null

    /** Runs per 100 balls; null when `balls == 0`. */
    val strikeRate: Double? get() = if (balls > 0) runs.toDouble() * 100 / balls.toDouble() else null
}

public data class BowlerLine(
    val player: PlayerID,
    val legalBalls: Int = 0,
    val maidens: Int = 0,
    /** Bat runs, wides and no-ball penalties. Byes and leg byes are not charged. */
    val runsConceded: Int = 0,
    val wickets: Int = 0,
    /** Number of wides bowled (the runs are in [runsConceded]). */
    val wides: Int = 0,
    /** Number of no-balls bowled. */
    val noBalls: Int = 0,
    val ballsPerOver: Int = 6,
) {
    /** "3.2" */
    val oversText: String get() = oversText(legalBalls, ballsPerOver)

    /** Runs conceded per over; null when `legalBalls == 0`. */
    val economy: Double? get() = perOver(runsConceded, legalBalls, ballsPerOver)
}

/** Team extras, in runs. */
public data class Extras(
    /** Wide penalties plus runs run or boundaries off wides. */
    val wides: Int = 0,
    /** No-ball penalties only. */
    val noBalls: Int = 0,
    /** Byes, including byes/leg byes run off a no-ball (see contract/scoring/README.md). */
    val byes: Int = 0,
    val legByes: Int = 0,
) {
    val total: Int get() = wides + noBalls + byes + legByes
}

public data class FallOfWicket(
    val wicketNumber: Int,
    /** Team score including runs off the dismissal ball. */
    val runs: Int,
    /** Legal balls bowled in the innings, including the dismissal ball if it was legal. */
    val ballsIntoInnings: Int,
    val batter: PlayerID,
)

public data class OverSummary(
    /** 1-based. */
    val number: Int,
    /** Who bowled the first delivery of the over. */
    val bowler: PlayerID,
    /** Everything the batting side scored in the over, extras included. */
    val runs: Int = 0,
    val wickets: Int = 0,
    /** Every delivery in order, wides and no-balls included. */
    val balls: List<BallEvent> = emptyList(),
    /** `ballsPerOver` legal balls have been bowled. The last over of an innings may be partial. */
    val isComplete: Boolean = false,
    /** Balls that count towards the over: legal balls, plus no-balls the house rules don't re-bowl. */
    val legalBalls: Int = balls.count { it.isLegal },
)

public data class InningsState(
    val battingTeam: TeamID,
    val bowlingTeam: TeamID,
    val runs: Int = 0,
    val wickets: Int = 0,
    val legalBalls: Int = 0,
    val extras: Extras = Extras(),
    /** In batting order. */
    val batting: List<BatterLine> = emptyList(),
    /** In order of first delivery (the current bowler is listed even before their first ball). */
    val bowling: List<BowlerLine> = emptyList(),
    val fallOfWickets: List<FallOfWicket> = emptyList(),
    /** Completed overs plus the one in progress (last). */
    val overs: List<OverSummary> = emptyList(),
    /** Second innings only. */
    val target: Int? = null,
    val isComplete: Boolean = false,
    val ballsPerOver: Int = 6,
    /** `oversPerInnings × ballsPerOver`. */
    val maxLegalBalls: Int,
) {
    /** "14.3" */
    val oversText: String get() = oversText(legalBalls, ballsPerOver)

    /** Runs per over; null before the first legal ball. */
    val runRate: Double? get() = perOver(runs, legalBalls, ballsPerOver)

    /** Legal balls left in the innings. */
    val ballsRemaining: Int get() = maxOf(0, maxLegalBalls - legalBalls)

    /** Second innings only: runs still needed to win (null otherwise or once complete). */
    val runsNeeded: Int?
        get() {
            val t = target ?: return null
            if (isComplete) return null
            return maxOf(0, t - runs)
        }

    /** Second innings only: runs needed per over from the balls left; null once complete. */
    val requiredRunRate: Double?
        get() {
            val needed = runsNeeded ?: return null
            if (ballsRemaining <= 0) return null
            return perOver(needed, ballsRemaining, ballsPerOver)
        }

    public fun batter(id: PlayerID): BatterLine? = batting.firstOrNull { it.player == id }
    public fun bowler(id: PlayerID): BowlerLine? = bowling.firstOrNull { it.player == id }
}

/** What the UI must ask the scorer next. A null prompt on [MatchState] means "ready for a ball". */
public enum class Prompt(override val raw: String) : RawEnum {
    TOSS("toss"), OPENERS("openers"), NEW_BATTER("newBatter"), NEW_BOWLER("newBowler"), MATCH_OVER("matchOver")
}

public data class MatchState(
    val innings: List<InningsState> = emptyList(),
    val striker: PlayerID? = null,
    val nonStriker: PlayerID? = null,
    val bowler: PlayerID? = null,
    /** What the UI must ask next; null = ready for a ball. */
    val prompt: Prompt? = null,
    val result: MatchResult? = null,
    /** Batting-side players who have not batted yet, in squad order (the new-batter list). */
    val yetToBat: List<PlayerID> = emptyList(),
    /** Bowling-side players allowed to bowl now. */
    val eligibleBowlers: List<PlayerID> = emptyList(),
    /** House rules (v0.4): the next delivery is a free hit. */
    val isFreeHit: Boolean = false,
    /** House rules (v0.4): the last batter is batting alone. */
    val lastManStanding: Boolean = false,
) {
    /** The innings being played, or the last one played. */
    val currentInnings: InningsState? get() = innings.lastOrNull()

    /** The over in progress (or the one just completed). */
    val thisOver: OverSummary? get() = innings.lastOrNull()?.overs?.lastOrNull()
    val isMatchOver: Boolean get() = result != null
}

public sealed class MatchResult {
    public data class Won(val team: TeamID, val byRuns: Int) : MatchResult()
    public data class WonByWickets(val team: TeamID, val wickets: Int, val ballsRemaining: Int) : MatchResult()
    public data object Tie : MatchResult()

    /** The chase was ended with `endInnings` before a result. */
    public data object NoResult : MatchResult()

    public val winner: TeamID?
        get() = when (this) {
            is Won -> team
            is WonByWickets -> team
            Tie, NoResult -> null
        }

    /**
     * "Strikers won by 23 runs", "Strikers won by 4 wickets (12 balls left)", "Match tied",
     * "No result". The balls-left note is omitted when the chase finished on the last ball.
     */
    public fun text(teams: List<ScoringTeam>): String {
        fun name(id: TeamID) = teams.firstOrNull { it.id == id }?.name ?: id.rawValue
        fun plural(n: Int, word: String) = "$n $word${if (n == 1) "" else "s"}"
        return when (this) {
            is Won -> "${name(team)} won by ${plural(byRuns, "run")}"
            is WonByWickets -> {
                val base = "${name(team)} won by ${plural(wickets, "wicket")}"
                if (ballsRemaining > 0) "$base (${plural(ballsRemaining, "ball")} left)" else base
            }
            Tie -> "Match tied"
            NoResult -> "No result"
        }
    }
}

/**
 * Why an event (or a correction) was refused. Swift: `ScoringError`. [code] is the stable name
 * the golden fixtures use in `"expectError"`.
 */
public sealed class ScoringError(message: String) : Exception(message) {
    /** e.g. a ball while a new batter is needed. */
    public data class NotExpected(val event: MatchEvent) : ScoringError("Not expected now: ${event.type}")

    /** Not in the squad of the side it was used for. */
    public data class UnknownPlayer(val player: PlayerID) : ScoringError("Unknown player ${player.rawValue}")
    public data class PlayerAlreadyOut(val player: PlayerID) : ScoringError("${player.rawValue} is already out")
    public data class BowlerCannotBowlConsecutiveOvers(val player: PlayerID) : ScoringError("${player.rawValue} bowled the previous over")
    public data class BowlerOverLimit(val player: PlayerID) : ScoringError("${player.rawValue} has no overs left")

    /** e.g. caught off a wide, negative runs. [reason] is the Swift message, word for word. */
    public data class InvalidBall(val reason: String) : ScoringError(reason)
    public data object MatchOver : ScoringError("The match is over")

    /** A correction (v0.3) that can't be applied. */
    public data class InvalidCorrection(val reason: CorrectionRejection) : ScoringError("Invalid correction: ${reason.code}")

    /** Stable name used by the golden fixtures (`"expectError"`). */
    public val code: String
        get() = when (this) {
            is NotExpected -> "notExpected"
            is UnknownPlayer -> "unknownPlayer"
            is PlayerAlreadyOut -> "playerAlreadyOut"
            is BowlerCannotBowlConsecutiveOvers -> "bowlerCannotBowlConsecutiveOvers"
            is BowlerOverLimit -> "bowlerOverLimit"
            is InvalidBall -> "invalidBall"
            MatchOver -> "matchOver"
            is InvalidCorrection -> "invalidCorrection.${reason.code}"
        }
}
