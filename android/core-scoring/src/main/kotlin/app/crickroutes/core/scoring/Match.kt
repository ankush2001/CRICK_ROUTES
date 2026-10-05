package app.crickroutes.core.scoring

/**
 * A match is its config, squads and the ball-by-ball events. State is never stored: [state]
 * replays the events, so scorecards, results and stats can never drift apart.
 *
 * Events are only ever appended (or the last one undone). Mistakes found later are fixed with a
 * correction event that references what it changes; replay applies it.
 *
 * Swift's `Match` is a value type. Here [events] is an immutable list that is replaced on every
 * change, so a list read earlier never changes underneath its reader; use [copy] for a copy.
 */
public class Match(
    public var config: MatchConfig,
    /** The squads as the match was set up. [currentTeams] has player swaps applied. */
    public var teams: List<ScoringTeam>,
    public var players: List<ScoringPlayer>,
    events: List<MatchEvent> = emptyList(),
) {
    public var events: List<MatchEvent> = events.toList()
        internal set

    public val id: String get() = config.id

    public fun copy(
        config: MatchConfig = this.config,
        teams: List<ScoringTeam> = this.teams,
        players: List<ScoringPlayer> = this.players,
        events: List<MatchEvent> = this.events,
    ): Match = Match(config, teams, players, events)

    override fun toString(): String = "Match(id=$id, events=${events.size})"

    public companion object {
        /** Records [events] one by one, so an illegal sequence throws at the first bad event. */
        public fun recording(config: MatchConfig, teams: List<ScoringTeam>, players: List<ScoringPlayer>, events: List<MatchEvent>): Match {
            val match = Match(config, teams, players)
            var reducer = Reducer.of(match)
            for (event in events) {
                if (event is MatchEvent.CorrectionEvent) {
                    match.validate(event.correction)
                    match.events = match.events + event
                    reducer = match.reducer()
                } else {
                    reducer.apply(event)
                    match.events = match.events + event
                }
            }
            return match
        }

        /** "over 6", "overs 6 and 8", "overs 6–8", "overs 2, 4 and 7". */
        public fun oversPhrase(overs: List<Int>): String {
            val sorted = overs.toSet().sorted()
            if (sorted.isEmpty()) return "no overs"
            val first = sorted.first()
            val last = sorted.last()
            if (sorted.size == 1) return "over $first"
            if (sorted.size > 2 && last - first == sorted.size - 1) return "overs $first–$last"
            return "overs ${sorted.dropLast(1).joinToString(", ")} and $last"
        }
    }

    /** The first [count] events only, unchecked (for the change log's before/after replays). */
    internal fun prefix(count: Int): Match = copy(events = events.take(count))

    /**
     * Replays every event through the reducer. Throws [ScoringError] only if the stored events
     * are illegal (hand-edited or decoded JSON); events added with [record] always replay.
     */
    public fun state(): MatchState = reducer().snapshot()

    /**
     * Validates [event] against the current state, then appends it. A correction is validated
     * by replaying the whole match with it applied; if it doesn't fit this throws
     * [ScoringError.InvalidCorrection] and nothing changes.
     */
    public fun record(event: MatchEvent) {
        if (event is MatchEvent.CorrectionEvent) {
            validate(event.correction)
        } else {
            reducer().apply(event)
        }
        events = events + event
    }

    /** Removes the last event (no-op if there are none). Undoing a correction reverts it. */
    public fun undo() {
        if (events.isNotEmpty()) events = events.dropLast(1)
    }

    /** Swaps one event for another that replays identically (used for shot placements). */
    internal fun replaceEvent(index: Int, event: MatchEvent) {
        events = events.toMutableList().also { it[index] = event }
    }

    public fun team(id: TeamID): ScoringTeam? = currentTeams.firstOrNull { it.id == id }
    public fun player(id: PlayerID): ScoringPlayer? = players.firstOrNull { it.id == id }

    /** The player's name, or the raw ID when the player is not in [players]. */
    public fun nameOf(id: PlayerID): String = player(id)?.name ?: id.rawValue

    /** The squads with every player-swap correction applied (the teams as they really played). */
    public val currentTeams: List<ScoringTeam>
        get() {
            var out = teams
            for (e in events) {
                val edit = (e as? MatchEvent.CorrectionEvent)?.correction?.edit as? CorrectionEdit.SwapPlayers ?: continue
                val a = edit.player
                val b = edit.with
                out = out.map { t -> t.copy(playerIDs = t.playerIDs.map { if (it == a) b else if (it == b) a else it }) }
            }
            return out
        }

    /** The events with every correction applied, as a plan for the reducer. */
    internal fun plan(): ReplayPlan = ReplayPlan(events, teams)

    internal fun reducer(): Reducer {
        val plan = plan()
        val reducer = Reducer.of(config, plan)
        for (step in plan.steps) reducer.apply(step)
        return reducer
    }

    // MARK: Corrections (Swift: MatchCorrections.swift)

    /**
     * Appends a correction after checking it against the whole match. Throws
     * [ScoringError.InvalidCorrection] (and changes nothing) if the match would stop making
     * sense. [adding] is a player to add to [players] for a swap ("Batter 3 was really Ravi").
     */
    public fun correct(edit: CorrectionEdit, by: String? = null, byName: String? = null, at: IsoDate, adding: ScoringPlayer? = null) {
        record(MatchEvent.CorrectionEvent(Correction.create(edit, by, byName, at)))
        if (adding != null && player(adding.id) == null) players = players + adding
    }

    /** The delivery at [eventIndex] as it stands now, with who faced and bowled it. */
    public fun delivery(eventIndex: Int): Delivery? = deliveries().firstOrNull { it.eventIndex == eventIndex }

    /** Every delivery and retirement in order, after corrections. Replay stops quietly at the first illegal event. */
    public fun deliveries(): List<Delivery> {
        val plan = try {
            plan()
        } catch (e: ScoringError) {
            return emptyList()
        }
        val reducer = Reducer.of(config, plan)
        val trace = mutableListOf<Delivery>()
        reducer.trace = trace
        for (step in plan.steps) {
            try {
                reducer.apply(step)
            } catch (e: ScoringError) {
                break
            }
        }
        return trace
    }

    /** Every correction with its index in [events]. */
    public val corrections: List<Pair<Int, Correction>>
        get() = events.withIndex().mapNotNull { (i, e) -> (e as? MatchEvent.CorrectionEvent)?.let { i to it.correction } }

    /** Checks [correction] as if appended now: it must replay, keep every finished over the same length, and change something. */
    internal fun validate(correction: Correction) {
        fun reject(r: CorrectionRejection) = ScoringError.InvalidCorrection(r)
        val beforePlan = plan()
        val beforeReducer = Reducer.of(config, beforePlan)
        for (step in beforePlan.steps) beforeReducer.apply(step)
        val before = beforeReducer.snapshot()

        when (val edit = correction.edit) {
            is CorrectionEdit.BallEdit -> {
                val t = edit.target
                if (t < 0 || t >= events.size || events[t] !is MatchEvent.Ball) throw reject(CorrectionRejection.NotABall(t))
            }
            is CorrectionEdit.OverBowler -> {
                val first = edit.overs.minOrNull() ?: 0
                if (edit.innings < 1 || edit.innings > before.innings.size) {
                    throw reject(CorrectionRejection.OverNotBowled(edit.innings, first))
                }
                val bowled = before.innings[edit.innings - 1].overs.count { it.balls.isNotEmpty() }
                val missing = edit.overs.firstOrNull { it < 1 || it > bowled } ?: (if (edit.overs.isEmpty()) 0 else null)
                if (missing != null) throw reject(CorrectionRejection.OverNotBowled(edit.innings, missing))
            }
            is CorrectionEdit.SwapPlayers -> {
                val a = edit.player
                val b = edit.with
                if (a == b) throw reject(CorrectionRejection.NoChange)
                // Swift iterates a Dictionary here (unordered); squads are disjoint in practice.
                fun teamOf(p: PlayerID): TeamID? = beforePlan.squads.entries.firstOrNull { p in it.value }?.key
                val ta = teamOf(a)
                val tb = teamOf(b)
                if (ta == null && tb == null) throw reject(CorrectionRejection.UnknownPlayer(a))
                if (ta != null && tb != null && ta != tb) throw reject(CorrectionRejection.SwapAcrossTeams(a, b))
            }
        }

        val candidate = copy(events = events + MatchEvent.CorrectionEvent(correction))
        val plan = candidate.plan()
        val reducer = Reducer.of(config, plan)
        val target = correction.edit.target
        for ((k, step) in plan.steps.withIndex()) {
            try {
                reducer.apply(step)
            } catch (error: ScoringError) {
                // Swift keeps a copy of the reducer before each step (`let pre = reducer`); the
                // reducer is deterministic, so replaying the steps before this one gives the same.
                val pre = Reducer.of(config, plan)
                for (s in plan.steps.subList(0, k)) pre.apply(s)
                throw reject(classify(error, step, pre, target))
            }
        }
        val after = reducer.snapshot()

        // Nothing recorded can move between overs: a finished over keeps its deliveries.
        for (k in 0 until minOf(before.innings.size, after.innings.size)) {
            val was = before.innings[k].overs
            val now = after.innings[k].overs
            for (j in was.indices) {
                if (!was[j].isComplete) continue
                if (j >= now.size || !now[j].isComplete || now[j].balls.size != was[j].balls.size) {
                    throw reject(CorrectionRejection.OverLengthChanged(k + 1, j + 1))
                }
            }
        }

        if (after == before && plan.squads == beforePlan.squads && plan.steps.map { it.event } == beforePlan.steps.map { it.event } &&
            bowlers(after) == bowlers(before)
        ) {
            throw reject(CorrectionRejection.NoChange)
        }
    }

    /** Who bowled each over (a whole-over change with the same bowler is no change). */
    private fun bowlers(state: MatchState): List<List<PlayerID>> = state.innings.map { inn -> inn.overs.map { it.bowler } }

    /** Turns the replay error of a correction's plan into a reason a scorer understands. */
    private fun classify(error: ScoringError, step: Step, pre: Reducer, target: Int?): CorrectionRejection {
        val isTarget = step.source == target
        when (error) {
            is ScoringError.InvalidCorrection -> return error.reason
            is ScoringError.BowlerCannotBowlConsecutiveOvers -> {
                val over = pre.innings.lastOrNull()?.let { Reducer.nextOver(it) } ?: 1
                return CorrectionRejection.ConsecutiveOvers(error.player, over)
            }
            is ScoringError.BowlerOverLimit -> return CorrectionRejection.OverLimit(error.player)
            is ScoringError.InvalidBall -> if (isTarget) return CorrectionRejection.InvalidBall(error.reason)
            is ScoringError.PlayerAlreadyOut -> return CorrectionRejection.PlayerAlreadyOut(error.player)
            is ScoringError.UnknownPlayer -> return CorrectionRejection.UnknownPlayer(error.player)
            else -> Unit
        }
        if (step.event is MatchEvent.StartInnings) {
            pre.liveInnings?.let { return CorrectionRejection.InningsWouldNotEnd(it + 1) }
        } else {
            val last = pre.innings.lastIndex
            if (last >= 0 && pre.innings[last].state.isComplete && pre.liveInnings == null) {
                return CorrectionRejection.InningsWouldEnd(last + 1, pre.endReason(last), pre.innings[last].state.oversText)
            }
        }
        val i = pre.liveInnings
        if (i != null && step.event is MatchEvent.Ball) {
            if (pre.innings[i].needsBatter) return CorrectionRejection.NewBatterNeeded
            if (pre.innings[i].needsBowler) return CorrectionRejection.OverLengthChanged(i + 1, pre.innings[i].state.overs.size)
        }
        return CorrectionRejection.LaterEventInvalid(step.source, error.code)
    }

    // MARK: Change log

    /** Every correction, oldest first, described as what went from what to what. */
    public fun changeLog(): List<ChangeLogEntry> = corrections.map { (index, correction) ->
        val before = prefix(index)
        val after = prefix(index + 1)
        ChangeLogEntry(index, correction, before.title(correction.edit), changes(correction.edit, before, after))
    }

    private fun stateOrNull(): MatchState? = try {
        state()
    } catch (e: ScoringError) {
        null
    }

    private fun title(edit: CorrectionEdit): String = when (edit) {
        is CorrectionEdit.BallEdit -> {
            val d = delivery(edit.target)
            if (d == null) {
                "Ball edited"
            } else {
                val inningsNote = if ((stateOrNull()?.innings?.size ?: 1) > 1) "Innings ${d.innings + 1}, ball" else "Ball"
                "$inningsNote ${d.label} edited"
            }
        }
        is CorrectionEdit.OverBowler -> {
            val inn = if ((stateOrNull()?.innings?.size ?: 1) > 1) " (innings ${edit.innings})" else ""
            "Bowler changed for ${oversPhrase(edit.overs)}$inn"
        }
        is CorrectionEdit.SwapPlayers -> "Players swapped"
    }

    private fun changes(edit: CorrectionEdit, before: Match, after: Match): List<ChangeLogEntry.Change> {
        val out = mutableListOf<ChangeLogEntry.Change>()
        val name: (PlayerID) -> String = { after.nameOf(it) }
        when (edit) {
            is CorrectionEdit.BallEdit -> {
                val was = before.delivery(edit.target)
                val now = after.delivery(edit.target)
                if (was != null && now != null) {
                    val wasBall = was.ball.copy(shot = null)
                    val nowBall = now.ball.copy(shot = null)
                    if (wasBall.withoutWicket != nowBall.withoutWicket) {
                        out.add(ChangeLogEntry.Change("Ball", was.ball.summary, now.ball.summary))
                    }
                    if (was.ball.wicket != now.ball.wicket) {
                        out.add(ChangeLogEntry.Change("Dismissal", dismissal(was.ball.wicket, name), dismissal(now.ball.wicket, name)))
                    }
                    if (was.striker != now.striker) out.add(ChangeLogEntry.Change("Batter", name(was.striker), name(now.striker)))
                    if (was.bowler != now.bowler) {
                        out.add(ChangeLogEntry.Change("Bowler", was.bowler?.let(name) ?: "—", now.bowler?.let(name) ?: "—"))
                    }
                }
            }
            is CorrectionEdit.OverBowler -> {
                val overs = before.stateOrNull()?.innings?.getOrNull(edit.innings - 1)?.overs?.filter { it.number in edit.overs } ?: emptyList()
                val seen = mutableListOf<PlayerID>()
                for (o in overs) if (o.bowler !in seen) seen.add(o.bowler)
                out.add(ChangeLogEntry.Change("Bowler", if (seen.isEmpty()) "—" else seen.joinToString(", ") { name(it) }, name(edit.bowler)))
            }
            is CorrectionEdit.SwapPlayers -> {
                val aPlayed = before.appears(edit.player)
                val bPlayed = before.appears(edit.with)
                out.add(ChangeLogEntry.Change("Player", name(edit.player), name(edit.with)))
                if (aPlayed && bPlayed) out.add(ChangeLogEntry.Change("Player", name(edit.with), name(edit.player)))
            }
        }
        // What the change did to the score and the result.
        val s0 = before.stateOrNull()
        val s1 = after.stateOrNull()
        if (s0 != null && s1 != null) {
            for ((k, pair) in s0.innings.zip(s1.innings).withIndex()) {
                val (a, b) = pair
                if (a.runs == b.runs && a.wickets == b.wickets) continue
                val team = after.team(b.battingTeam)?.shortName ?: b.battingTeam.rawValue
                out.add(
                    ChangeLogEntry.Change(
                        if (s1.innings.size > 1) "Score, innings ${k + 1}" else "Score",
                        "$team ${a.runs}-${a.wickets}", "$team ${b.runs}-${b.wickets}",
                    ),
                )
            }
            val r0 = s0.result?.text(after.currentTeams) ?: "In progress"
            val r1 = s1.result?.text(after.currentTeams) ?: "In progress"
            if (r0 != r1) out.add(ChangeLogEntry.Change("Result", r0, r1))
        }
        return out
    }

    /** The overs of an innings (1-based) whose balls [bowler] bowled, within [range]. */
    public fun overs(bowledBy: PlayerID, innings: Int, range: IntRange? = null): List<Int> =
        deliveries().filter { it.innings == innings - 1 && it.bowler == bowledBy && !it.ball.isRetirement }
            .map { it.over }.toSet().filter { range?.contains(it) ?: true }.sorted()

    private fun dismissal(w: Wicket?, name: (PlayerID) -> String): String {
        if (w == null) return "Not out"
        var text = "${name(w.batter)} ${w.kind.plainName.lowercase()}"
        w.fielder?.let { text += " (${name(it)})" }
        return text
    }

    /** Whether [player] shows up anywhere in the match (squads or events, after corrections). */
    internal fun appears(player: PlayerID): Boolean {
        if (currentTeams.any { player in it.playerIDs }) return true
        val plan = try {
            plan()
        } catch (e: ScoringError) {
            return false
        }
        return plan.steps.any { step ->
            var found = false
            step.mapped { if (it == player) found = true; it }
            found
        }
    }

    // MARK: Shots (Swift: Shot.swift)

    /**
     * Sets (or clears) the placement of the ball at [eventIndex]. Returns false (and changes
     * nothing) unless that event is a delivery the striker could have hit: not a wide and not a
     * retirement. On a corrected ball the placement is stored on its latest correction.
     */
    public fun setShot(shot: ShotPlacement?, eventIndex: Int): Boolean {
        val recorded = (events.getOrNull(eventIndex) as? MatchEvent.Ball)?.ball ?: return false
        if (recorded.isRetirement) return false
        val c = events.indices.lastOrNull { i ->
            ((events[i] as? MatchEvent.CorrectionEvent)?.correction?.edit?.target) == eventIndex
        }
        if (c != null) {
            val correction = (events[c] as MatchEvent.CorrectionEvent).correction
            val edit = correction.edit as? CorrectionEdit.BallEdit
            if (edit != null) {
                if (edit.ball.extra == ExtraKind.WIDE) return false
                replaceEvent(c, MatchEvent.CorrectionEvent(correction.copy(edit = edit.copy(ball = edit.ball.copy(shot = shot)))))
                return true
            }
        }
        if (recorded.extra == ExtraKind.WIDE) return false
        replaceEvent(eventIndex, MatchEvent.Ball(recorded.copy(shot = shot)))
        return true
    }

    /** Every ball with a placement (after corrections), with the striker who faced it. */
    public fun placedShots(): List<PlacedShot> = deliveries().mapNotNull { d ->
        val shot = d.ball.shot ?: return@mapNotNull null
        if (d.ball.isRetirement) return@mapNotNull null
        PlacedShot(id, d.innings, d.striker, d.bowler, d.ball.batRuns, d.ball.isBoundary, shot)
    }
}

/**
 * One delivery (or dead-ball retirement) as it stands after corrections, with who faced it and
 * who bowled it: the ball-by-ball list, and what an edit starts from.
 */
public data class Delivery(
    /** Index of the recorded ball event in `Match.events` (what a correction targets). */
    val eventIndex: Int,
    /** 0-based innings. */
    val innings: Int,
    /** 1-based over. */
    val over: Int,
    /** "5.3": completed overs and this ball's number in the over. */
    val label: String,
    /** The ball as it stands after corrections. */
    val ball: BallEvent,
    /** Who faced it (for a retirement, who retired). */
    val striker: PlayerID,
    val nonStriker: PlayerID?,
    val bowler: PlayerID?,
    /** A correction changed this ball, or the bowler of its over. */
    val isEdited: Boolean,
)

/** One line of a match's change log: who changed what, when, from what to what. */
public data class ChangeLogEntry(
    /** Index of the correction event in `Match.events`. */
    val eventIndex: Int,
    val correction: Correction,
    /** "Ball 5.3 edited", "Bowler changed for overs 6–8", "Players swapped". */
    val title: String,
    val changes: List<Change>,
) {
    public data class Change(val what: String, val from: String, val to: String)
}
