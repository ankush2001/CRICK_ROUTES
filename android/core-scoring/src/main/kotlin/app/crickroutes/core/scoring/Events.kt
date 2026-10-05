package app.crickroutes.core.scoring

/** An enum whose JSON value is [raw] (the Swift `rawValue`). */
public interface RawEnum {
    public val raw: String
}

public enum class TossDecision(override val raw: String) : RawEnum { BAT("bat"), BOWL("bowl") }

public enum class ExtraKind(override val raw: String) : RawEnum { WIDE("wide"), NO_BALL("noBall"), BYE("bye"), LEG_BYE("legBye") }

public enum class DismissalKind(override val raw: String) : RawEnum {
    BOWLED("bowled"), CAUGHT("caught"), LBW("lbw"), RUN_OUT("runOut"), STUMPED("stumped"),
    HIT_WICKET("hitWicket"), RETIRED_OUT("retiredOut"), OBSTRUCTING_FIELD("obstructingField");

    /** Bowled, caught, LBW, stumped and hit wicket count for the bowler (law 7). */
    public val creditsBowler: Boolean
        get() = when (this) {
            BOWLED, CAUGHT, LBW, STUMPED, HIT_WICKET -> true
            RUN_OUT, RETIRED_OUT, OBSTRUCTING_FIELD -> false
        }

    /** Whether the non-striker can be the batter out this way. */
    public val canDismissNonStriker: Boolean
        get() = this == RUN_OUT || this == OBSTRUCTING_FIELD || this == RETIRED_OUT

    /** "Bowled", "Caught", "LBW", "Run out"… */
    public val plainName: String
        get() = when (this) {
            BOWLED -> "Bowled"
            CAUGHT -> "Caught"
            LBW -> "LBW"
            RUN_OUT -> "Run out"
            STUMPED -> "Stumped"
            HIT_WICKET -> "Hit wicket"
            RETIRED_OUT -> "Retired out"
            OBSTRUCTING_FIELD -> "Obstructing the field"
        }
}

public data class Wicket(
    val kind: DismissalKind,
    /** Who is out (the non-striker is possible for run out, obstructing the field, retired out). */
    val batter: PlayerID,
    /** Catcher / run-out fielder / keeper. Optional: scoring never blocks on it. */
    val fielder: PlayerID? = null,
)

/** One delivery (or, with a retired-out wicket, a dead-ball retirement: see [isRetirement]). */
public data class BallEvent(
    /** Runs credited to the striker (0 for byes, leg byes and wides). */
    val batRuns: Int = 0,
    val extra: ExtraKind? = null,
    /** Runs run on byes/leg byes, or extra runs on a wide/no-ball beyond the automatic penalty. */
    val extraRuns: Int = 0,
    /** `batRuns` 4 or 6 reached the rope. */
    val isBoundary: Boolean = false,
    val wicket: Wicket? = null,
    /** Where the ball went (v0.2 annotation; never changes the score). Omitted from JSON when null. */
    val shot: ShotPlacement? = null,
    /** House rules (v0.4): the ball hit a wall or the roof. Omitted from JSON when null. */
    val wall: WallZone? = null,
) {
    /** Not a wide and not a no-ball (law 1). */
    val isLegal: Boolean get() = extra != ExtraKind.WIDE && extra != ExtraKind.NO_BALL

    /** A retired-out wicket is recorded as a ball but is not a delivery. */
    val isRetirement: Boolean get() = wicket?.kind == DismissalKind.RETIRED_OUT

    /** Runs the batters physically ran: boundaries, wall and roof runs and the penalty excluded (law 6). */
    val runsRun: Int get() = (if (isBoundary || wall != null) 0 else batRuns) + extraRuns

    /** The ball without its dismissal (to compare the runs part of two balls). */
    internal val withoutWicket: BallEvent get() = copy(wicket = null)

    /**
     * Plain words for the change log: "dot ball", "1 run", "four", "wide + 2", "no ball + 4",
     * "2 byes", "wicket", "1 run, off the side wall".
     */
    val summary: String
        get() {
            val parts = mutableListOf<String>()
            when (extra) {
                ExtraKind.WIDE -> parts.add(if (extraRuns > 0) "wide + $extraRuns" else "wide")
                ExtraKind.NO_BALL -> {
                    val runs = batRuns + extraRuns
                    parts.add(if (runs > 0) "no ball + $runs" else "no ball")
                }
                ExtraKind.BYE -> parts.add("$extraRuns ${if (extraRuns == 1) "bye" else "byes"}")
                ExtraKind.LEG_BYE -> parts.add("$extraRuns ${if (extraRuns == 1) "leg bye" else "leg byes"}")
                null -> when {
                    isBoundary -> parts.add(if (batRuns == 6) "six" else "four")
                    batRuns > 0 -> parts.add("$batRuns ${if (batRuns == 1) "run" else "runs"}")
                    wicket == null -> parts.add("dot ball")
                }
            }
            wicket?.let {
                parts.add(if (it.kind == DismissalKind.RETIRED_OUT) "retired out" else "wicket (${it.kind.plainName.lowercase()})")
            }
            wall?.let { parts.add("off the ${it.displayName}") }
            return parts.joinToString(", ")
        }

    public companion object {
        public val dot: BallEvent = BallEvent()
        public fun runs(n: Int): BallEvent = BallEvent(batRuns = n)
        public val four: BallEvent = BallEvent(batRuns = 4, isBoundary = true)
        public val six: BallEvent = BallEvent(batRuns = 6, isBoundary = true)

        /** A wide plus [ran] extra runs beyond the penalty. */
        public fun wide(ran: Int = 0): BallEvent = BallEvent(extra = ExtraKind.WIDE, extraRuns = ran)

        /** A no-ball; [bat] runs off the bat, [boundary] if they reached the rope. */
        public fun noBall(bat: Int = 0, boundary: Boolean = false, byes: Int = 0): BallEvent =
            BallEvent(batRuns = bat, extra = ExtraKind.NO_BALL, extraRuns = byes, isBoundary = boundary)

        public fun byes(n: Int): BallEvent = BallEvent(extra = ExtraKind.BYE, extraRuns = n)
        public fun legByes(n: Int): BallEvent = BallEvent(extra = ExtraKind.LEG_BYE, extraRuns = n)
        public fun out(kind: DismissalKind, batter: PlayerID, fielder: PlayerID? = null): BallEvent =
            BallEvent(wicket = Wicket(kind, batter, fielder))
    }
}

/**
 * Everything a scorer can record. The match state is always derived by replaying these.
 * JSON: a `"type"` discriminator with flat fields (see contract/scoring/README.md).
 */
public sealed class MatchEvent {
    public data class Toss(val winner: TeamID, val decision: TossDecision) : MatchEvent()
    public data class StartInnings(val batting: TeamID, val striker: PlayerID, val nonStriker: PlayerID, val bowler: PlayerID) : MatchEvent()
    public data class Ball(val ball: BallEvent) : MatchEvent()
    public data class NewBatter(val player: PlayerID) : MatchEvent()
    public data class NewBowler(val player: PlayerID) : MatchEvent()

    /** Not out; in V1 the batter does not return. */
    public data class RetiredHurt(val player: PlayerID) : MatchEvent()

    /** Manual correction of who is on strike (also moves a vacancy after a run out). */
    public data object SwapStrike : MatchEvent()

    /** Declared / abandoned. */
    public data object EndInnings : MatchEvent()

    /** A fix to something already recorded (contract v0.3). Swift: `.correction(Correction)`. */
    public data class CorrectionEvent(val correction: Correction) : MatchEvent()

    /** The JSON `"type"` value. */
    public val type: String
        get() = when (this) {
            is Toss -> "toss"
            is StartInnings -> "startInnings"
            is Ball -> "ball"
            is NewBatter -> "newBatter"
            is NewBowler -> "newBowler"
            is RetiredHurt -> "retiredHurt"
            SwapStrike -> "swapStrike"
            EndInnings -> "endInnings"
            is CorrectionEvent -> "correction"
        }

    /** Something that happened on the field (every event except a correction). */
    public val isPlay: Boolean get() = this !is CorrectionEvent

    /** The same event with every player ID passed through [f] (teams are untouched). */
    internal fun mappingPlayers(f: (PlayerID) -> PlayerID): MatchEvent = when (this) {
        is Toss, SwapStrike, EndInnings, is CorrectionEvent -> this
        is StartInnings -> StartInnings(batting, f(striker), f(nonStriker), f(bowler))
        is Ball -> Ball(ball.wicket?.let { w -> ball.copy(wicket = w.copy(batter = f(w.batter), fielder = w.fielder?.let(f))) } ?: ball)
        is NewBatter -> NewBatter(f(player))
        is NewBowler -> NewBowler(f(player))
        is RetiredHurt -> RetiredHurt(f(player))
    }
}
