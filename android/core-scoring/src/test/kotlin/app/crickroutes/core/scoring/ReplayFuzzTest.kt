package app.crickroutes.core.scoring

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Idea #16 (Swift: ReplayFuzzTests): random matches of balls, undos and corrections, with and
 * without house rules. After every step the match must replay from its events to the same
 * state it had live, every total must add up, and a rejected event or correction must leave
 * the match untouched.
 *
 * Seeded, so a failure reproduces: the message names the seed and the step. Scale it up with
 * `CR_FUZZ_MATCHES=5000` (and `CR_FUZZ_SEED=<n>` to replay one run). The random sequence is not
 * Swift's (Swift's `Int.random(in:using:)` algorithm isn't specified), only the same generator
 * (SplitMix64) and the same distribution of actions.
 */
class ReplayFuzzTest {
    companion object {
        val baseSeed: Long = System.getenv("CR_FUZZ_SEED")?.toLongOrNull() ?: 0x5EEDC0DEL
        val matchCount: Int = System.getenv("CR_FUZZ_MATCHES")?.toIntOrNull() ?: 100
    }

    @Test
    fun randomBallsUndosAndCorrectionsAlwaysReplay() {
        val tally = Tally()
        for (n in 0 until matchCount) Fuzzer(baseSeed + n).run(tally)
        println("[fuzz] $matchCount matches from seed $baseSeed: $tally")
        assertTrue(tally.steps > matchCount * 40)
        assertTrue(tally.undos > 0 && tally.rejectedEvents > 0 && tally.finishedMatches > 0)
        for (kind in listOf("ball", "overBowler", "swapPlayers")) {
            assertTrue((tally.accepted[kind] ?: 0) > 0, "no accepted $kind correction")
            assertTrue((tally.rejected[kind] ?: 0) > 0, "no rejected $kind correction")
        }
    }

    @Test
    fun randomHouseRuleMatchesAlwaysReplay() {
        val tally = Tally()
        for (n in 0 until matchCount) Fuzzer(baseSeed + 0x6000_0000L + n, houseRules = true).run(tally)
        println("[fuzz] house rules, $matchCount matches: $tally")
        assertTrue(tally.steps > matchCount * 40)
        assertTrue(tally.undos > 0 && tally.rejectedEvents > 0 && tally.finishedMatches > 0)
        assertTrue((tally.accepted["ball"] ?: 0) > 0, "no accepted ball correction")
        for (what in listOf("wall", "out off the roof or a wall", "last man standing", "free hit", "retired at the cap", "no-ball counted")) {
            assertTrue((tally.houseRules[what] ?: 0) > 0, "the fuzz never reached: $what")
        }
    }

    @Test
    fun theGeneratorIsDeterministic() {
        val a = Fuzzer(42)
        val b = Fuzzer(42)
        val ta = Tally()
        val tb = Tally()
        a.run(ta)
        b.run(tb)
        assertEquals(a.match.events, b.match.events)
        assertEquals(ta, tb)
    }
}

/** Counts of what a fuzz run did. */
data class Tally(
    var steps: Int = 0,
    var undos: Int = 0,
    var rejectedEvents: Int = 0,
    val accepted: MutableMap<String, Int> = sortedMapOf(),
    val rejected: MutableMap<String, Int> = sortedMapOf(),
    val rejections: MutableMap<String, Int> = sortedMapOf(),
    var finishedMatches: Int = 0,
    val houseRules: MutableMap<String, Int> = sortedMapOf(),
)

private fun MutableMap<String, Int>.bump(key: String) {
    this[key] = (this[key] ?: 0) + 1
}

/** SplitMix64: tiny, fast and the same on every platform. */
class SeededRNG(private var state: Long) {
    fun next(): Long {
        state += -0x61c8864680b583ebL // 0x9E3779B97F4A7C15
        var z = state
        z = (z xor (z ushr 30)) * -0x40a7b892e31b1a47L // 0xBF58476D1CE4E5B9
        z = (z xor (z ushr 27)) * -0x6b2fb644ecceee15L // 0x94D049BB133111EB
        return z xor (z ushr 31)
    }

    /** Uniform in [lo, hi] (inclusive). */
    fun int(lo: Int, hi: Int): Int = lo + ((next() ushr 1) % (hi - lo + 1).toLong()).toInt()
    fun double(): Double = (next() ushr 11).toDouble() / (1L shl 53).toDouble()
    fun chance(p: Double): Boolean = double() < p
    fun bool(): Boolean = next() < 0
    fun <T> pick(items: List<T>): T? = if (items.isEmpty()) null else items[int(0, items.size - 1)]
    fun <T> shuffled(items: List<T>): List<T> {
        val out = items.toMutableList()
        for (i in out.indices.reversed()) {
            val j = int(0, i)
            val t = out[i]
            out[i] = out[j]
            out[j] = t
        }
        return out
    }
}

class FuzzFailure(message: String) : AssertionError(message)

class Fuzzer(val seed: Long, houseRules: Boolean = false) {
    private val rng = SeededRNG(seed)
    val match: Match
    /** The state after each prefix of the events (index = event count). */
    private val history = mutableListOf<MatchState>()
    /** Reduced one event at a time, the way a live session does; must equal a full replay. */
    private var live: Reducer
    private var step = 0
    private var newPlayers = 0
    /** Called with the match after every step (the journal fuzz saves it, like the app does). */
    var onStep: ((Match) -> Unit)? = null

    init {
        val players = rng.int(3, 6)
        val overs = rng.int(1, 4)
        val bpo = rng.pick(listOf(4, 6, 6, 6, 8))!!
        val limit: Int? = if (rng.bool()) null else maxOf(1, (overs + 1) / 2)
        match = makeMatch(overs, players, limit, bpo)
        if (houseRules) {
            fun wall(): WallRule? = when (rng.int(0, 3)) {
                0 -> null
                1 -> WallRule.OUT
                else -> WallRule.runs(rng.int(0, 4))
            }
            match.config = match.config.copy(
                format = rng.pick(listOf(MatchFormat.BOX, MatchFormat.GULLY, MatchFormat.CUSTOM)),
                wideRuns = rng.int(0, 2),
                noBallRuns = rng.int(0, 2),
                houseRules = HouseRules(
                    lastManStanding = rng.double() < 0.7,
                    sideWall = wall(), backWall = wall(), roof = wall(),
                    rebowlNoBalls = rng.bool(), freeHit = rng.double() < 0.7,
                    retireAt = if (rng.bool()) rng.int(3, 12) else null,
                    retiredCanReturn = rng.bool(),
                ),
            )
        }
        history.add(match.state())
        live = Reducer.of(match)
    }

    fun run(tally: Tally) {
        val steps = rng.int(40, 160)
        repeat(steps) {
            step += 1
            tally.steps += 1
            val roll = rng.double()
            when {
                roll < 0.08 -> undo(tally)
                roll < 0.25 -> correct(tally)
                else -> play(tally)
            }
            checkTotals()
            onStep?.invoke(match)
            if (step % 25 == 0) checkReplays()
        }
        checkReplays()
        expect(match.changeLog().size == match.corrections.size) { "change log != corrections" }
        if (match.state().result != null) tally.finishedMatches += 1
    }

    // MARK: Actions

    private fun undo(tally: Tally) {
        if (match.events.isEmpty()) return
        match.undo()
        tally.undos += 1
        history.removeAt(history.lastIndex)
        live = match.reducer()
    }

    private fun play(tally: Tally) {
        val state = match.state()
        val event = randomEvent(state) ?: return undo(tally)
        val before = match.events
        try {
            match.record(event)
        } catch (e: ScoringError) {
            tally.rejectedEvents += 1
            expect(match.events == before) { "a rejected $event ($e) changed the events" }
            return
        }
        try {
            live.apply(event)
        } catch (e: ScoringError) {
            throw fail("the live reducer refused $event that record() accepted: $e")
        }
        val now = match.state()
        expect(live.snapshot() == now) { "live state differs from a full replay after $event" }
        history.add(now)
        if (match.config.houseRules != null) count(event, state, now, tally)
    }

    private fun correct(tally: Tally) {
        val state = match.state()
        val edit = randomCorrection(state) ?: return
        val before = match.events
        val newPlayer = (edit as? CorrectionEdit.SwapPlayers)?.with?.takeIf { match.player(it) == null }?.let { ScoringPlayer(it, "New ${it.rawValue}") }
        try {
            match.correct(edit, "fuzz", "Fuzz", IsoDate.ofEpochSeconds(1_790_000_000), newPlayer)
        } catch (e: ScoringError.InvalidCorrection) {
            tally.rejected.bump(edit.kind)
            tally.rejections.bump(e.reason.code)
            expect(match.events == before) { "a rejected correction $edit (${e.reason}) changed the events" }
            expect(match.state() == state) { "a rejected correction changed the state" }
            expect(e.reason.message { match.nameOf(it) }.isNotEmpty()) { "empty message for ${e.reason}" }
            return
        }
        tally.accepted.bump(edit.kind)
        live = match.reducer()
        history.add(match.state())
    }

    /** Which house-rule situations a step reached. */
    private fun count(event: MatchEvent, before: MatchState, after: MatchState, tally: Tally) {
        if (event is MatchEvent.Ball) {
            val ball = event.ball
            if (ball.wall != null) tally.houseRules.bump(if (ball.wicket == null) "wall" else "out off the roof or a wall")
            if (ball.extra == ExtraKind.NO_BALL && match.config.houseRules?.rebowlNoBalls == false) tally.houseRules.bump("no-ball counted")
        }
        if (after.lastManStanding) tally.houseRules.bump("last man standing")
        if (after.isFreeHit) tally.houseRules.bump("free hit")
        val retired = { s: MatchState -> s.innings.flatMap { it.batting }.count { it.retiredAtCap } }
        if (retired(after) > retired(before)) tally.houseRules.bump("retired at the cap")
    }

    // MARK: Random events

    private val allPlayers: List<PlayerID> get() = match.currentTeams.flatMap { it.playerIDs }

    private fun randomEvent(s: MatchState): MatchEvent? {
        // Now and then something illegal, to prove rejections leave the match untouched.
        if (rng.chance(0.03)) {
            val pl = rng.pick(allPlayers)
            if (pl != null) {
                return rng.pick(
                    listOf(
                        MatchEvent.NewBatter(pl), MatchEvent.NewBowler(pl), MatchEvent.Ball(BallEvent(batRuns = -1)),
                        MatchEvent.Ball(BallEvent.out(DismissalKind.CAUGHT, pl)), MatchEvent.Toss(strikers, TossDecision.BAT),
                    ),
                )
            }
        }
        return when (s.prompt) {
            Prompt.MATCH_OVER -> null
            Prompt.TOSS, Prompt.OPENERS -> {
                if (s.prompt == Prompt.TOSS && rng.chance(0.5)) {
                    return MatchEvent.Toss(if (rng.chance(0.5)) strikers else titans, if (rng.chance(0.5)) TossDecision.BAT else TossDecision.BOWL)
                }
                val first = s.innings.firstOrNull()
                val batting = when {
                    first != null -> first.bowlingTeam
                    s.yetToBat.isNotEmpty() -> match.currentTeams.firstOrNull { s.yetToBat[0] in it.playerIDs }?.id ?: strikers
                    else -> strikers
                }
                val squad = match.team(batting)?.playerIDs ?: emptyList()
                val field = match.team(if (batting == strikers) titans else strikers)?.playerIDs ?: emptyList()
                val openers = rng.shuffled(squad)
                val bowler = rng.pick(field)
                if (openers.size < 2 || bowler == null) null else MatchEvent.StartInnings(batting, openers[0], openers[1], bowler)
            }
            Prompt.NEW_BATTER -> rng.pick(s.yetToBat)?.let { MatchEvent.NewBatter(it) }
            Prompt.NEW_BOWLER -> rng.pick(s.eligibleBowlers)?.let { MatchEvent.NewBowler(it) } ?: MatchEvent.EndInnings
            null -> {
                val r = rng.double()
                when {
                    r < 0.02 -> MatchEvent.SwapStrike
                    r < 0.035 && s.eligibleBowlers.isNotEmpty() -> MatchEvent.NewBowler(rng.pick(s.eligibleBowlers)!!)
                    r < 0.045 && (s.striker != null || s.nonStriker != null) -> MatchEvent.RetiredHurt(rng.pick(listOfNotNull(s.striker, s.nonStriker))!!)
                    r < 0.05 -> MatchEvent.EndInnings
                    else -> MatchEvent.Ball(
                        randomBall(s.striker, s.nonStriker, s.innings.lastOrNull()?.let { match.team(it.bowlingTeam)?.playerIDs } ?: emptyList(), s.isFreeHit),
                    )
                }
            }
        }
    }

    private fun randomBall(striker: PlayerID?, nonStriker: PlayerID?, field: List<PlayerID>, freeHit: Boolean = false): BallEvent {
        // House rules: a wall or roof hit, as the scoring pad's quick keys record it.
        val walls = match.config.houseRules?.walls ?: emptyList()
        if (striker != null && walls.isNotEmpty() && rng.chance(0.15)) {
            val zone = rng.pick(walls)!!.first
            val wb = match.config.wallBall(zone, striker, freeHit)
            if (wb != null) return if (rng.chance(0.03)) wb.copy(batRuns = wb.batRuns + 1) else wb // now and then a wrong value
        }
        var ball = when (rng.int(0, 99)) {
            in 0 until 30 -> BallEvent.dot
            in 30 until 52 -> BallEvent.runs(rng.int(1, 3))
            in 52 until 60 -> BallEvent.four
            in 60 until 64 -> BallEvent.six
            in 64 until 70 -> BallEvent.wide(rng.int(0, 2))
            in 70 until 75 -> if (rng.chance(0.7)) BallEvent.noBall(bat = rng.pick(listOf(0, 1, 2, 4, 6))!!) else BallEvent.noBall(byes = rng.int(1, 2))
            in 75 until 79 -> BallEvent.byes(rng.int(1, 4))
            in 79 until 82 -> BallEvent.legByes(rng.int(1, 2))
            else -> randomWicket(striker, nonStriker, field)
        }
        if (ball.extra == ExtraKind.NO_BALL && (ball.batRuns == 4 || ball.batRuns == 6)) ball = ball.copy(isBoundary = rng.chance(0.7))
        if (ball.extra != ExtraKind.WIDE && !ball.isRetirement && rng.chance(0.2)) {
            ball = ball.copy(shot = ShotPlacement(rng.int(-179, 180), ShotDistance.OUTER, StrokeType.DRIVE))
        }
        return ball
    }

    private fun randomWicket(striker: PlayerID?, nonStriker: PlayerID?, field: List<PlayerID>): BallEvent {
        if (striker == null) return BallEvent.dot
        val fielder = if (rng.chance(0.7)) rng.pick(field) else null
        return when (rng.int(0, 7)) {
            0 -> BallEvent.out(DismissalKind.BOWLED, striker)
            1 -> BallEvent.out(DismissalKind.CAUGHT, striker, fielder)
            2 -> BallEvent.out(DismissalKind.LBW, striker)
            3 -> BallEvent(extra = if (rng.chance(0.3)) ExtraKind.WIDE else null, wicket = Wicket(DismissalKind.STUMPED, striker, fielder))
            4 -> BallEvent.out(DismissalKind.HIT_WICKET, striker)
            5, 6 -> {
                val who = if (rng.chance(0.6)) striker else (nonStriker ?: striker)
                BallEvent(
                    batRuns = rng.int(0, 2), extra = if (rng.chance(0.2)) ExtraKind.NO_BALL else null,
                    wicket = Wicket(DismissalKind.RUN_OUT, who, fielder),
                )
            }
            else -> BallEvent.out(DismissalKind.RETIRED_OUT, if (rng.chance(0.5)) striker else (nonStriker ?: striker))
        }
    }

    private fun randomCorrection(s: MatchState): CorrectionEdit? {
        val deliveries = match.deliveries()
        return when (rng.int(0, 9)) {
            in 0 until 6 -> {
                // A ball: mostly a real delivery, sometimes any event index.
                if (match.events.isEmpty()) return null
                if (rng.chance(0.05)) return CorrectionEdit.BallEdit(rng.int(-1, match.events.size), BallEvent.dot)
                val d = rng.pick(deliveries) ?: return null
                val field = match.team(s.innings.getOrNull(d.innings)?.bowlingTeam ?: titans)?.playerIDs ?: emptyList()
                val batting = match.team(s.innings.getOrNull(d.innings)?.battingTeam ?: strikers)?.playerIDs ?: emptyList()
                if (d.ball.isRetirement) {
                    val ball = if (rng.chance(0.8)) BallEvent.out(DismissalKind.RETIRED_OUT, rng.pick(listOfNotNull(d.striker, d.nonStriker))!!) else BallEvent.dot
                    return CorrectionEdit.BallEdit(d.eventIndex, ball)
                }
                val facing = if (rng.chance(0.2)) (d.nonStriker ?: d.striker) else d.striker
                var ball = randomBall(facing, if (facing == d.striker) d.nonStriker else d.striker, field)
                if (ball.isRetirement) ball = BallEvent.dot
                val striker = if (rng.chance(0.2)) (if (rng.chance(0.8)) facing else rng.pick(batting)) else null
                val bowler = if (rng.chance(0.15)) rng.pick(field) else null
                val newBatter = if (ball.wicket != null && rng.chance(0.8)) rng.pick(batting) else null
                CorrectionEdit.BallEdit(d.eventIndex, ball, striker, bowler, newBatter)
            }
            in 6 until 8 -> {
                if (s.innings.isEmpty()) return null
                val inn = rng.int(1, s.innings.size)
                val bowled = s.innings[inn - 1].overs.count { it.balls.isNotEmpty() }
                if (bowled <= 0) return CorrectionEdit.OverBowler(inn, listOf(1), p("b1"))
                val overs = mutableListOf(rng.int(1, bowled))
                if (rng.chance(0.3)) overs.add(rng.int(1, bowled + 1))
                val field = match.team(s.innings[inn - 1].bowlingTeam)?.playerIDs ?: emptyList()
                rng.pick(field)?.let { CorrectionEdit.OverBowler(inn, overs, it) }
            }
            else -> {
                val a = rng.pick(allPlayers) ?: return null
                if (rng.chance(0.3)) {
                    newPlayers += 1
                    return CorrectionEdit.SwapPlayers(a, PlayerID("new$newPlayers"))
                }
                rng.pick(allPlayers)?.let { CorrectionEdit.SwapPlayers(a, it) }
            }
        }
    }

    // MARK: Invariants

    private fun fail(what: String) =
        FuzzFailure("fuzz seed $seed step $step: $what\nevents: ${ContractJson.canonical(kotlinx.serialization.json.JsonArray(match.events.map { ContractJson.encode(it) }))}")

    private inline fun expect(ok: Boolean, what: () -> String) {
        if (!ok) throw fail(what())
    }

    /** Every total in the scorecard adds up. */
    private fun checkTotals() {
        val s = match.state()
        val c = match.config
        expect(history.size == match.events.size + 1 && history.last() == s) { "history out of step, or state changed without an event" }
        for ((k, inn) in s.innings.withIndex()) {
            val n = k + 1
            val batRuns = inn.batting.sumOf { it.runs }
            expect(inn.runs == batRuns + inn.extras.total) { "innings $n: runs ${inn.runs} != batters $batRuns + extras ${inn.extras.total}" }
            expect(inn.runs == inn.bowling.sumOf { it.runsConceded } + inn.extras.byes + inn.extras.legByes) { "innings $n: runs != bowlers + byes + leg byes" }
            expect(inn.runs == inn.overs.sumOf { it.runs }) { "innings $n: runs != sum of overs" }
            expect(inn.legalBalls == inn.bowling.sumOf { it.legalBalls }) { "innings $n: legal balls != bowlers'" }
            expect(inn.legalBalls == inn.overs.sumOf { it.legalBalls }) { "innings $n: legal balls != overs'" }
            val faced = inn.overs.flatMap { it.balls }.count { it.extra != ExtraKind.WIDE }
            expect(faced == inn.batting.sumOf { it.balls }) { "innings $n: balls faced != non-wide deliveries" }
            expect(inn.wickets == inn.fallOfWickets.size && inn.wickets == inn.batting.count { it.isOut }) { "innings $n: wickets disagree" }
            expect(inn.bowling.sumOf { it.wickets } == inn.batting.count { it.dismissedBy != null }) { "innings $n: bowlers' wickets != credited dismissals" }
            val allOut = c.playersPerSide - (if (c.houseRules?.lastManStanding == true) 0 else 1)
            expect(inn.wickets <= allOut && inn.legalBalls <= c.ballsPerInnings) { "innings $n: past all out or the overs" }
            expect(inn.batting.none { it.retiredAtCap && it.isOut }) { "innings $n: a batter both retired and out" }
            for ((j, over) in inn.overs.withIndex()) {
                expect(over.number == j + 1) { "innings $n: over numbers" }
                expect(over.isComplete == (over.legalBalls == c.ballsPerOver)) { "innings $n over ${j + 1}: length" }
                expect(over.isComplete || j == inn.overs.lastIndex) { "innings $n: unfinished over ${j + 1} in the middle" }
            }
            expect(inn.fallOfWickets.zipWithNext().all { (a, b) -> a.runs <= b.runs } && inn.fallOfWickets.all { it.runs <= inn.runs }) {
                "innings $n: fall of wickets out of order"
            }
            expect(inn.batting.map { it.player }.toSet().size == inn.batting.size) { "innings $n: a batter listed twice" }
            if (k == 1) expect(inn.target == s.innings[0].runs + 1) { "target != first innings + 1" }
        }
        if (s.result != null) expect(s.innings.size == 2 && s.innings.all { it.isComplete }) { "a result with an innings unfinished" }
        if (s.lastManStanding) {
            expect(c.houseRules?.lastManStanding == true && s.striker != null && s.nonStriker == null && s.prompt != Prompt.NEW_BATTER) {
                "last man standing without the rule, or with a partner"
            }
        }
        if (s.isFreeHit) expect(c.houseRules?.freeHit == true) { "a free hit without the rule" }
    }

    /** The same state from every way of rebuilding the match. */
    private fun checkReplays() {
        val s = match.state()
        val decoded = ContractJson.decodeMatch(ContractJson.encodeMatchString(match))
        expect(decoded.events == match.events) { "events don't survive JSON" }
        expect(decoded.state() == s) { "state differs after a JSON round trip" }
        val rerecorded = try {
            Match.recording(match.config, match.teams, match.players, match.events)
        } catch (e: ScoringError) {
            throw fail("the log doesn't re-record from scratch: $e")
        }
        expect(rerecorded.state() == s) { "state differs when re-recorded event by event" }
        val inOvers = s.innings.sumOf { inn -> inn.overs.sumOf { it.balls.size } }
        expect(match.deliveries().count { !it.ball.isRetirement } == inOvers) { "ball-by-ball list != deliveries in the overs" }
        val batRuns = s.innings.flatMap { it.batting }.sumOf { it.runs }
        val careers = match.currentTeams.flatMap { it.playerIDs }.sumOf { CareerStats.batting(it, listOf(match)).runs }
        expect(batRuns == careers) { "career runs $careers != scorecard runs $batRuns" }
    }
}
