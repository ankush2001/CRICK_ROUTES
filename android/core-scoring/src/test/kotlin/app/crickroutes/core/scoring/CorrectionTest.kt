package app.crickroutes.core.scoring

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Swift: CorrectionTests (ball log, change log, permissions) and ShotTests (placements). */
class CorrectionTest {
    /** Index in `events` of the n-th ball event (0-based). */
    private fun Match.ballIndex(n: Int) = events.withIndex().filter { it.value is MatchEvent.Ball }[n].index

    @Test
    fun deliveriesShowWhoFacedAndWhatWasEdited() {
        val m = startedMatch()
        m.balls(BallEvent.runs(1), BallEvent.wide(), BallEvent.dot)
        m.correct(CorrectionEdit.BallEdit(m.ballIndex(2), BallEvent.runs(2)), at = IsoDate.ofEpochSeconds(1_790_000_000))
        val d = m.deliveries()
        assertEquals(listOf("0.1", "0.2", "0.2"), d.map { it.label })
        assertEquals(listOf(p("a1"), p("a2"), p("a2")), d.map { it.striker })
        assertEquals(listOf(false, false, true), d.map { it.isEdited })
        assertTrue(d.all { it.bowler == p("b1") })
        assertEquals(BallEvent.runs(2), m.delivery(m.ballIndex(2))?.ball)
    }

    @Test
    fun theChangeLogSaysWhoChangedWhatFromWhatToWhat() {
        val m = startedMatch(overs = 3)
        m.balls(BallEvent.runs(1), BallEvent.dot, BallEvent.dot, BallEvent.dot, BallEvent.dot, BallEvent.dot)
        m.play(MatchEvent.NewBowler(p("b2")))
        m.play(MatchEvent.Ball(BallEvent.out(DismissalKind.CAUGHT, p("a1"), p("b3"))), MatchEvent.NewBatter(p("a3")))
        val time = IsoDate.ofEpochSeconds(1_790_000_000)
        m.correct(CorrectionEdit.BallEdit(m.ballIndex(0), BallEvent.four), "acc1", "Ankush", time)
        m.correct(CorrectionEdit.OverBowler(1, listOf(1), p("b4")), at = time)
        m.correct(CorrectionEdit.BallEdit(m.ballIndex(6), BallEvent.dot), at = time)
        val log = m.changeLog()
        assertEquals(3, log.size)
        assertEquals("Ball 0.1 edited", log[0].title)
        assertEquals("Ankush", log[0].correction.byName)
        assertEquals(time, log[0].correction.at)
        assertTrue(ChangeLogEntry.Change("Ball", "1 run", "four") in log[0].changes)
        assertTrue(ChangeLogEntry.Change("Score", "STR 1-1", "STR 4-1") in log[0].changes)
        assertEquals("Bowler changed for over 1", log[1].title)
        assertEquals(listOf(ChangeLogEntry.Change("Bowler", "Player b1", "Player b4")), log[1].changes)
        assertTrue(ChangeLogEntry.Change("Dismissal", "Player a1 caught (Player b3)", "Not out") in log[2].changes)
        assertTrue(ChangeLogEntry.Change("Score", "STR 4-1", "STR 4-0") in log[2].changes)
        assertEquals(listOf(1), m.overs(p("b4"), 1))
        assertEquals("overs 6–8", Match.oversPhrase(listOf(8, 6, 7)))
        assertEquals("overs 2, 4 and 7", Match.oversPhrase(listOf(7, 2, 4)))
        assertEquals("overs 6 and 8", Match.oversPhrase(listOf(6, 8)))
    }

    @Test
    fun onlyTheOwnerOrScorersCanEdit() {
        val config = makeMatch().config
        assertTrue(config.canEdit("anyone"))
        val roles = config.copy(ownerAccountID = "owner", scorerAccountIDs = listOf("scorer"))
        assertTrue(roles.canEdit("owner") && roles.canEdit("scorer") && roles.canEdit(null))
        assertFalse(roles.canEdit("viewer"))
    }

    @Test
    fun shotsAreAnnotationsThatFollowCorrections() {
        val m = startedMatch()
        m.balls(BallEvent.four, BallEvent.wide(), BallEvent.runs(1))
        val drive = ShotPlacement(58, ShotDistance.BOUNDARY, StrokeType.DRIVE)
        val before = m.state()
        assertTrue(m.setShot(drive, m.ballIndex(0)))
        assertFalse(m.setShot(drive, m.ballIndex(1)), "a wide can't be placed")
        assertEquals(before.innings.last().batting, m.inn.batting, "a placement never changes the score")
        m.correct(CorrectionEdit.BallEdit(m.ballIndex(2), BallEvent.runs(3)), at = IsoDate.ofEpochSeconds(1_790_000_000))
        val glance = ShotPlacement(-150, ShotDistance.INNER)
        assertTrue(m.setShot(glance, m.ballIndex(2)))
        val placed = m.placedShots()
        assertEquals(listOf(drive, glance), placed.map { it.shot })
        assertEquals(listOf(p("a1"), p("a1")), placed.map { it.batter })
        val zones = ShotZones(placed)
        assertEquals(listOf(ShotRegion.COVER, ShotRegion.FINE_LEG), zones.ranked.map { it.region })
        assertEquals(7, zones.totalRuns)
        assertEquals(ShotRegion.THIRD_MAN, ShotRegion.of(180))
        assertEquals(ShotRegion.STRAIGHT, ShotRegion.of(-15))
        assertEquals(-58.0, drive.viewAngle(BattingHand.LEFT))
    }
}
