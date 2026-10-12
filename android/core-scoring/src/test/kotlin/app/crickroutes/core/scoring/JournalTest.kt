package app.crickroutes.core.scoring

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Cycle 1 #5: the crash-safe match journal (Swift: JournalTests, JournalFuzzTests). */
class JournalTest {
    /** Writes the journal the way the app does: one line per save. */
    private class Writer {
        var data = ByteArray(0)
        var last: Match? = null

        fun save(match: Match) {
            data += MatchJournal.line(MatchJournal.entry(last, match), match.events.size)
            last = match.copy()
        }
    }

    private fun json(m: Match?) = m?.let { MatchJournal.encode(it) }

    @Test
    fun savesBecomeTheSmallestLines() {
        val m = startedMatch()
        assertEquals(MatchJournal.Entry.Snapshot(m), MatchJournal.entry(null, m))
        val before = m.copy()
        m.balls(BallEvent.four)
        assertEquals(MatchJournal.Entry.Append(MatchEvent.Ball(BallEvent.four)), MatchJournal.entry(before, m))
        assertEquals(MatchJournal.Entry.Undo, MatchJournal.entry(m, before))
        val placed = m.copy()
        placed.replaceEvent(m.events.size - 1, MatchEvent.Ball(BallEvent(batRuns = 4, isBoundary = true, shot = ShotPlacement(10, ShotDistance.OUTER, StrokeType.DRIVE))))
        assertEquals(MatchJournal.Entry.Snapshot(placed), MatchJournal.entry(m, placed))
        val added = m.copy(players = m.players + ScoringPlayer(p("x1"), "New"))
        assertEquals(MatchJournal.Entry.Snapshot(added), MatchJournal.entry(m, added))
        assertEquals("""{"n":3,"op":"undo","v":1}""" + "\n", MatchJournal.line(MatchJournal.Entry.Undo, 3).decodeToString())
    }

    @Test
    fun replaysBallsUndosAndCorrections() {
        val w = Writer()
        val m = startedMatch()
        w.save(m)
        m.balls(BallEvent.four); w.save(m)
        m.balls(BallEvent.runs(1)); w.save(m)
        m.undo(); w.save(m)
        m.balls(BallEvent.dot); w.save(m)
        m.correct(CorrectionEdit.BallEdit(2, BallEvent.six), "acc", "Asha", IsoDate.ofEpochSeconds(1_790_000_123))
        w.save(m)
        val r = MatchJournal.recover(w.data)
        assertTrue(r.isClean && !r.droppedTornTail && r.lines == 6)
        assertEquals(json(m), json(r.match))
        assertEquals(m.state(), r.match!!.state())
        assertEquals(1, r.match!!.corrections.size)
    }

    @Test
    fun aTornLastLineIsDroppedAndADamagedLineStopsReplay() {
        val w = Writer()
        val m = startedMatch()
        w.save(m)
        m.balls(BallEvent.four); w.save(m)
        val good = m.copy()
        m.balls(BallEvent.six); w.save(m)
        val lastLine = MatchJournal.line(MatchJournal.Entry.Append(MatchEvent.Ball(BallEvent.six)), m.events.size)
        val base = w.data.copyOfRange(0, w.data.size - lastLine.size)
        for (cut in 1 until lastLine.size - 1) {
            val r = MatchJournal.recover(base + lastLine.copyOfRange(0, cut))
            assertTrue(r.droppedTornTail && r.isClean, "cut $cut")
            assertEquals(json(good), json(r.match), "cut $cut")
        }
        val r = MatchJournal.recover(base + lastLine.copyOfRange(0, lastLine.size - 1))
        assertTrue(json(r.match) == json(m) && !r.droppedTornTail)

        var data = base + """{"v":1,"n":99,"op":"append","event":{"type":"ball"}}""".encodeToByteArray() + "\n".encodeToByteArray()
        data += lastLine
        val d = MatchJournal.recover(data)
        assertEquals(3, d.damagedLine)
        assertEquals(json(good), json(d.match))
        assertNull(MatchJournal.recover("not json\n".encodeToByteArray()).match)
        assertNull(MatchJournal.recover(ByteArray(0)).match)
        assertNull(MatchJournal.recover(MatchJournal.line(MatchJournal.Entry.Append(MatchEvent.Ball(BallEvent.dot)), 1)).match)
    }

    /** The replay fuzzer with a journal written after every step, cut at random "crash" points. */
    @Test
    fun recoveryEqualsTheLiveMatchAtEveryCrashPoint() {
        val count = maxOf(1, ReplayFuzzTest.matchCount / 4)
        var crashes = 0
        var torn = 0
        for (n in 0 until count) {
            val seed = ReplayFuzzTest.baseSeed + 0x00C0FFEEL + n
            val fuzz = Fuzzer(seed)
            val crashRNG = SeededRNG(seed xor 0xDEADBEEFL)
            var journal = ByteArray(0)
            var saved: Match? = null
            val lineEnds = mutableListOf<Pair<Int, String>>()
            fuzz.onStep = { match ->
                val text = MatchJournal.encode(match)
                if (saved == null || MatchJournal.encode(saved!!) != text) {
                    journal += MatchJournal.line(MatchJournal.entry(saved, match), match.events.size)
                    saved = match.copy()
                    lineEnds.add(journal.size to text)
                }
            }
            fuzz.run(Tally())
            repeat(8) {
                if (journal.isEmpty()) return@repeat
                val cut = crashRNG.int(1, journal.size)
                val r = MatchJournal.recover(journal.copyOfRange(0, cut))
                val expected = lineEnds.lastOrNull { it.first <= cut }
                if (expected == null) {
                    assertNull(r.match, "seed $seed cut $cut")
                    return@repeat
                }
                val atBoundary = lineEnds.any { it.first == cut || it.first == cut + 1 }
                if (!atBoundary) {
                    torn += 1
                    assertTrue(r.droppedTornTail, "seed $seed cut $cut")
                }
                assertTrue(r.isClean, "seed $seed cut $cut")
                val got = json(r.match)
                val next = lineEnds.firstOrNull { it.first == cut + 1 }
                assertTrue(got == expected.second || got == next?.second, "seed $seed cut $cut: recovered match differs")
                r.match?.state()
                crashes += 1
            }
            val full = MatchJournal.recover(journal)
            assertEquals(MatchJournal.encode(fuzz.match), json(full.match), "seed $seed: full journal")
            assertEquals(fuzz.match.state(), full.match!!.state())
        }
        println("[journal fuzz] $count matches, $crashes crash points, $torn torn lines")
        assertTrue(crashes > count * 4 && torn > 0)
    }
}
