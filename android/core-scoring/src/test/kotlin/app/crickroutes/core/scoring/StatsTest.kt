package app.crickroutes.core.scoring

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Swift: StatsTests and StatsCacheTests (career stats, leaderboards, the house-rules filter). */
class StatsTest {
    private fun ball(b: BallEvent) = MatchEvent.Ball(b)
    private fun out(kind: DismissalKind, who: String, fielder: String? = null) = ball(BallEvent.out(kind, p(who), fielder?.let(::p)))

    private fun innings(vararg events: MatchEvent, overs: Int = 1, players: Int = 5, ballsPerOver: Int = 6): Match {
        val m = makeMatch(overs, players, ballsPerOver = ballsPerOver)
        m.play(MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("b1")))
        events.forEach { m.record(it) }
        return m
    }

    // a1: 6 (3 balls) out · 10* (6 balls) · 0 (1 ball) out
    private fun battingMatches() = listOf(
        innings(ball(BallEvent.four), ball(BallEvent.runs(2)), out(DismissalKind.BOWLED, "a1")),
        innings(ball(BallEvent.six), ball(BallEvent.four), ball(BallEvent.dot), ball(BallEvent.dot), ball(BallEvent.dot), ball(BallEvent.dot)),
        innings(out(DismissalKind.CAUGHT, "a1", "b2")),
    )

    // b1: 3/4 · 3/2 · 0/0 (maiden)
    private fun bowlingMatches() = listOf(
        innings(
            ball(BallEvent.four), out(DismissalKind.BOWLED, "a1"), MatchEvent.NewBatter(p("a3")), out(DismissalKind.BOWLED, "a3"),
            MatchEvent.NewBatter(p("a4")), out(DismissalKind.LBW, "a4"), MatchEvent.NewBatter(p("a5")), ball(BallEvent.dot), ball(BallEvent.dot),
        ),
        innings(
            ball(BallEvent.runs(2)), out(DismissalKind.BOWLED, "a1"), MatchEvent.NewBatter(p("a3")), out(DismissalKind.BOWLED, "a3"),
            MatchEvent.NewBatter(p("a4")), out(DismissalKind.CAUGHT, "a4", "b2"), MatchEvent.NewBatter(p("a5")), ball(BallEvent.dot), ball(BallEvent.dot),
        ),
        innings(ball(BallEvent.dot), ball(BallEvent.dot), ball(BallEvent.dot), ball(BallEvent.dot), ball(BallEvent.legByes(1)), ball(BallEvent.dot)),
    )

    @Test
    fun battingCareer() {
        val c = CareerStats.batting(p("a1"), battingMatches())
        assertEquals(BattingCareer(matches = 3, innings = 3, notOuts = 1, runs = 16, balls = 10, highest = 10, highestNotOut = true, fours = 2, sixes = 1, ducks = 1), c)
        assertEquals(2, c.dismissals)
        assertTrue(approx(c.average, 8.0) && approx(c.strikeRate, 160.0))
        val a2 = CareerStats.batting(p("a2"), battingMatches())
        assertTrue(a2.innings == 3 && a2.notOuts == 3 && a2.average == null && a2.strikeRate == null && a2.ducks == 0)
        assertEquals(3, CareerStats.batting(p("a5"), battingMatches()).matches)
        assertEquals(BattingCareer(), CareerStats.batting(p("nobody"), battingMatches()))
    }

    @Test
    fun bowlingCareerAndBestFigures() {
        val c = CareerStats.bowling(p("b1"), bowlingMatches())
        assertTrue(c.innings == 3 && c.legalBalls == 18 && c.runsConceded == 6 && c.wickets == 6 && c.maidens == 1)
        assertEquals(3 to 2, c.best)
        assertTrue(approx(c.average, 1.0) && approx(c.economy, 2.0) && approx(c.strikeRate, 3.0))
        assertEquals(3 to 2, CareerStats.bowling(p("b1"), bowlingMatches().reversed()).best)
        val none = CareerStats.bowling(p("b5"), bowlingMatches())
        assertTrue(none == BowlingCareer() && none.best == null && none.economy == null)
        val widesOnly = CareerStats.bowling(p("b1"), listOf(innings(ball(BallEvent.wide()), MatchEvent.EndInnings)))
        assertTrue(widesOnly.innings == 1 && widesOnly.legalBalls == 0 && widesOnly.runsConceded == 1 && widesOnly.economy == null)
    }

    @Test
    fun economyRespectsEachMatchsBallsPerOver() {
        val eight = innings(ball(BallEvent.four), *Array(7) { ball(BallEvent.dot) }, ballsPerOver = 8)
        val six = innings(ball(BallEvent.four), *Array(5) { ball(BallEvent.dot) })
        val c = CareerStats.bowling(p("b1"), listOf(eight, six))
        assertTrue(approx(c.economy, 4.0) && approx(c.oversBowled, 2.0))
    }

    @Test
    fun unreplayableMatchesAreSkipped() {
        val bad = innings(ball(BallEvent.four)).copy(events = listOf(ball(BallEvent.dot)))
        val c = CareerStats.batting(p("a1"), listOf(bad, innings(ball(BallEvent.four))))
        assertTrue(c.innings == 1 && c.runs == 4)
    }

    @Test
    fun leaderboards() {
        val players = makeMatch().players
        val matches = battingMatches() + bowlingMatches()
        val runs = CareerStats.leaderboard(LeaderboardMetric.RUNS, players, matches, 3)
        assertEquals(listOf(p("a1"), p("a2"), p("a3")), runs.map { it.first })
        assertEquals(listOf(22.0, 0.0, 0.0), runs.map { it.second })
        val wickets = CareerStats.leaderboard(LeaderboardMetric.WICKETS, players, matches, 10)
        assertEquals(listOf(p("b1") to 8.0), wickets)
        assertTrue(CareerStats.leaderboard(LeaderboardMetric.RUNS, players, matches, 0).isEmpty())
        val avg = CareerStats.leaderboard(LeaderboardMetric.BATTING_AVERAGE, players, battingMatches(), 10)
        assertEquals(listOf(p("a1")), avg.map { it.first })
        assertTrue(CareerStats.leaderboard(LeaderboardMetric.STRIKE_RATE, players, battingMatches().take(2), 10).isEmpty())
    }

    @Test
    fun economyNeedsThirtyBallsAndRanksLowestFirst() {
        val m = makeMatch(overs = 10, players = 5)
        m.play(MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("b1")))
        for (over in 0 until 10) {
            if (over > 0) m.record(MatchEvent.NewBowler(if (over % 2 == 0) p("b1") else p("b2")))
            m.balls(if (over % 2 == 0) BallEvent.runs(1) else BallEvent.dot)
            m.dots(5)
        }
        val short = innings(*Array(6) { ball(BallEvent.dot) })
        val eco = CareerStats.leaderboard(LeaderboardMetric.ECONOMY, makeMatch().players, listOf(m, short), 10)
        assertEquals(listOf(p("b2"), p("b1")), eco.map { it.first })
        assertTrue(approx(eco[0].second, 0.0) && approx(eco[1].second, 5.0 / 6.0))
    }

    @Test
    fun houseRuleMatchesAreKeptApartAndTheCacheAgrees() {
        val standard = battingMatches()
        val box = innings(ball(BallEvent.six)).also { it.config = it.config.copy(id = "box", format = MatchFormat.BOX) }
        val all = standard.mapIndexed { i, m -> m.also { it.config = it.config.copy(id = "s$i") } } + box
        assertTrue(box.config.usesHouseRules && !standard[0].config.usesHouseRules)
        assertEquals(16, CareerStats.batting(p("a1"), all, StatsFormatFilter.STANDARD_ONLY).runs)
        assertEquals(6, CareerStats.batting(p("a1"), all, StatsFormatFilter.HOUSE_RULES).runs)
        assertEquals(22, CareerStats.batting(p("a1"), all, StatsFormatFilter.ALL).runs)
        val cache = StatsCache()
        for (filter in StatsFormatFilter.entries) {
            assertEquals(CareerStats.batting(p("a1"), all, filter), cache.batting(p("a1"), all, filter))
            assertEquals(CareerStats.bowling(p("b1"), all, filter), cache.bowling(p("b1"), all, filter))
            assertEquals(
                CareerStats.leaderboard(LeaderboardMetric.RUNS, makeMatch().players, all, 5, filter),
                cache.leaderboard(LeaderboardMetric.RUNS, makeMatch().players, all, 5, filter),
            )
        }
        assertEquals(4, cache.replays)
        cache.batting(p("a2"), all)
        assertEquals(4, cache.replays)
        cache.invalidate("box")
        cache.batting(p("a1"), all)
        assertEquals(5, cache.replays)
        assertNull(StatsCache().state(innings().copy(events = listOf(ball(BallEvent.dot)))))
        assertEquals(
            "House rules: Box cricket · 5 a side · last man standing · side wall +1 · back wall +2 · roof = out · free hit",
            makeMatch().config.copy(format = MatchFormat.BOX, houseRules = MatchFormat.BOX.preset.houseRules).houseRulesSummary,
        )
    }
}
