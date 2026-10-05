package app.crickroutes.core.scoring

// Career stats (docs/SCORING.md §6). Swift: CRScoring/CareerStats.swift and StatsCache.swift.

public data class BattingCareer(
    /** Matches where the player was in either team's squad. */
    val matches: Int = 0,
    /** Innings in which the player came to the crease. */
    val innings: Int = 0,
    /** Innings not dismissed (retired hurt counts as not out). */
    val notOuts: Int = 0,
    val runs: Int = 0,
    val balls: Int = 0,
    val highest: Int = 0,
    /** The highest score was not out (preferred when an out and a not-out innings tie). */
    val highestNotOut: Boolean = false,
    val fours: Int = 0,
    val sixes: Int = 0,
    val fifties: Int = 0,
    val hundreds: Int = 0,
    val ducks: Int = 0,
) {
    val dismissals: Int get() = innings - notOuts

    /** Runs per dismissal; null with no dismissals (shown as "—"). */
    val average: Double? get() = if (dismissals > 0) runs.toDouble() / dismissals else null

    /** Runs per 100 balls; null with no balls faced. */
    val strikeRate: Double? get() = if (balls > 0) runs.toDouble() * 100 / balls else null
}

public data class BowlingCareer(
    /** Innings in which the player bowled at least one delivery. */
    val innings: Int = 0,
    val legalBalls: Int = 0,
    val runsConceded: Int = 0,
    val wickets: Int = 0,
    val maidens: Int = 0,
    val fiveWicketHauls: Int = 0,
    /** Best figures in one innings: most wickets, then fewest runs. null if never bowled. */
    val bestWickets: Int? = null,
    val bestRuns: Int? = null,
    /** Overs bowled as a decimal, per match `ballsPerOver`. */
    val oversBowled: Double = 0.0,
) {
    /** Best figures as (wickets, runs), e.g. (3, 12) for "3/12". */
    val best: Pair<Int, Int>?
        get() {
            val w = bestWickets ?: return null
            val r = bestRuns ?: return null
            return w to r
        }

    val average: Double? get() = if (wickets > 0) runsConceded.toDouble() / wickets else null
    val economy: Double? get() = if (legalBalls > 0 && oversBowled > 0) runsConceded / oversBowled else null
    val strikeRate: Double? get() = if (wickets > 0) legalBalls.toDouble() / wickets else null
}

public enum class LeaderboardMetric(override val raw: String) : RawEnum {
    RUNS("runs"), WICKETS("wickets"), BATTING_AVERAGE("battingAverage"), STRIKE_RATE("strikeRate"), ECONOMY("economy");

    /** Economy ranks low-to-high; everything else high-to-low. */
    public val higherIsBetter: Boolean get() = this != ECONOMY
}

public object CareerStats {
    /** Leaderboard minimum sample for batting average and batting strike rate. */
    public const val MINIMUM_INNINGS: Int = 3

    /** Leaderboard minimum sample for economy. */
    public const val MINIMUM_LEGAL_BALLS: Int = 30

    internal data class Replayed(val match: Match, val state: MatchState)

    public fun batting(player: PlayerID, matches: List<Match>, filter: StatsFormatFilter = StatsFormatFilter.ALL): BattingCareer =
        batting(player, replay(filter.apply(matches)))

    public fun bowling(player: PlayerID, matches: List<Match>, filter: StatsFormatFilter = StatsFormatFilter.ALL): BowlingCareer =
        bowling(player, replay(filter.apply(matches)))

    /** Players ranked by [metric], best first, at most [limit]. Below the minimum sample: left out. */
    public fun leaderboard(
        metric: LeaderboardMetric,
        players: List<ScoringPlayer>,
        matches: List<Match>,
        limit: Int,
        filter: StatsFormatFilter = StatsFormatFilter.ALL,
    ): List<Pair<PlayerID, Double>> {
        val replayed = replay(filter.apply(matches))
        return leaderboard(metric, players, limit, { batting(it, replayed) }, { bowling(it, replayed) })
    }

    internal fun leaderboard(
        metric: LeaderboardMetric,
        players: List<ScoringPlayer>,
        limit: Int,
        batting: (PlayerID) -> BattingCareer,
        bowling: (PlayerID) -> BowlingCareer,
    ): List<Pair<PlayerID, Double>> {
        data class Row(val index: Int, val id: PlayerID, val value: Double)
        val rows = mutableListOf<Row>()
        for ((index, player) in players.withIndex()) {
            val value: Double? = when (metric) {
                LeaderboardMetric.RUNS -> batting(player.id).let { if (it.innings > 0) it.runs.toDouble() else null }
                LeaderboardMetric.BATTING_AVERAGE -> batting(player.id).let { if (it.innings >= MINIMUM_INNINGS) it.average else null }
                LeaderboardMetric.STRIKE_RATE -> batting(player.id).let { if (it.innings >= MINIMUM_INNINGS) it.strikeRate else null }
                LeaderboardMetric.WICKETS -> bowling(player.id).let { if (it.innings > 0) it.wickets.toDouble() else null }
                LeaderboardMetric.ECONOMY -> bowling(player.id).let { if (it.legalBalls >= MINIMUM_LEGAL_BALLS) it.economy else null }
            }
            if (value != null) rows.add(Row(index, player.id, value))
        }
        val sorted = rows.sortedWith { a, b ->
            if (a.value != b.value) {
                if (metric.higherIsBetter) b.value.compareTo(a.value) else a.value.compareTo(b.value)
            } else {
                a.index.compareTo(b.index)
            }
        }
        return sorted.take(maxOf(0, limit)).map { it.id to it.value }
    }

    /** Matches whose events don't replay are skipped rather than counted wrongly. */
    internal fun replay(matches: List<Match>): List<Replayed> = matches.mapNotNull { m ->
        try {
            Replayed(m, m.state())
        } catch (e: ScoringError) {
            null
        }
    }

    internal fun batting(player: PlayerID, matches: List<Replayed>): BattingCareer {
        var c = BattingCareer()
        for (r in matches) {
            val squads = r.match.currentTeams.filter { it.id == r.match.config.teamA || it.id == r.match.config.teamB }
            if (squads.any { player in it.playerIDs }) c = c.copy(matches = c.matches + 1)
            for (innings in r.state.innings) {
                val line = innings.batter(player) ?: continue
                c = c.copy(
                    innings = c.innings + 1,
                    notOuts = c.notOuts + (if (!line.isOut) 1 else 0),
                    runs = c.runs + line.runs,
                    balls = c.balls + line.balls,
                    fours = c.fours + line.fours,
                    sixes = c.sixes + line.sixes,
                    hundreds = c.hundreds + (if (line.runs >= 100) 1 else 0),
                    fifties = c.fifties + (if (line.runs in 50..99) 1 else 0),
                    ducks = c.ducks + (if (line.isOut && line.runs == 0) 1 else 0),
                )
                if (c.innings == 1 || line.runs > c.highest || (line.runs == c.highest && !line.isOut)) {
                    c = c.copy(highest = line.runs, highestNotOut = !line.isOut)
                }
            }
        }
        return c
    }

    internal fun bowling(player: PlayerID, matches: List<Replayed>): BowlingCareer {
        var c = BowlingCareer()
        for (r in matches) {
            for (innings in r.state.innings) {
                val line = innings.bowler(player) ?: continue
                if (!(line.legalBalls > 0 || line.wides > 0 || line.noBalls > 0)) continue
                c = c.copy(
                    innings = c.innings + 1,
                    legalBalls = c.legalBalls + line.legalBalls,
                    runsConceded = c.runsConceded + line.runsConceded,
                    wickets = c.wickets + line.wickets,
                    maidens = c.maidens + line.maidens,
                    oversBowled = c.oversBowled + line.legalBalls.toDouble() / maxOf(1, line.ballsPerOver),
                    fiveWicketHauls = c.fiveWicketHauls + (if (line.wickets >= 5) 1 else 0),
                )
                val w = c.bestWickets
                val runs = c.bestRuns
                if (w != null && runs != null && (line.wickets < w || (line.wickets == w && line.runsConceded >= runs))) continue
                c = c.copy(bestWickets = line.wickets, bestRuns = line.runsConceded)
            }
        }
        return c
    }
}

/**
 * Memoises the expensive part of stats: replaying each match once per change. Results are
 * identical to [CareerStats] over `filter.apply(matches)`; only the work is shared.
 * Call [invalidate] whenever a match is saved or deleted.
 */
public class StatsCache {
    private class Careers(val key: List<String>) {
        var replayed: List<CareerStats.Replayed> = emptyList()
        val batting = HashMap<PlayerID, BattingCareer>()
        val bowling = HashMap<PlayerID, BowlingCareer>()
    }

    private val states = HashMap<String, MatchState?>()
    private val careers = HashMap<StatsFormatFilter, Careers>()

    /** How many match replays the cache has run. */
    public var replays: Int = 0
        private set

    /** The replayed state, or null if the match's events don't replay. */
    public fun state(match: Match): MatchState? {
        if (states.containsKey(match.id)) return states[match.id]
        replays += 1
        val state = try {
            match.state()
        } catch (e: ScoringError) {
            null
        }
        states[match.id] = state
        return state
    }

    public fun batting(player: PlayerID, matches: List<Match>, filter: StatsFormatFilter = StatsFormatFilter.ALL): BattingCareer {
        val memo = prepare(matches, filter)
        return memo.batting.getOrPut(player) { CareerStats.batting(player, memo.replayed) }
    }

    public fun bowling(player: PlayerID, matches: List<Match>, filter: StatsFormatFilter = StatsFormatFilter.ALL): BowlingCareer {
        val memo = prepare(matches, filter)
        return memo.bowling.getOrPut(player) { CareerStats.bowling(player, memo.replayed) }
    }

    public fun leaderboard(
        metric: LeaderboardMetric,
        players: List<ScoringPlayer>,
        matches: List<Match>,
        limit: Int,
        filter: StatsFormatFilter = StatsFormatFilter.ALL,
    ): List<Pair<PlayerID, Double>> =
        CareerStats.leaderboard(metric, players, limit, { batting(it, matches, filter) }, { bowling(it, matches, filter) })

    /** Forget one match (saved or deleted) and every career line. */
    public fun invalidate(matchID: String) {
        states.remove(matchID)
        careers.clear()
    }

    public fun invalidateAll() {
        states.clear()
        careers.clear()
    }

    private fun prepare(matches: List<Match>, filter: StatsFormatFilter): Careers {
        val key = matches.map { it.id }
        careers[filter]?.takeIf { it.key == key }?.let { return it }
        val memo = Careers(key)
        memo.replayed = filter.apply(matches).mapNotNull { m -> state(m)?.let { CareerStats.Replayed(m, it) } }
        careers[filter] = memo
        return memo
    }
}
