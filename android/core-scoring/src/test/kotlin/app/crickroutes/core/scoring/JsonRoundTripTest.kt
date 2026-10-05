package app.crickroutes.core.scoring

import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Contract JSON, v0.1–v0.4 (Swift: CodableTests, plus the round-trip rules in the README). */
class JsonRoundTripTest {
    private fun json(e: MatchEvent) = ContractJson.canonical(ContractJson.encode(e))
    private fun event(text: String) = ContractJson.decodeEvent(ContractJson.parse(text))

    @Test
    fun ballUsesTypeDiscriminatorWithFlatFields() {
        assertEquals(
            """{"batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"type":"ball","wicket":null}""",
            json(MatchEvent.Ball(BallEvent.runs(1))),
        )
        assertEquals(
            """{"batRuns":0,"extra":null,"extraRuns":0,"isBoundary":false,"type":"ball","wicket":{"batter":"p1","fielder":"p9","kind":"caught"}}""",
            json(MatchEvent.Ball(BallEvent.out(DismissalKind.CAUGHT, p("p1"), p("p9")))),
        )
    }

    @Test
    fun playerEventsEncodeThePlayerAsAPlainString() {
        assertEquals("""{"player":"p7","type":"newBowler"}""", json(MatchEvent.NewBowler(p("p7"))))
        assertEquals("""{"player":"p3","type":"newBatter"}""", json(MatchEvent.NewBatter(p("p3"))))
        assertEquals("""{"player":"p3","type":"retiredHurt"}""", json(MatchEvent.RetiredHurt(p("p3"))))
        assertEquals("""{"type":"swapStrike"}""", json(MatchEvent.SwapStrike))
        assertEquals("""{"type":"endInnings"}""", json(MatchEvent.EndInnings))
        assertEquals("""{"decision":"bowl","type":"toss","winner":"t1"}""", json(MatchEvent.Toss(TeamID("t1"), TossDecision.BOWL)))
        assertEquals(
            """{"batting":"t1","bowler":"p7","nonStriker":"p2","striker":"p1","type":"startInnings"}""",
            json(MatchEvent.StartInnings(TeamID("t1"), p("p1"), p("p2"), p("p7"))),
        )
    }

    @Test
    fun everyEventRoundTrips() {
        val at = IsoDate.parse("2026-09-29T11:00:00Z")!!
        val events = listOf(
            MatchEvent.Toss(TeamID("t2"), TossDecision.BAT),
            MatchEvent.StartInnings(TeamID("t1"), p("a"), p("b"), p("c")),
            MatchEvent.Ball(BallEvent.dot), MatchEvent.Ball(BallEvent.four), MatchEvent.Ball(BallEvent.six),
            MatchEvent.Ball(BallEvent.wide(4)), MatchEvent.Ball(BallEvent.noBall(bat = 6, boundary = true)),
            MatchEvent.Ball(BallEvent.noBall(byes = 2)), MatchEvent.Ball(BallEvent.byes(3)), MatchEvent.Ball(BallEvent.legByes(1)),
            MatchEvent.Ball(BallEvent(batRuns = 1, wicket = Wicket(DismissalKind.RUN_OUT, p("b")))),
            MatchEvent.Ball(BallEvent.out(DismissalKind.STUMPED, p("a"), p("k"))),
            MatchEvent.Ball(BallEvent(batRuns = 4, isBoundary = true, shot = ShotPlacement(58, ShotDistance.BOUNDARY, StrokeType.DRIVE))),
            MatchEvent.Ball(BallEvent(batRuns = 1, wall = WallZone.SIDE_WALL)),
            MatchEvent.NewBatter(p("x")), MatchEvent.NewBowler(p("y")), MatchEvent.RetiredHurt(p("z")),
            MatchEvent.SwapStrike, MatchEvent.EndInnings,
            MatchEvent.CorrectionEvent(Correction(CorrectionEdit.BallEdit(12, BallEvent.four, p("a"), null, null), "acc-1", "Sam", at)),
            MatchEvent.CorrectionEvent(Correction(CorrectionEdit.OverBowler(1, listOf(6, 8), p("ravi")), null, null, at)),
            MatchEvent.CorrectionEvent(Correction(CorrectionEdit.SwapPlayers(p("batter3"), p("ravi")), null, null, at)),
        )
        for (e in events) {
            val text = json(e)
            assertEquals(e, event(text), text)
            assertEquals(text, json(event(text)))
        }
    }

    @Test
    fun ballDecodesWithOmittedDefaults() {
        assertEquals(MatchEvent.Ball(BallEvent.dot), event("""{"type":"ball"}"""))
        assertEquals(MatchEvent.Ball(BallEvent.four), event("""{"type":"ball","batRuns":4,"isBoundary":true}"""))
        assertEquals(MatchEvent.Ball(BallEvent.legByes(2)), event("""{"type":"ball","extra":"legBye","extraRuns":2}"""))
        assertEquals(
            MatchEvent.Ball(BallEvent.out(DismissalKind.BOWLED, p("p1"))),
            event("""{"type":"ball","wicket":{"kind":"bowled","batter":"p1"}}"""),
        )
    }

    @Test
    fun unknownValuesAreErrorsExceptStrokeTypeAndBattingHand() {
        for (bad in listOf(
            """{"type":"freeHit"}""", """{"batRuns":1}""", """{"type":"ball","extra":"penalty"}""",
            """{"type":"ball","wicket":{"kind":"handledBall","batter":"p1"}}""", """{"type":"ball","wall":"floor"}""",
            """{"type":"ball","shot":{"angleDeg":5,"distance":"far"}}""", """{"type":"toss","winner":"t1","decision":"field"}""",
            """{"type":"correction","edit":"rewind","by":null,"byName":null,"at":"2026-09-29T11:00:00Z"}""",
            """{"type":"ball","batRuns":"1"}""", """{"type":"ball","batRuns":1.5}""", """{"type":"newBatter","player":7}""",
        )) {
            assertFailsWith<ContractDecodingException>(bad) { event(bad) }
        }
        val shot = event("""{"type":"ball","batRuns":1,"shot":{"angleDeg":-182.5,"distance":"inner","type":"scoop"}}""")
        val placement = (shot as MatchEvent.Ball).ball.shot!!
        assertEquals(StrokeType.OTHER, placement.type)
        assertEquals(177, placement.angleDeg) // -182.5 rounds away from zero to -183, wraps to 177
        val player = ContractJson.decodePlayer(ContractJson.parse("""{"id":"p1","name":"A","battingHand":"AMBIDEXTROUS"}"""))
        assertEquals(BattingHand.UNKNOWN, player.battingHand)
        assertFailsWith<ContractDecodingException> { ContractJson.decodePlayer(ContractJson.parse("""{"id":"p1","name":"A","role":"captain"}""")) }
    }

    @Test
    fun configDateIsISO8601AndDefaultsApply() {
        val config = ContractJson.decodeConfig(
            ContractJson.parse("""{"id":"m","teamA":"t1","teamB":"t2","oversPerInnings":20,"playersPerSide":11,"date":"2026-09-29T10:00:00Z"}"""),
        )
        assertEquals(6, config.ballsPerOver)
        assertEquals(1, config.wideRuns)
        assertEquals(1, config.noBallRuns)
        assertNull(config.maxOversPerBowler)
        assertNull(config.venue)
        assertEquals(IsoDate.ofEpochSeconds(1_790_676_000), config.date)
        assertTrue(ContractJson.canonical(ContractJson.encode(config)).contains(""""date":"2026-09-29T10:00:00Z""""))
        // Fractions are read, but written back to the whole second (as Swift does).
        val frac = ContractJson.decodeConfig(
            ContractJson.parse("""{"id":"m","teamA":"t1","teamB":"t2","oversPerInnings":5,"playersPerSide":6,"date":"2026-09-29T10:00:00.250Z"}"""),
        )
        assertEquals(IsoDate(1_790_676_000, 250_000_000), frac.date)
        assertEquals("2026-09-29T10:00:00Z", frac.date.format())
        assertEquals(IsoDate.ofEpochSeconds(1_790_676_000), IsoDate.parse("2026-09-29T15:30:00+05:30"))
        assertNull(IsoDate.parse("2026-02-30T10:00:00Z"))
        assertNull(IsoDate.parse("2026-09-29 10:00:00Z"))
        assertEquals("1969-12-31T23:59:59Z", IsoDate.ofEpochSeconds(-1).format())
        assertEquals("2000-02-29T00:00:00Z", IsoDate.parse("2000-02-29T00:00:00Z")!!.format())
    }

    @Test
    fun playerUsesContractBattingHandAndOmitsAbsentFields() {
        val pl = ScoringPlayer(p("p1"), "Asha", PlayerRole.ALL_ROUNDER, BattingHand.LEFT, BowlingStyle.SPIN)
        assertEquals(
            """{"battingHand":"LEFT","bowlingStyle":"spin","id":"p1","name":"Asha","role":"allRounder"}""",
            ContractJson.canonical(ContractJson.encode(pl)),
        )
        assertEquals("""{"id":"p2","name":"Batter 2"}""", ContractJson.canonical(ContractJson.encode(ScoringPlayer(p("p2"), "Batter 2"))))
    }

    /** One file per contract version: each decodes and re-encodes to exactly the same canonical JSON. */
    @Test
    fun everyContractVersionRoundTrips() {
        val base = """"id":"m","teamA":"t1","teamB":"t2","oversPerInnings":2,"ballsPerOver":6,"playersPerSide":3,"maxOversPerBowler":null,"wideRuns":1,"noBallRuns":1,"date":"2026-09-29T10:00:00Z","venue":null"""
        val teams = """[{"id":"t1","name":"A","shortName":"A","colorHex":"#000000","playerIDs":["a1","a2","a3"]},{"id":"t2","name":"B","shortName":"B","colorHex":"#FFFFFF","playerIDs":["b1","b2","b3"]}]"""
        val players = """[{"id":"a1","name":"A1","role":"batter","battingHand":"RIGHT","bowlingStyle":null},{"id":"b1","name":"B1"}]"""
        val start = """{"type":"toss","winner":"t1","decision":"bat"},{"type":"startInnings","batting":"t1","striker":"a1","nonStriker":"a2","bowler":"b1"}"""
        val v01 = """{"config":{$base},"teams":$teams,"players":[{"id":"a1","name":"A1"}],"events":[$start,{"type":"ball","batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null}]}"""
        val v02 = """{"config":{$base,"ownerAccountID":"acc-1","scorerAccountIDs":["acc-1","acc-2"]},"teams":$teams,"players":[{"id":"a1","name":"A1","role":"batter","battingHand":"RIGHT"}],"events":[$start,{"type":"ball","batRuns":4,"extra":null,"extraRuns":0,"isBoundary":true,"wicket":null,"shot":{"angleDeg":58,"distance":"boundary","type":"drive"}},{"type":"ball","batRuns":2,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null,"shot":{"angleDeg":-30,"distance":"inner","type":null}}]}"""
        val v03 = """{"config":{$base},"teams":$teams,"players":[],"events":[$start,{"type":"ball","batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null},{"type":"correction","edit":"ball","target":2,"ball":{"batRuns":3,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null},"striker":null,"bowler":null,"newBatter":null,"by":"acc-1","byName":"Sam","at":"2026-09-29T11:00:00Z"}]}"""
        val v04 = """{"config":{$base,"format":"box","houseRules":{"lastManStanding":true,"sideWall":{"runs":1,"out":false},"backWall":null,"roof":{"runs":0,"out":true},"rebowlNoBalls":false,"freeHit":true,"retireAt":10,"retiredCanReturn":true}},"teams":$teams,"players":[],"events":[$start,{"type":"ball","batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null,"wall":"sideWall"}]}"""
        for ((version, text) in listOf("v0.1" to v01, "v0.2" to v02, "v0.3" to v03, "v0.4" to v04)) {
            val element = ContractJson.parse(text)
            val match = ContractJson.decodeMatch(element)
            assertEquals(ContractJson.canonical(element), ContractJson.encodeMatchString(match), version)
            match.state() // and it replays
        }
        // Players: `bowlingStyle: null` decodes and is then omitted (Swift's synthesized Codable).
        val withNull = ContractJson.decodeMatch(
            ContractJson.parse("""{"config":{$base},"teams":$teams,"players":$players,"events":[]}"""),
        )
        assertEquals(null, withNull.players[0].bowlingStyle)
    }

    @Test
    fun everyGoldenMatchFileRoundTripsCanonically() {
        val files = File(contractDir, "scoring/fixtures").listFiles { f -> f.name.endsWith(".json") }!!
        for (file in files) {
            val match = (ContractJson.parse(file.readText()) as kotlinx.serialization.json.JsonObject)["match"]!!
            assertEquals(ContractJson.canonical(match), ContractJson.encodeMatchString(ContractJson.decodeMatch(match)), file.name)
        }
    }

    @Test
    fun matchRoundTripsWithState() {
        val m = makeMatch()
        m.play(
            MatchEvent.Toss(titans, TossDecision.BOWL), MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("b1")),
            MatchEvent.Ball(BallEvent.four), MatchEvent.Ball(BallEvent.wide(1)),
        )
        val back = ContractJson.decodeMatch(ContractJson.encodeMatchString(m))
        assertEquals(m.events, back.events)
        assertEquals(m.config, back.config)
        assertEquals(m.teams, back.teams)
        assertEquals(m.players, back.players)
        assertEquals(m.state(), back.state())
    }
}
