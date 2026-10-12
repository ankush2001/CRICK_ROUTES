package app.crickroutes.core.scoring

/**
 * The pure reducer behind `Match.state()`: applies events one at a time, validating each
 * against the state so far (docs/SCORING.md §4). A 1:1 port of Swift's
 * `CRScoring/Reducer.swift`: same order of checks, same errors, same messages.
 */
internal class Reducer(
    val config: MatchConfig,
    val squads: Map<TeamID, List<PlayerID>>,
    /** Whole-over bowler corrections (see [ReplayPlan]). */
    val overBowlers: Map<OverKey, OverBowlerChoice>,
) {
    var toss: Pair<TeamID, TossDecision>? = null
        private set
    val innings: MutableList<InningsBuilder> = mutableListOf()
    var result: MatchResult? = null
        private set

    /** Index of the recorded event being applied (`Int.MAX_VALUE` for a new event being recorded). */
    private var source = Int.MAX_VALUE

    /** When set, every delivery and retirement is logged with who faced and who bowled. */
    var trace: MutableList<Delivery>? = null

    /** House rules (v0.4); all defaults for a standard match. */
    private val rules: HouseRules = config.houseRules ?: HouseRules()

    companion object {
        /** A match with no corrections applied (their steps must go through [ReplayPlan]). */
        fun of(match: Match): Reducer {
            val squads = LinkedHashMap<TeamID, List<PlayerID>>()
            for (team in match.teams) if (!squads.containsKey(team.id)) squads[team.id] = team.playerIDs
            return Reducer(match.config, squads, emptyMap())
        }

        fun of(config: MatchConfig, plan: ReplayPlan): Reducer = Reducer(config, plan.squads, plan.overBowlers)

        /** The number of the over the next ball belongs to (1-based). */
        fun nextOver(inn: InningsBuilder): Int {
            val overs = inn.state.overs
            return if (overs.lastOrNull()?.isComplete ?: true) overs.size + 1 else overs.size
        }
    }

    private val bpo: Int get() = config.ballsPerOver

    /** Wickets that end the innings: `playersPerSide - 1`, or every batter with last man standing. */
    private val allOutAt: Int get() = config.playersPerSide - (if (rules.lastManStanding) 0 else 1)

    /** Whether a delivery counts as one of the over's balls. */
    private fun counts(ball: BallEvent): Boolean = ball.isLegal || (ball.extra == ExtraKind.NO_BALL && !rules.rebowlNoBalls)

    /** Index of the innings in progress, if any. */
    private val liveIndex: Int?
        get() {
            val last = innings.lastIndex
            return if (last >= 0 && !innings[last].state.isComplete) last else null
        }

    private fun other(team: TeamID): TeamID = if (team == config.teamA) config.teamB else config.teamA

    /** The innings in progress, if any (for classifying rejected corrections). */
    val liveInnings: Int? get() = liveIndex

    private fun correctedBowler(innings: Int, over: Int): PlayerID? {
        val o = overBowlers[OverKey(innings, over)] ?: return null
        return if (source < o.before) o.bowler else null
    }

    /** Why innings [i] closed. */
    fun endReason(i: Int): CorrectionRejection.InningsEnd {
        val inn = innings[i]
        val s = inn.state
        if (s.wickets >= allOutAt) return CorrectionRejection.InningsEnd.ALL_OUT
        val target = s.target
        if (target != null && s.runs >= target) return CorrectionRejection.InningsEnd.TARGET_REACHED
        if (s.legalBalls >= s.maxLegalBalls) return CorrectionRejection.InningsEnd.OVERS_USED
        if (inn.endedEarly) return CorrectionRejection.InningsEnd.DECLARED
        return CorrectionRejection.InningsEnd.NO_BATTERS
    }

    // MARK: Apply a planned step (corrections)

    /** Applies one step of a [ReplayPlan]: the event, plus a ball correction's striker, bowler and new batter. */
    fun apply(step: Step) {
        source = step.source
        try {
            applyStep(step)
        } finally {
            source = Int.MAX_VALUE
        }
    }

    private fun applyStep(step: Step) {
        val event = step.event
        if (event !is MatchEvent.Ball) {
            apply(event)
            return
        }
        val ball = event.ball
        if (result != null) throw ScoringError.MatchOver
        val i = liveIndex
        if (i == null || innings[i].needsBatter) throw ScoringError.NotExpected(event)
        if (ball.isRetirement) {
            log(ball, step, i, ball.wicket!!.batter, innings[i].bowler)
            apply(event)
        } else {
            val current = innings[i].bowler
            if (innings[i].needsBowler || current == null) throw ScoringError.NotExpected(event)
            var restore: PlayerID? = null
            val want = step.bowler
            if (want != null && want != current) {
                checkBowlerForOneBall(want, innings[i])
                innings[i].bowler = want
                restore = current
            }
            var swapped = false
            val facing = step.striker
            if (facing != null && facing != innings[i].striker) {
                if (facing != innings[i].nonStriker) {
                    throw ScoringError.InvalidCorrection(CorrectionRejection.PlayerNotBatting(facing))
                }
                innings[i].swapEnds()
                swapped = true
            }
            innings[i].striker?.let { log(ball, step, i, it, innings[i].bowler) }
            apply(event)
            if (liveIndex == i) {
                // Put the batters back at the ends they were recorded at, and the recorded
                // bowler back for the rest of the over.
                if (swapped != step.keepEnds) innings[i].swapEnds()
                if (restore != null && innings[i].bowler != null && !innings[i].needsBowler) innings[i].bowler = restore
            }
        }
        val newBatter = step.newBatter
        if (newBatter != null && liveIndex == i && innings[i].needsBatter) {
            apply(MatchEvent.NewBatter(newBatter))
        }
    }

    private fun log(ball: BallEvent, step: Step, i: Int, striker: PlayerID, bowler: PlayerID?) {
        val trace = trace ?: return
        val inn = innings[i]
        val legal = inn.state.legalBalls
        val bpo = maxOf(1, config.ballsPerOver)
        val over = legal / bpo + 1
        val overEdited = overBowlers[OverKey(i, over)]?.let { step.source < it.before } ?: false
        trace.add(
            Delivery(
                eventIndex = step.source, innings = i, over = over, label = "${legal / bpo}.${legal % bpo + 1}",
                ball = ball, striker = striker,
                nonStriker = if (striker == inn.striker) inn.nonStriker else inn.striker,
                bowler = bowler, isEdited = step.edited || overEdited,
            ),
        )
    }

    // MARK: Apply

    fun apply(event: MatchEvent) {
        if (result != null) throw ScoringError.MatchOver
        when (event) {
            is MatchEvent.Toss -> {
                if (toss != null || innings.isNotEmpty() || !(event.winner == config.teamA || event.winner == config.teamB)) {
                    throw ScoringError.NotExpected(event)
                }
                toss = event.winner to event.decision
            }

            is MatchEvent.StartInnings -> startInnings(event)

            is MatchEvent.Ball -> {
                val ball = event.ball
                val i = liveIndex
                if (i == null || innings[i].needsBatter) throw ScoringError.NotExpected(event)
                if (ball.isRetirement) {
                    validate(ball, innings[i])
                    retireOut(ball.wicket!!, i)
                } else {
                    if (innings[i].needsBowler || innings[i].bowler == null) throw ScoringError.NotExpected(event)
                    validate(ball, innings[i])
                    deliver(ball, i)
                }
                closeIfOver(i)
            }

            is MatchEvent.NewBatter -> {
                val player = event.player
                val i = liveIndex
                if (i == null || !innings[i].needsBatter) throw ScoringError.NotExpected(event)
                val inn = innings[i]
                if (player !in inn.squad) throw ScoringError.UnknownPlayer(player)
                val line = inn.line(player)
                if (line != null) {
                    // House rules: a batter retired at the cap may come back once everyone has batted.
                    if (!inn.canReturn(player)) {
                        throw if (line.isOut) ScoringError.PlayerAlreadyOut(player) else ScoringError.NotExpected(event)
                    }
                    inn.updateBatter(player) { it.copy(retiredAtCap = false) }
                    inn.returned = inn.returned + player
                } else {
                    inn.addBatter(player)
                }
                if (inn.striker == null) inn.striker = player else inn.nonStriker = player
                // Two ends can be empty at once (a wicket and a retirement off one ball).
                inn.needsBatter = inn.striker == null || inn.nonStriker == null
                closeIfOver(i)
            }

            is MatchEvent.NewBowler -> {
                val requested = event.player
                val i = liveIndex
                if (i == null || innings[i].needsBatter) throw ScoringError.NotExpected(event)
                val inn = innings[i]
                // A whole-over correction supersedes the bowler recorded for that over.
                val player = correctedBowler(i, nextOver(inn)) ?: requested
                if (!inn.needsBowler) {
                    // Mid-over change (injury) or correcting the choice before the over starts.
                    val current = inn.bowler ?: throw ScoringError.NotExpected(event)
                    if (current == player) {
                        if (player != requested) return
                        throw ScoringError.NotExpected(event)
                    }
                }
                checkBowler(player, inn)
                inn.bowler = player
                inn.needsBowler = false
            }

            is MatchEvent.RetiredHurt -> {
                val player = event.player
                val i = liveIndex
                if (i == null || innings[i].needsBatter) throw ScoringError.NotExpected(event)
                val inn = innings[i]
                if (player !in inn.squad) throw ScoringError.UnknownPlayer(player)
                if (inn.line(player)?.isOut == true) throw ScoringError.PlayerAlreadyOut(player)
                if (!inn.isAtCrease(player)) throw ScoringError.NotExpected(event)
                inn.updateBatter(player) { it.copy(retiredHurt = true) }
                inn.vacate(player)
                inn.needsBatter = true
                closeIfOver(i)
            }

            MatchEvent.SwapStrike -> {
                val i = liveIndex
                if (i == null || innings[i].lastManStanding) throw ScoringError.NotExpected(event)
                innings[i].swapEnds()
            }

            MatchEvent.EndInnings -> {
                val i = liveIndex ?: throw ScoringError.NotExpected(event)
                innings[i].endedEarly = true
                close(i)
            }

            // Corrections are applied by ReplayPlan before reducing, never reduced themselves.
            is MatchEvent.CorrectionEvent -> throw ScoringError.NotExpected(event)
        }
    }

    private fun startInnings(event: MatchEvent.StartInnings) {
        val batting = event.batting
        val striker = event.striker
        val nonStriker = event.nonStriker
        val bowler = correctedBowler(innings.size, 1) ?: event.bowler
        if (innings.size >= 2 || liveIndex != null || !(batting == config.teamA || batting == config.teamB) ||
            config.teamA == config.teamB
        ) {
            throw ScoringError.NotExpected(event)
        }
        val first = innings.firstOrNull()
        val toss = toss
        if (first != null) {
            if (batting != first.state.bowlingTeam) throw ScoringError.NotExpected(event)
        } else if (toss != null) {
            val expected = if (toss.second == TossDecision.BAT) toss.first else other(toss.first)
            if (batting != expected) throw ScoringError.NotExpected(event)
        }
        val bowling = other(batting)
        val squad = squads[batting] ?: emptyList()
        val field = squads[bowling] ?: emptyList()
        if (striker !in squad) throw ScoringError.UnknownPlayer(striker)
        if (nonStriker !in squad) throw ScoringError.UnknownPlayer(nonStriker)
        if (striker == nonStriker) throw ScoringError.NotExpected(event)
        if (bowler !in field) throw ScoringError.UnknownPlayer(bowler)

        val state = InningsState(
            battingTeam = batting, bowlingTeam = bowling,
            target = first?.let { it.state.runs + 1 },
            ballsPerOver = bpo, maxLegalBalls = config.ballsPerInnings,
        )
        val builder = InningsBuilder(state, squad, field)
        builder.retiredCanReturn = rules.retiredCanReturn
        checkBowler(bowler, builder)
        builder.addBatter(striker)
        builder.addBatter(nonStriker)
        builder.striker = striker
        builder.nonStriker = nonStriker
        builder.bowler = bowler
        innings.add(builder)
    }

    // MARK: Validation

    private fun checkBowler(player: PlayerID, inn: InningsBuilder) {
        if (player !in inn.field) throw ScoringError.UnknownPlayer(player)
        // Law 11 / MCC 17.8: nobody bowls two consecutive overs, or parts of them.
        if (player in inn.previousOverBowlers) throw ScoringError.BowlerCannotBowlConsecutiveOvers(player)
        if (exceedsLimit(player, inn)) throw ScoringError.BowlerOverLimit(player)
    }

    /** A ball correction's bowler for one ball: in the field, didn't bowl the previous over, a ball left. */
    private fun checkBowlerForOneBall(player: PlayerID, inn: InningsBuilder) {
        if (player !in inn.field) throw ScoringError.UnknownPlayer(player)
        if (player in inn.previousOverBowlers) throw ScoringError.BowlerCannotBowlConsecutiveOvers(player)
        val maxOvers = config.maxOversPerBowler
        if (maxOvers != null && (inn.bowlerLine(player)?.legalBalls ?: 0) + 1 > maxOvers * bpo) {
            throw ScoringError.BowlerOverLimit(player)
        }
    }

    /** Would bowling the rest of the current over take [player] past `maxOversPerBowler`? */
    private fun exceedsLimit(player: PlayerID, inn: InningsBuilder): Boolean {
        val maxOvers = config.maxOversPerBowler ?: return false
        val bowled = inn.bowlerLine(player)?.legalBalls ?: 0
        val rest = bpo - inn.state.legalBalls % bpo
        return bowled + rest > maxOvers * bpo
    }

    private fun validate(ball: BallEvent, inn: InningsBuilder) {
        if (ball.batRuns < 0 || ball.extraRuns < 0) throw ScoringError.InvalidBall("Runs can't be negative")
        when (ball.extra) {
            null -> if (ball.extraRuns != 0) throw ScoringError.InvalidBall("Extra runs need an extra kind")
            ExtraKind.WIDE -> if (ball.batRuns != 0) throw ScoringError.InvalidBall("A wide can't have runs off the bat")
            ExtraKind.BYE, ExtraKind.LEG_BYE ->
                if (ball.batRuns != 0) throw ScoringError.InvalidBall("Byes and leg byes can't have runs off the bat")
            ExtraKind.NO_BALL -> Unit
        }
        if (ball.isBoundary && ball.batRuns != 4 && ball.batRuns != 6) {
            throw ScoringError.InvalidBall("A boundary off the bat is 4 or 6")
        }
        ball.wall?.let { validateWall(it, ball, inn) }
        val fw = ball.wicket
        if (inn.freeHit && fw != null && !ball.isRetirement && fw.kind != DismissalKind.RUN_OUT && fw.kind != DismissalKind.OBSTRUCTING_FIELD) {
            throw ScoringError.InvalidBall("It's a free hit: only a run out can dismiss the batter")
        }
        val w = ball.wicket ?: return

        if (w.batter !in inn.squad) throw ScoringError.UnknownPlayer(w.batter)
        if (inn.line(w.batter)?.isOut == true) throw ScoringError.PlayerAlreadyOut(w.batter)
        if (!inn.isAtCrease(w.batter)) throw ScoringError.InvalidBall("${w.batter.rawValue} isn't batting")
        val fielder = w.fielder
        if (fielder != null && fielder !in inn.field) throw ScoringError.UnknownPlayer(fielder)
        if (w.batter != inn.striker && !w.kind.canDismissNonStriker) {
            throw ScoringError.InvalidBall("The non-striker can't be out ${w.kind.raw}")
        }
        val noRuns = ball.batRuns == 0 && ball.extraRuns == 0 && !ball.isBoundary
        when (w.kind) {
            DismissalKind.RETIRED_OUT ->
                if (!noRuns || ball.extra != null) {
                    throw ScoringError.InvalidBall("Retired out is recorded on its own, without runs or extras")
                }
            DismissalKind.BOWLED, DismissalKind.CAUGHT, DismissalKind.LBW -> {
                if (ball.extra != null) throw ScoringError.InvalidBall("Can't be ${w.kind.raw} off a ${ball.extra.raw}")
                if (!noRuns) throw ScoringError.InvalidBall("No runs count when ${w.kind.raw}")
            }
            DismissalKind.STUMPED, DismissalKind.HIT_WICKET -> {
                if (!(ball.extra == null || ball.extra == ExtraKind.WIDE)) {
                    throw ScoringError.InvalidBall("Can't be ${w.kind.raw} off a ${ball.extra.raw}")
                }
                if (!noRuns) throw ScoringError.InvalidBall("No runs count when ${w.kind.raw}")
            }
            DismissalKind.RUN_OUT, DismissalKind.OBSTRUCTING_FIELD ->
                if (ball.isBoundary) throw ScoringError.InvalidBall("Can't be ${w.kind.raw} off a boundary")
        }
    }

    /** House rules: a wall or roof hit scores fixed runs off the bat, or is out caught. */
    private fun validateWall(zone: WallZone, ball: BallEvent, inn: InningsBuilder) {
        val rule = rules.wall(zone) ?: throw ScoringError.InvalidBall("This match has no rule for the ${zone.displayName}")
        if (!(ball.extra == null || ball.extra == ExtraKind.NO_BALL)) {
            throw ScoringError.InvalidBall("A ${ball.extra.raw} can't be a ${zone.displayName} hit")
        }
        if (ball.isBoundary || ball.extraRuns != 0) {
            throw ScoringError.InvalidBall("A ${zone.displayName} hit scores its fixed runs only")
        }
        if (rule.out && ball.extra == null && !inn.freeHit) {
            val w = ball.wicket
            if (w == null || w.kind != DismissalKind.CAUGHT || w.batter != inn.striker || ball.batRuns != 0) {
                throw ScoringError.InvalidBall("Hitting the ${zone.displayName} is out caught in this match")
            }
        } else {
            if (ball.wicket != null) throw ScoringError.InvalidBall("A ${zone.displayName} hit can't be out here")
            val worth = if (rule.out) 0 else rule.runs
            if (ball.batRuns != worth) {
                throw ScoringError.InvalidBall("The ${zone.displayName} is worth $worth ${if (worth == 1) "run" else "runs"} in this match")
            }
        }
    }

    // MARK: Laws

    private fun deliver(ball: BallEvent, i: Int) {
        val inn = innings[i]
        val bowler = inn.bowler!!
        val facer = inn.striker!!
        val counted = counts(ball)
        val isWide = ball.extra == ExtraKind.WIDE
        val isNoBall = ball.extra == ExtraKind.NO_BALL
        val penalty = if (isWide) config.wideRuns else if (isNoBall) config.noBallRuns else 0
        val total = ball.batRuns + ball.extraRuns + penalty

        if (inn.state.overs.lastOrNull()?.isComplete ?: true) {
            inn.state = inn.state.copy(overs = inn.state.overs + OverSummary(number = inn.state.overs.size + 1, bowler = bowler))
        }
        val o = inn.state.overs.size - 1
        inn.currentOverBowlers = inn.currentOverBowlers + bowler
        var extras = inn.state.extras
        // Laws 2-4: extras.
        when (ball.extra) {
            ExtraKind.WIDE -> extras = extras.copy(wides = extras.wides + penalty + ball.extraRuns)
            ExtraKind.NO_BALL -> extras = extras.copy(noBalls = extras.noBalls + penalty, byes = extras.byes + ball.extraRuns)
            ExtraKind.BYE -> extras = extras.copy(byes = extras.byes + ball.extraRuns)
            ExtraKind.LEG_BYE -> extras = extras.copy(legByes = extras.legByes + ball.extraRuns)
            null -> Unit
        }
        inn.state = inn.state.copy(runs = inn.state.runs + total, extras = extras)

        // Laws 3-5: the striker faces every ball except a wide.
        inn.updateBatter(inn.striker!!) { line ->
            line.copy(
                runs = line.runs + ball.batRuns,
                balls = line.balls + (if (isWide) 0 else 1),
                fours = line.fours + (if (ball.isBoundary && ball.batRuns == 4) 1 else 0),
                sixes = line.sixes + (if (ball.isBoundary && ball.batRuns == 6) 1 else 0),
            )
        }

        // Bowler: bat runs, wides and the no-ball penalty. Byes/leg byes (also off a no-ball) aren't charged.
        val conceded = ball.batRuns + (if (isWide) penalty + ball.extraRuns else 0) + (if (isNoBall) penalty else 0)
        inn.updateBowler(bowler, bpo) { line ->
            line.copy(
                runsConceded = line.runsConceded + conceded,
                legalBalls = line.legalBalls + (if (counted) 1 else 0),
                wides = line.wides + (if (isWide) 1 else 0),
                noBalls = line.noBalls + (if (isNoBall) 1 else 0),
            )
        }
        inn.currentOverConceded += conceded
        if (counted) inn.state = inn.state.copy(legalBalls = inn.state.legalBalls + 1)
        inn.updateOver(o) { over ->
            over.copy(
                legalBalls = over.legalBalls + (if (counted) 1 else 0),
                runs = over.runs + total,
                balls = over.balls + ball,
            )
        }

        // Law 6: odd runs actually run swap the batters.
        if (ball.runsRun % 2 == 1) inn.swapEnds()

        // Laws 7-9, 14: the dismissed batter's end is vacated for the new batter.
        ball.wicket?.let { w ->
            inn.dismiss(w, if (w.kind.creditsBowler) bowler else null)
            inn.updateOver(o) { it.copy(wickets = it.wickets + 1) }
        }

        // House rules: retire not out at the cap, when someone else can come in and the innings
        // goes on. A batter who came back bats on.
        val cap = rules.retireAt
        val line = inn.line(facer)
        val s = inn.state
        if (cap != null && !inn.lastManStanding && inn.isAtCrease(facer) && facer !in inn.returned &&
            line != null && line.runs >= cap && s.wickets < config.playersPerSide - 1 &&
            inn.freshYetToBat.isNotEmpty() && s.legalBalls < s.maxLegalBalls &&
            !(s.target?.let { s.runs >= it } ?: false)
        ) {
            inn.updateBatter(facer) { it.copy(retiredAtCap = true) }
            inn.vacate(facer)
            inn.needsBatter = true
        }

        // House rules: the ball after a no-ball is a free hit; a wide keeps it for the next ball.
        if (rules.freeHit) {
            if (isNoBall) inn.freeHit = true else if (!isWide) inn.freeHit = false
        }

        // Laws 1, 6, 12: end of over.
        if (counted && inn.state.legalBalls % bpo == 0) {
            inn.updateOver(o) { it.copy(isComplete = true) }
            if (inn.currentOverBowlers.size == 1 && inn.currentOverConceded == 0) {
                inn.updateBowler(bowler, bpo) { it.copy(maidens = it.maidens + 1) }
            }
            inn.swapEnds()
            inn.previousOverBowlers = inn.currentOverBowlers
            inn.currentOverBowlers = emptySet()
            inn.currentOverConceded = 0
            inn.bowler = null
            inn.needsBowler = true
        }
    }

    /** A retired-out wicket: a dead-ball dismissal that is not a delivery. */
    private fun retireOut(wicket: Wicket, i: Int) {
        innings[i].dismiss(wicket, null)
    }

    /** Law 10. */
    private fun closeIfOver(i: Int) {
        settleLastManStanding(i)
        val inn = innings[i]
        val s = inn.state
        val allOut = s.wickets >= allOutAt
        val oversDone = s.legalBalls >= s.maxLegalBalls
        val targetReached = s.target?.let { s.runs >= it } ?: false
        val noOneLeft = inn.needsBatter && inn.yetToBat.isEmpty()
        if (allOut || oversDone || targetReached || noOneLeft) close(i)
    }

    /** House rules: when one batter is left and nobody can join them, they bat on alone and keep strike. */
    private fun settleLastManStanding(i: Int) {
        val inn = innings[i]
        if (!rules.lastManStanding || !inn.needsBatter || inn.lastManStanding) return
        val atCrease = listOfNotNull(inn.striker, inn.nonStriker)
        if (atCrease.size != 1 || inn.state.wickets >= allOutAt ||
            !(inn.state.wickets >= config.playersPerSide - 1 || inn.yetToBat.isEmpty())
        ) {
            return
        }
        inn.striker = atCrease[0]
        inn.nonStriker = null
        inn.needsBatter = false
        inn.lastManStanding = true
    }

    private fun close(i: Int) {
        val inn = innings[i]
        inn.state = inn.state.copy(isComplete = true)
        inn.needsBatter = false
        inn.needsBowler = false
        inn.striker = null
        inn.nonStriker = null
        inn.bowler = null
        if (i == 1) result = decideResult()
    }

    /** Law 13. */
    private fun decideResult(): MatchResult {
        val first = innings[0].state
        val second = innings[1].state
        val target = second.target ?: (first.runs + 1)
        if (second.runs >= target) {
            return MatchResult.WonByWickets(second.battingTeam, maxOf(0, allOutAt - second.wickets), second.ballsRemaining)
        }
        if (innings[1].endedEarly) return MatchResult.NoResult
        if (second.runs == target - 1) return MatchResult.Tie
        return MatchResult.Won(first.battingTeam, target - 1 - second.runs)
    }

    // MARK: Output

    fun snapshot(): MatchState {
        val result = result
        val inningsOut = innings.map { it.output }
        if (result != null) return MatchState(innings = inningsOut, result = result, prompt = Prompt.MATCH_OVER)
        val i = liveIndex
        if (i != null) {
            val inn = innings[i]
            return MatchState(
                innings = inningsOut,
                striker = inn.striker,
                nonStriker = inn.nonStriker,
                bowler = inn.bowler,
                prompt = if (inn.needsBatter) Prompt.NEW_BATTER else if (inn.needsBowler) Prompt.NEW_BOWLER else null,
                yetToBat = inn.yetToBat,
                isFreeHit = inn.freeHit,
                lastManStanding = inn.lastManStanding,
                eligibleBowlers = inn.field.filter { p -> p != inn.bowler && p !in inn.previousOverBowlers && !exceedsLimit(p, inn) },
            )
        }
        val toss = toss
        val prompt = if (innings.isEmpty() && toss == null) Prompt.TOSS else Prompt.OPENERS
        // Squads for the openers picker.
        val batting: TeamID? = innings.firstOrNull()?.state?.bowlingTeam
            ?: toss?.let { if (it.second == TossDecision.BAT) it.first else other(it.first) }
        return MatchState(
            innings = inningsOut,
            prompt = prompt,
            yetToBat = batting?.let { squads[it] } ?: emptyList(),
            eligibleBowlers = batting?.let { squads[other(it)] } ?: emptyList(),
        )
    }
}

/** Mutable working state of one innings. */
internal class InningsBuilder(var state: InningsState, val squad: List<PlayerID>, val field: List<PlayerID>) {
    private val battingIndex = HashMap<PlayerID, Int>()
    private val bowlingIndex = HashMap<PlayerID, Int>()
    var striker: PlayerID? = null
    var nonStriker: PlayerID? = null
    var bowler: PlayerID? = null
    var needsBatter = false
    var needsBowler = false
    var previousOverBowlers: Set<PlayerID> = emptySet()
    var currentOverBowlers: Set<PlayerID> = emptySet()
    var currentOverConceded = 0
    var endedEarly = false

    /** House rules: the next delivery is a free hit. */
    var freeHit = false

    /** House rules: one batter bats alone (no non-striker) and keeps strike. */
    var lastManStanding = false

    /** House rules: retired batters may come back once everyone else has batted. */
    var retiredCanReturn = false

    /** Batters who came back after retiring at the cap (they don't retire again). */
    var returned: Set<PlayerID> = emptySet()

    fun line(p: PlayerID): BatterLine? = battingIndex[p]?.let { state.batting[it] }
    fun bowlerLine(p: PlayerID): BowlerLine? = bowlingIndex[p]?.let { state.bowling[it] }
    fun isAtCrease(p: PlayerID): Boolean = p == striker || p == nonStriker

    /** Players who haven't batted, in squad order. */
    val freshYetToBat: List<PlayerID> get() = squad.filter { !battingIndex.containsKey(it) }

    /** Who can come in next: players who haven't batted, then (house rules) batters retired at the cap. */
    val yetToBat: List<PlayerID>
        get() {
            val fresh = freshYetToBat
            if (fresh.isNotEmpty() || !retiredCanReturn) return fresh
            return state.batting.filter { it.retiredAtCap && !isAtCrease(it.player) }.map { it.player }
        }

    /** A batter retired at the cap may return when nobody fresh is left to bat. */
    fun canReturn(p: PlayerID): Boolean =
        retiredCanReturn && line(p)?.retiredAtCap == true && !isAtCrease(p) && freshYetToBat.isEmpty()

    fun addBatter(p: PlayerID) {
        battingIndex[p] = state.batting.size
        state = state.copy(batting = state.batting + BatterLine(p))
    }

    fun updateBatter(p: PlayerID, change: (BatterLine) -> BatterLine) {
        val i = battingIndex[p] ?: return
        state = state.copy(batting = state.batting.replaced(i, change(state.batting[i])))
    }

    fun updateBowler(p: PlayerID, ballsPerOver: Int, change: (BowlerLine) -> BowlerLine) {
        var i = bowlingIndex[p]
        if (i == null) {
            i = state.bowling.size
            bowlingIndex[p] = i
            state = state.copy(bowling = state.bowling + BowlerLine(p, ballsPerOver = ballsPerOver))
        }
        state = state.copy(bowling = state.bowling.replaced(i, change(state.bowling[i])))
    }

    fun updateOver(o: Int, change: (OverSummary) -> OverSummary) {
        state = state.copy(overs = state.overs.replaced(o, change(state.overs[o])))
    }

    /** The batters change ends. A last man standing has no partner and keeps strike. */
    fun swapEnds() {
        if (lastManStanding) return
        val s = striker
        striker = nonStriker
        nonStriker = s
    }

    fun vacate(p: PlayerID) {
        if (striker == p) striker = null else if (nonStriker == p) nonStriker = null
    }

    fun dismiss(w: Wicket, creditedTo: PlayerID?) {
        state = state.copy(wickets = state.wickets + 1)
        updateBatter(w.batter) { it.copy(dismissal = w, dismissedBy = creditedTo) }
        if (creditedTo != null) updateBowler(creditedTo, state.ballsPerOver) { it.copy(wickets = it.wickets + 1) }
        state = state.copy(
            fallOfWickets = state.fallOfWickets + FallOfWicket(state.wickets, state.runs, state.legalBalls, w.batter),
        )
        vacate(w.batter)
        needsBatter = true
    }

    /** The scorecard view; the current bowler is listed even before their first ball. */
    val output: InningsState
        get() {
            val b = bowler
            if (b != null && !bowlingIndex.containsKey(b)) {
                return state.copy(bowling = state.bowling + BowlerLine(b, ballsPerOver = state.ballsPerOver))
            }
            return state
        }
}

private fun <T> List<T>.replaced(index: Int, value: T): List<T> {
    val out = ArrayList(this)
    out[index] = value
    return out
}
