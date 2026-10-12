package app.crickroutes.core.scoring

import java.io.File

/** Repo-root `contract/` directory (passed in by Gradle; found by walking up otherwise). */
val contractDir: File by lazy {
    System.getProperty("crickroutes.contractDir")?.let { return@lazy File(it) }
    var dir: File? = File("").absoluteFile
    while (dir != null && !File(dir, "contract/scoring").isDirectory) dir = dir.parentFile
    File(requireNotNull(dir) { "contract/scoring not found" }, "contract")
}

val strikers = TeamID("t1")
val titans = TeamID("t2")

fun p(id: String) = PlayerID(id)

/** Strikers `a1…aN` v Titans `b1…bN` (Swift: `makeMatch` in CRScoringTests/Support.swift). */
fun makeMatch(overs: Int = 2, players: Int = 5, maxOversPerBowler: Int? = null, ballsPerOver: Int = 6): Match {
    val a = (1..players).map { PlayerID("a$it") }
    val b = (1..players).map { PlayerID("b$it") }
    val config = MatchConfig(
        id = "m1", teamA = strikers, teamB = titans, oversPerInnings = overs, ballsPerOver = ballsPerOver,
        playersPerSide = players, maxOversPerBowler = maxOversPerBowler,
        date = IsoDate.ofEpochSeconds(1_790_000_000), venue = "Test Ground",
    )
    return Match(
        config,
        listOf(
            ScoringTeam(strikers, "Strikers", "STR", "#FF5500", a),
            ScoringTeam(titans, "Titans", "TIT", "#0055FF", b),
        ),
        (a + b).map { ScoringPlayer(it, "Player ${it.rawValue}") },
    )
}

/** Strikers batting, a1 on strike, a2 at the other end, b1 bowling. */
fun startedMatch(overs: Int = 2, players: Int = 5, maxOversPerBowler: Int? = null): Match {
    val m = makeMatch(overs, players, maxOversPerBowler)
    m.play(MatchEvent.Toss(strikers, TossDecision.BAT), MatchEvent.StartInnings(strikers, p("a1"), p("a2"), p("b1")))
    return m
}

fun Match.play(vararg events: MatchEvent) = events.forEach { record(it) }
fun Match.balls(vararg balls: BallEvent) = balls.forEach { record(MatchEvent.Ball(it)) }
fun Match.dots(n: Int) = repeat(n) { record(MatchEvent.Ball(BallEvent.dot)) }

/** Records [event] and returns the error it throws (null if it was accepted). */
fun Match.error(event: MatchEvent): ScoringError? = try {
    record(event)
    null
} catch (e: ScoringError) {
    e
}

val Match.s: MatchState get() = state()
val Match.inn: InningsState get() = state().innings.last()

fun approx(a: Double?, b: Double, tolerance: Double = 0.005): Boolean = a != null && kotlin.math.abs(a - b) <= tolerance
