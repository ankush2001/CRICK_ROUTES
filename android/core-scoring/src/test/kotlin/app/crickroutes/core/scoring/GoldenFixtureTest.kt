package app.crickroutes.core.scoring

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import org.junit.jupiter.api.DynamicTest
import org.junit.jupiter.api.TestFactory
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.fail

/**
 * The shared golden matches (contract/scoring/fixtures), read in place. Same projection and
 * matching rules as Swift's `GoldenFixtureTests` (contract/scoring/README.md, "Matching rules").
 */
class GoldenFixtureTest {
    private val fixturesDir = File(contractDir, "scoring/fixtures")
    private fun fixtureFiles() = fixturesDir.listFiles { f -> f.name.endsWith(".json") }!!.sortedBy { it.name }

    @Test
    fun fixturesCoverEverySpecScenario() {
        val required = listOf(
            "limited-overs-innings-pair", "wides-and-no-balls", "byes-and-leg-byes", "run-out-non-striker",
            "caught-strike-change", "maiden-overs", "all-out", "target-reached-mid-over", "tie",
            "consecutive-overs-blocked", "undo",
            "correction-ball-edit", "correction-dismissal", "correction-over-bowler-and-swap",
            "box-cricket", "gully-cricket",
        )
        val names = fixtureFiles().map { it.name.removeSuffix(".json") }.toSet()
        assertTrue(names.containsAll(required), "missing: ${required - names}")
        assertEquals(16, names.size, "the contract has a new fixture: add it to this list")
    }

    @TestFactory
    fun goldenFixtures(): List<DynamicTest> = fixtureFiles().map { file ->
        DynamicTest.dynamicTest(file.name.removeSuffix(".json")) { runFixture(file) }
    }

    private fun runFixture(file: File) {
        val name = file.name
        val root = ContractJson.parse(file.readText()) as JsonObject
        assertTrue((root["description"] as JsonPrimitive).content.isNotEmpty())
        val matchJson = root["match"]!!
        val match = ContractJson.decodeMatch(matchJson)

        (root["then"] as? JsonArray)?.forEachIndexed { n, stepJson ->
            val step = stepJson as JsonObject
            when (val op = (step["op"] as JsonPrimitive).content) {
                "undo" -> match.undo()
                "record" -> {
                    val event = ContractJson.decodeEvent(step["event"] ?: fail("$name then[$n]: record needs an event"))
                    val code = (step["expectError"] as? JsonPrimitive)?.content
                    if (code != null) {
                        val before = match.events
                        try {
                            match.record(event)
                            fail("$name then[$n]: expected $code, but $event was accepted")
                        } catch (e: ScoringError) {
                            assertEquals(code, e.code, "$name then[$n]")
                        }
                        assertEquals(before, match.events, "$name then[$n]: a rejected event changed the log")
                    } else {
                        match.record(event)
                    }
                }
                else -> fail("$name then[$n]: unknown op $op")
            }
        }

        val actual = project(match.state(), match.teams)
        val problems = mismatches(root["expected"]!!, actual)
        assertTrue(problems.isEmpty(), "$name:\n${problems.joinToString("\n")}")

        // Events (and the whole match) re-encode to exactly the canonical JSON in the file.
        val original = ContractJson.decodeMatch(matchJson)
        val events = (matchJson as JsonObject)["events"]!!
        assertEquals(ContractJson.canonical(events), ContractJson.canonical(JsonArray(original.events.map { ContractJson.encode(it) })))
        assertEquals(ContractJson.canonical(matchJson), ContractJson.canonical(ContractJson.encode(original)), "$name: match round trip")
    }

    @Test
    fun matcherReportsDifferences() {
        val actual = obj("runs" to num(5), "batting" to JsonArray(listOf(obj("player" to JsonPrimitive("a"), "runs" to num(3)))))
        assertTrue(mismatches(obj("runs" to num(5)), actual).isEmpty())
        assertEquals(1, mismatches(obj("runs" to num(6)), actual).size)
        assertEquals(listOf("expected.wickets: not a known key"), mismatches(obj("wickets" to num(0)), actual))
        assertEquals(1, mismatches(obj("batting" to JsonArray(listOf(obj("player" to JsonPrimitive("b"))))), actual).size)
        assertTrue(mismatches(obj("batting" to JsonArray(listOf(obj("player" to JsonPrimitive("a"), "runs" to num(3))))), actual).isEmpty())
        assertTrue(mismatches(obj("runs" to JsonPrimitive(5.004)), actual).isEmpty())
        assertEquals(1, mismatches(obj("target" to JsonNull), obj("target" to num(3))).size)
    }

    companion object {
        private fun obj(vararg pairs: Pair<String, JsonElement>) = JsonObject(linkedMapOf(*pairs))
        private fun num(n: Int?): JsonElement = n?.let { JsonPrimitive(it.toDouble()) } ?: JsonNull
        private fun num(d: Double?): JsonElement = d?.let { JsonPrimitive(it) } ?: JsonNull
        private fun id(p: PlayerID?): JsonElement = p?.let { JsonPrimitive(it.rawValue) } ?: JsonNull
        private fun bool(b: Boolean) = JsonPrimitive(b)

        /** The engine's state in the fixture vocabulary (fixture.schema.json). */
        fun project(s: MatchState, teams: List<ScoringTeam>): JsonObject = obj(
            "prompt" to (s.prompt?.let { JsonPrimitive(it.raw) } ?: JsonNull),
            "result" to (s.result?.let { JsonPrimitive(it.text(teams)) } ?: JsonNull),
            "striker" to id(s.striker), "nonStriker" to id(s.nonStriker), "bowler" to id(s.bowler),
            "yetToBat" to JsonArray(s.yetToBat.map { id(it) }),
            "eligibleBowlers" to JsonArray(s.eligibleBowlers.map { id(it) }),
            "isFreeHit" to bool(s.isFreeHit), "lastManStanding" to bool(s.lastManStanding),
            "innings" to JsonArray(s.innings.map { project(it) }),
        )

        private fun project(i: InningsState): JsonObject = obj(
            "battingTeam" to JsonPrimitive(i.battingTeam.rawValue), "bowlingTeam" to JsonPrimitive(i.bowlingTeam.rawValue),
            "runs" to num(i.runs), "wickets" to num(i.wickets), "legalBalls" to num(i.legalBalls),
            "oversText" to JsonPrimitive(i.oversText), "isComplete" to bool(i.isComplete), "target" to num(i.target),
            "runRate" to num(i.runRate), "requiredRunRate" to num(i.requiredRunRate), "runsNeeded" to num(i.runsNeeded),
            "extras" to obj(
                "wides" to num(i.extras.wides), "noBalls" to num(i.extras.noBalls), "byes" to num(i.extras.byes),
                "legByes" to num(i.extras.legByes), "total" to num(i.extras.total),
            ),
            "battingOrder" to JsonArray(i.batting.map { id(it.player) }),
            "bowlingOrder" to JsonArray(i.bowling.map { id(it.player) }),
            "batting" to JsonArray(
                i.batting.map { b ->
                    obj(
                        "player" to id(b.player), "runs" to num(b.runs), "balls" to num(b.balls), "fours" to num(b.fours),
                        "sixes" to num(b.sixes), "out" to bool(b.isOut),
                        "dismissal" to (b.dismissal?.let { JsonPrimitive(it.kind.raw) } ?: JsonNull),
                        "fielder" to id(b.dismissal?.fielder), "dismissedBy" to id(b.dismissedBy), "retiredHurt" to bool(b.retiredHurt),
                        "strikeRate" to num(b.strikeRate), "retiredAtCap" to bool(b.retiredAtCap),
                    )
                },
            ),
            "bowling" to JsonArray(
                i.bowling.map { b ->
                    obj(
                        "player" to id(b.player), "oversText" to JsonPrimitive(b.oversText), "legalBalls" to num(b.legalBalls),
                        "maidens" to num(b.maidens), "runs" to num(b.runsConceded), "wickets" to num(b.wickets),
                        "wides" to num(b.wides), "noBalls" to num(b.noBalls), "economy" to num(b.economy),
                    )
                },
            ),
            "fallOfWickets" to JsonArray(
                i.fallOfWickets.map { f ->
                    obj(
                        "wicketNumber" to num(f.wicketNumber), "runs" to num(f.runs), "ballsIntoInnings" to num(f.ballsIntoInnings),
                        "batter" to id(f.batter),
                    )
                },
            ),
            "overs" to JsonArray(
                i.overs.map { o ->
                    obj(
                        "number" to num(o.number), "bowler" to id(o.bowler), "runs" to num(o.runs), "wickets" to num(o.wickets),
                        "isComplete" to bool(o.isComplete), "legalBalls" to num(o.legalBalls),
                    )
                },
            ),
        )

        private fun isNumber(e: JsonElement) = e is JsonPrimitive && e !is JsonNull && !e.isString && e.doubleOrNull != null &&
            e.content != "true" && e.content != "false"

        /**
         * Every key in [expected] must match [actual]: objects are subsets, `batting`/`bowling`
         * rows are matched by `player`, other arrays element by element, numbers within 0.01.
         */
        fun mismatches(expected: JsonElement, actual: JsonElement, path: String = "expected"): List<String> = when {
            expected is JsonObject && actual is JsonObject -> expected.keys.sorted().flatMap { k ->
                val av = actual[k] ?: return@flatMap listOf("$path.$k: not a known key")
                mismatches(expected[k]!!, av, "$path.$k")
            }
            expected is JsonArray && actual is JsonArray && (path.endsWith(".batting") || path.endsWith(".bowling")) ->
                expected.withIndex().flatMap { (n, row) ->
                    val player = (row as? JsonObject)?.get("player") ?: return@flatMap listOf("$path[$n]: needs a player")
                    val match = actual.firstOrNull { (it as? JsonObject)?.get("player") == player }
                        ?: return@flatMap listOf("$path[$player]: no such row")
                    mismatches(row, match, "$path[$player]")
                }
            expected is JsonArray && actual is JsonArray ->
                if (expected.size != actual.size) {
                    listOf("$path: expected ${expected.size} items, got ${actual.size}: $actual")
                } else {
                    expected.zip(actual).withIndex().flatMap { (n, pair) -> mismatches(pair.first, pair.second, "$path[$n]") }
                }
            isNumber(expected) && isNumber(actual) -> {
                val e = (expected as JsonPrimitive).doubleOrNull!!
                val a = (actual as JsonPrimitive).doubleOrNull!!
                if (kotlin.math.abs(e - a) <= 0.01) emptyList() else listOf("$path: expected $expected, got $actual")
            }
            else -> if (expected == actual) emptyList() else listOf("$path: expected $expected, got $actual")
        }
    }
}
