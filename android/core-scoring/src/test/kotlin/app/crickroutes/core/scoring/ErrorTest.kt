package app.crickroutes.core.scoring

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

/** Swift: ErrorTests. Same events, same errors, same messages. */
class ErrorTest {
    private fun ball(b: BallEvent) = MatchEvent.Ball(b)

    @Test
    fun notExpected() {
        val m = makeMatch()
        fun ne(e: MatchEvent) = assertEquals(ScoringError.NotExpected(e), m.error(e), "$e")
        ne(ball(BallEvent.dot))
        ne(MatchEvent.NewBowler(p("b1")))
        ne(MatchEvent.SwapStrike)
        ne(MatchEvent.EndInnings)
        ne(MatchEvent.Toss(TeamID("t9"), TossDecision.BAT))
        m.play(MatchEvent.Toss(strikers, TossDecision.BAT))
        ne(MatchEvent.Toss(strikers, TossDecision.BAT))
        ne(MatchEvent.StartInnings(strikers, p("a1"), p("a1"), p("b1")))
        m.play(MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("b1")))
        ne(MatchEvent.StartInnings(titans, p("b1"), p("b2"), p("a1")))
        ne(MatchEvent.NewBatter(p("a3")))
        ne(MatchEvent.NewBowler(p("b1")))
        m.balls(BallEvent.out(DismissalKind.BOWLED, p("a1")))
        ne(ball(BallEvent.dot))
        ne(MatchEvent.NewBowler(p("b2")))
        ne(MatchEvent.RetiredHurt(p("a2")))
        ne(MatchEvent.NewBatter(p("a2")))
        m.play(MatchEvent.NewBatter(p("a3")))
        m.dots(5)
        ne(ball(BallEvent.dot))
        ne(MatchEvent.RetiredHurt(p("a4")))
    }

    @Test
    fun unknownPlayer() {
        val m = makeMatch()
        assertEquals(ScoringError.UnknownPlayer(p("b1")), m.error(MatchEvent.StartInnings(strikers, p("b1"), p("a2"), p("b2"))))
        assertEquals(ScoringError.UnknownPlayer(p("a3")), m.error(MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("a3"))))
        m.play(MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("b1")))
        assertEquals(ScoringError.UnknownPlayer(p("a5")), m.error(ball(BallEvent.out(DismissalKind.CAUGHT, p("a1"), p("a5")))))
        assertEquals(ScoringError.UnknownPlayer(p("zz")), m.error(ball(BallEvent.out(DismissalKind.BOWLED, p("zz")))))
        assertEquals(ScoringError.UnknownPlayer(p("a4")), m.error(MatchEvent.NewBowler(p("a4"))))
        assertEquals(ScoringError.UnknownPlayer(p("b1")), m.error(MatchEvent.RetiredHurt(p("b1"))))
        m.balls(BallEvent.out(DismissalKind.BOWLED, p("a1")))
        assertEquals(ScoringError.UnknownPlayer(p("b3")), m.error(MatchEvent.NewBatter(p("b3"))))
    }

    @Test
    fun playerAlreadyOutConsecutiveOversAndOverLimit() {
        val m = startedMatch()
        m.balls(BallEvent.out(DismissalKind.BOWLED, p("a1")))
        assertEquals(ScoringError.PlayerAlreadyOut(p("a1")), m.error(MatchEvent.NewBatter(p("a1"))))
        m.play(MatchEvent.NewBatter(p("a3")))
        assertEquals(ScoringError.PlayerAlreadyOut(p("a1")), m.error(ball(BallEvent.out(DismissalKind.RUN_OUT, p("a1")))))
        assertEquals(ScoringError.PlayerAlreadyOut(p("a1")), m.error(MatchEvent.RetiredHurt(p("a1"))))

        val o = startedMatch(overs = 5, maxOversPerBowler = 1)
        o.dots(6)
        assertEquals(ScoringError.BowlerCannotBowlConsecutiveOvers(p("b1")), o.error(MatchEvent.NewBowler(p("b1"))))
        o.play(MatchEvent.NewBowler(p("b2")))
        o.dots(6)
        assertEquals(ScoringError.BowlerOverLimit(p("b1")), o.error(MatchEvent.NewBowler(p("b1"))))
        assertEquals(ScoringError.BowlerOverLimit(p("b1")), makeMatch(maxOversPerBowler = 0).error(MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("b1"))))
    }

    @Test
    fun invalidBallsKeepSwiftsMessages() {
        val cases = listOf(
            BallEvent(batRuns = -1) to "Runs can't be negative",
            BallEvent(extra = ExtraKind.BYE, extraRuns = -2) to "Runs can't be negative",
            BallEvent(extraRuns = 1) to "Extra runs need an extra kind",
            BallEvent(batRuns = 1, extra = ExtraKind.WIDE) to "A wide can't have runs off the bat",
            BallEvent(batRuns = 2, extra = ExtraKind.LEG_BYE) to "Byes and leg byes can't have runs off the bat",
            BallEvent(batRuns = 5, isBoundary = true) to "A boundary off the bat is 4 or 6",
            BallEvent(extra = ExtraKind.WIDE, wicket = Wicket(DismissalKind.CAUGHT, p("a1"))) to "Can't be caught off a wide",
            BallEvent(extra = ExtraKind.WIDE, wicket = Wicket(DismissalKind.BOWLED, p("a1"))) to "Can't be bowled off a wide",
            BallEvent(extra = ExtraKind.WIDE, wicket = Wicket(DismissalKind.LBW, p("a1"))) to "Can't be lbw off a wide",
            BallEvent(extra = ExtraKind.NO_BALL, wicket = Wicket(DismissalKind.BOWLED, p("a1"))) to "Can't be bowled off a noBall",
            BallEvent(extra = ExtraKind.NO_BALL, wicket = Wicket(DismissalKind.STUMPED, p("a1"))) to "Can't be stumped off a noBall",
            BallEvent(extra = ExtraKind.LEG_BYE, extraRuns = 1, wicket = Wicket(DismissalKind.LBW, p("a1"))) to "Can't be lbw off a legBye",
            BallEvent(batRuns = 2, wicket = Wicket(DismissalKind.CAUGHT, p("a1"))) to "No runs count when caught",
            BallEvent(extra = ExtraKind.WIDE, extraRuns = 1, wicket = Wicket(DismissalKind.STUMPED, p("a1"))) to "No runs count when stumped",
            BallEvent(wicket = Wicket(DismissalKind.BOWLED, p("a2"))) to "The non-striker can't be out bowled",
            BallEvent(wicket = Wicket(DismissalKind.CAUGHT, p("a2"))) to "The non-striker can't be out caught",
            BallEvent(batRuns = 4, isBoundary = true, wicket = Wicket(DismissalKind.RUN_OUT, p("a2"))) to "Can't be runOut off a boundary",
            BallEvent(batRuns = 1, wicket = Wicket(DismissalKind.RETIRED_OUT, p("a1"))) to "Retired out is recorded on its own, without runs or extras",
            BallEvent(wicket = Wicket(DismissalKind.RUN_OUT, p("a3"))) to "a3 isn't batting",
            BallEvent(batRuns = 1, wall = WallZone.ROOF) to "This match has no rule for the roof",
        )
        for ((b, message) in cases) {
            val m = startedMatch()
            assertEquals(ScoringError.InvalidBall(message), m.error(ball(b)), "$b")
            assertEquals(2, m.events.size)
        }
    }

    @Test
    fun matchOverAndCorruptLogs() {
        val m = startedMatch(overs = 1)
        m.dots(6)
        m.play(MatchEvent.StartInnings(titans, p("b1"), p("b2"), p("a1")), ball(BallEvent.runs(1)))
        assertEquals(Prompt.MATCH_OVER, m.s.prompt)
        for (e in listOf(ball(BallEvent.dot), MatchEvent.EndInnings, MatchEvent.SwapStrike, MatchEvent.NewBowler(p("a2")))) {
            assertEquals(ScoringError.MatchOver, m.error(e))
        }
        val bad = startedMatch().copy()
        bad.events = bad.events + MatchEvent.NewBatter(p("a3"))
        assertEquals(ScoringError.NotExpected(MatchEvent.NewBatter(p("a3"))), assertFailsWith<ScoringError> { bad.state() })
        val c = makeMatch()
        assertFailsWith<ScoringError> { Match.recording(c.config, c.teams, c.players, listOf(ball(BallEvent.dot))) }
    }

    @Test
    fun correctionRejectionMessages() {
        val names: (PlayerID) -> String = { "Name ${it.rawValue}" }
        assertEquals("Nothing changed.", CorrectionRejection.NoChange.message(names))
        assertEquals("Caught off a wide.", CorrectionRejection.InvalidBall("Caught off a wide").message(names))
        assertEquals(
            "Name x would bowl two overs in a row (over 3). Change the other over first, or pick someone else.",
            CorrectionRejection.ConsecutiveOvers(p("x"), 3).message(names),
        )
        assertEquals("Over 4 of innings 2 hasn't been bowled.", CorrectionRejection.OverNotBowled(2, 4).message(names))
        assertTrue(CorrectionRejection.InningsWouldEnd(1, CorrectionRejection.InningsEnd.ALL_OUT, "1.2").message(names).contains("all out at 1.2 overs"))
        assertEquals("invalidCorrection.newBatterNeeded", ScoringError.InvalidCorrection(CorrectionRejection.NewBatterNeeded).code)
    }
}
