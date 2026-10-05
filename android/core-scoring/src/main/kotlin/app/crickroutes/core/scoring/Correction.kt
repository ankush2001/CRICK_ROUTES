package app.crickroutes.core.scoring

// Corrections (contract v0.3). Swift: CRScoring/Correction.swift, ported 1:1 (the README asks
// for `ReplayPlan` to be ported exactly).

/**
 * A fix to something already recorded. It is appended to the event log like any other event
 * and references what it changes, so nothing recorded earlier is ever rewritten.
 *
 * The primary constructor keeps [at] as given (as decoding does); [create] keeps it to the
 * whole second, as Swift's `Correction.init` does, so a saved correction reads back identical.
 */
public data class Correction(
    val edit: CorrectionEdit,
    /** The account that made the change (null when signed out or accounts aren't used). */
    val by: String? = null,
    /** That account's display name when the change was made, for the change log. */
    val byName: String? = null,
    /** When the change was made. */
    val at: IsoDate,
) {
    public companion object {
        public fun create(edit: CorrectionEdit, by: String? = null, byName: String? = null, at: IsoDate): Correction =
            Correction(edit, by, byName, at.truncatedToSecond())
    }
}

/** What a correction changes. */
public sealed class CorrectionEdit {
    /**
     * The delivery recorded at event index [target] was really [ball]. Optionally [striker]
     * faced it, [bowler] bowled it (this ball only), and [newBatter] came in after a wicket
     * added to a ball recorded without one.
     */
    public data class BallEdit(
        override val target: Int,
        val ball: BallEvent,
        val striker: PlayerID? = null,
        val bowler: PlayerID? = null,
        val newBatter: PlayerID? = null,
    ) : CorrectionEdit()

    /** [bowler] bowled every ball of [overs] (1-based) of innings [innings] (1-based). */
    public data class OverBowler(val innings: Int, val overs: List<Int>, val bowler: PlayerID) : CorrectionEdit()

    /** Swaps two players everywhere in the match; with only one in the match, a replacement. */
    public data class SwapPlayers(val player: PlayerID, val with: PlayerID) : CorrectionEdit()

    /** The JSON `"edit"` value. */
    public val kind: String
        get() = when (this) {
            is BallEdit -> "ball"
            is OverBowler -> "overBowler"
            is SwapPlayers -> "swapPlayers"
        }

    /** The event index of the ball it edits, for [BallEdit]. */
    public open val target: Int? get() = null
}

/** Why a correction can't be applied: a stable [code] and a plain-words [message]. */
public sealed class CorrectionRejection {
    /** How an innings closed. */
    public enum class InningsEnd(override val raw: String) : RawEnum {
        ALL_OUT("allOut"), OVERS_USED("oversUsed"), TARGET_REACHED("targetReached"), NO_BATTERS("noBatters"), DECLARED("declared")
    }

    public data class NotABall(val target: Int) : CorrectionRejection()
    public data object Retirement : CorrectionRejection()
    public data object NoChange : CorrectionRejection()
    public data class InvalidBall(val reason: String) : CorrectionRejection()
    public data class PlayerNotBatting(val player: PlayerID) : CorrectionRejection()
    public data object NewBatterNeeded : CorrectionRejection()
    public data class PlayerAlreadyOut(val player: PlayerID) : CorrectionRejection()
    public data class UnknownPlayer(val player: PlayerID) : CorrectionRejection()

    /** The bowler would bowl two overs in a row ([over] is the second, 1-based). */
    public data class ConsecutiveOvers(val player: PlayerID, val over: Int) : CorrectionRejection()
    public data class OverLimit(val player: PlayerID) : CorrectionRejection()
    public data class OverLengthChanged(val innings: Int, val over: Int) : CorrectionRejection()
    public data class InningsWouldEnd(val innings: Int, val reason: InningsEnd, val atOvers: String) : CorrectionRejection()
    public data class InningsWouldNotEnd(val innings: Int) : CorrectionRejection()
    public data class OverNotBowled(val innings: Int, val over: Int) : CorrectionRejection()
    public data class SwapAcrossTeams(val a: PlayerID, val b: PlayerID) : CorrectionRejection()

    /** Anything else a later event no longer allows ([event] is its index). */
    public data class LaterEventInvalid(val event: Int, val errorCode: String) : CorrectionRejection()

    public val code: String
        get() = when (this) {
            is NotABall -> "notABall"
            Retirement -> "retirement"
            NoChange -> "noChange"
            is InvalidBall -> "invalidBall"
            is PlayerNotBatting -> "playerNotBatting"
            NewBatterNeeded -> "newBatterNeeded"
            is PlayerAlreadyOut -> "playerAlreadyOut"
            is UnknownPlayer -> "unknownPlayer"
            is ConsecutiveOvers -> "consecutiveOvers"
            is OverLimit -> "overLimit"
            is OverLengthChanged -> "overLengthChanged"
            is InningsWouldEnd -> "inningsWouldEnd"
            is InningsWouldNotEnd -> "inningsWouldNotEnd"
            is OverNotBowled -> "overNotBowled"
            is SwapAcrossTeams -> "swapAcrossTeams"
            is LaterEventInvalid -> "laterEventInvalid"
        }

    /** One or two plain sentences for the scorer (Swift's text, word for word). */
    public fun message(names: (PlayerID) -> String): String = when (this) {
        is NotABall -> "Only a ball that was recorded can be edited."
        Retirement -> "A retirement isn't a delivery, so it can't be edited into one. Undo it instead."
        NoChange -> "Nothing changed."
        is InvalidBall -> if (reason.endsWith(".")) reason else "$reason."
        is PlayerNotBatting -> "${names(player)} wasn't batting at that ball."
        NewBatterNeeded -> "Play went on after this ball, so pick who came in after the wicket."
        is PlayerAlreadyOut -> "${names(player)} would already be out by then, so this doesn't fit what was scored later."
        is UnknownPlayer -> "${names(player)} isn't in the right squad for that."
        is ConsecutiveOvers ->
            "${names(player)} would bowl two overs in a row (over $over). Change the other over first, or pick someone else."
        is OverLimit -> "${names(player)} would bowl more overs than this match allows."
        is OverLengthChanged ->
            "That would change how many balls were bowled in over $over${if (innings > 1) " of innings $innings" else ""}. " +
                "A wide or no-ball adds a ball to the over, and balls can't be added or removed once play has moved on."
        is InningsWouldEnd -> when (reason) {
            InningsEnd.ALL_OUT ->
                "After this change the innings is all out at $atOvers overs, but play was recorded after that: a wicket after all out."
            InningsEnd.OVERS_USED ->
                "After this change the innings uses all its overs at $atOvers, but more balls were recorded: more balls than the overs allow."
            InningsEnd.TARGET_REACHED ->
                "After this change the target is reached at $atOvers overs, but more balls were recorded after that."
            InningsEnd.NO_BATTERS, InningsEnd.DECLARED ->
                "After this change the innings is over at $atOvers overs, but play was recorded after that."
        }
        is InningsWouldNotEnd -> "After this change innings $innings wouldn't be over, but the next innings was already started."
        is OverNotBowled -> "Over $over${if (innings > 1) " of innings $innings" else ""} hasn't been bowled."
        is SwapAcrossTeams -> "${names(a)} and ${names(b)} play for different teams, so they can't be swapped."
        is LaterEventInvalid -> "This change doesn't fit what was scored later in the match."
    }
}

// MARK: Replay plan

/** Which over of which innings (0-based innings, 1-based over, as `OverSummary.number`). */
internal data class OverKey(val innings: Int, val over: Int)

/** One event to reduce, with the corrections that apply to it. */
internal data class Step(
    val event: MatchEvent,
    /** Index of the recorded event in `Match.events`. */
    val source: Int,
    val striker: PlayerID? = null,
    val bowler: PlayerID? = null,
    val newBatter: PlayerID? = null,
    /** A ball correction changed this event. */
    val edited: Boolean = false,
    /** The correction changed whether an odd number of runs was run: swap back after the ball. */
    val keepEnds: Boolean = false,
    /** Index of the latest ball correction of this event. */
    val editedAt: Int? = null,
) {
    fun mapped(f: (PlayerID) -> PlayerID): Step = copy(
        event = event.mappingPlayers(f),
        striker = striker?.let(f),
        bowler = bowler?.let(f),
        newBatter = newBatter?.let(f),
    )
}

/** A whole-over bowler correction: applies to events recorded before event [before]. */
internal data class OverBowlerChoice(val bowler: PlayerID, val before: Int)

/**
 * The recorded events with every correction applied, ready to reduce. Deterministic: the same
 * log compiles to the same plan on iOS and Android (contract/scoring/README.md, "Replay").
 */
internal class ReplayPlan(events: List<MatchEvent>, teams: List<ScoringTeam>) {
    val steps: List<Step>
    val squads: Map<TeamID, List<PlayerID>>
    val overBowlers: Map<OverKey, OverBowlerChoice>

    init {
        var squads = LinkedHashMap<TeamID, List<PlayerID>>()
        for (team in teams) if (!squads.containsKey(team.id)) squads[team.id] = team.playerIDs
        val slots = ArrayList<Step?>(events.size)
        var overBowlers = LinkedHashMap<OverKey, OverBowlerChoice>()

        for ((i, event) in events.withIndex()) {
            if (event !is MatchEvent.CorrectionEvent) {
                slots.add(Step(event, i))
                continue
            }
            slots.add(null)
            when (val edit = event.correction.edit) {
                is CorrectionEdit.BallEdit -> {
                    val target = edit.target
                    val recorded = (if (target in 0 until i) events[target] as? MatchEvent.Ball else null)?.ball
                    val step = if (recorded != null) slots[target] else null
                    if (recorded == null || step == null) throw ScoringError.InvalidCorrection(CorrectionRejection.NotABall(target))
                    if (recorded.isRetirement != edit.ball.isRetirement) throw ScoringError.InvalidCorrection(CorrectionRejection.Retirement)
                    // Only a wicket added to a ball recorded without one needs a new batter.
                    val adds = edit.ball.wicket != null && !edit.ball.isRetirement && recorded.wicket == null
                    slots[target] = step.copy(
                        event = MatchEvent.Ball(edit.ball),
                        striker = edit.striker,
                        bowler = edit.bowler,
                        newBatter = if (adds) (edit.newBatter ?: step.newBatter) else null,
                        edited = true,
                        editedAt = i,
                        keepEnds = recorded.runsRun % 2 != edit.ball.runsRun % 2,
                    )
                }
                is CorrectionEdit.OverBowler -> {
                    if (edit.innings < 1 || edit.overs.isEmpty() || !edit.overs.all { it >= 1 }) {
                        throw ScoringError.InvalidCorrection(CorrectionRejection.OverNotBowled(edit.innings, edit.overs.minOrNull() ?: 0))
                    }
                    for (over in edit.overs) overBowlers[OverKey(edit.innings - 1, over)] = OverBowlerChoice(edit.bowler, i)
                }
                is CorrectionEdit.SwapPlayers -> {
                    val a = edit.player
                    val b = edit.with
                    val swap: (PlayerID) -> PlayerID = { if (it == a) b else if (it == b) a else it }
                    for (n in slots.indices) slots[n] = slots[n]?.mapped(swap)
                    squads = LinkedHashMap(squads.mapValues { (_, ids) -> ids.map(swap) })
                    overBowlers = LinkedHashMap(overBowlers.mapValues { (_, o) -> OverBowlerChoice(swap(o.bowler), o.before) })
                }
            }
        }

        // Rule 2: a removed wicket drops the new batter who answered it.
        for (i in slots.indices) {
            val slot = slots[i] ?: continue
            if (!slot.edited) continue
            val recorded = (events[i] as? MatchEvent.Ball)?.ball ?: continue
            val now = (slot.event as? MatchEvent.Ball)?.ball ?: continue
            if (recorded.wicket == null || now.wicket != null) continue
            var j = i + 1
            val end = slot.editedAt ?: events.size
            while (j < end) {
                // The answer comes before the next ball: a wicket needs a new batter first.
                val e = events[j]
                if (e is MatchEvent.StartInnings || e is MatchEvent.Ball || e is MatchEvent.RetiredHurt) break
                if (e is MatchEvent.NewBatter && slots[j] != null) {
                    slots[j] = null
                    break
                }
                j += 1
            }
        }

        steps = slots.filterNotNull()
        this.squads = squads
        this.overBowlers = overBowlers
    }
}
