package app.crickroutes.core.scoring

public enum class PlayerRole(override val raw: String) : RawEnum {
    BATTER("batter"), BOWLER("bowler"), ALL_ROUNDER("allRounder"), WICKET_KEEPER("wicketKeeper")
}

public enum class BowlingStyle(override val raw: String) : RawEnum { PACE("pace"), SPIN("spin"), NONE("none") }

/**
 * The analysis contract's batting hand (`CRContract.BattingHand`). Like every analysis-contract
 * enum, an unknown value decodes as [UNKNOWN] instead of failing (Swift `ContractEnum`).
 */
public enum class BattingHand(override val raw: String) : RawEnum { RIGHT("RIGHT"), LEFT("LEFT"), UNKNOWN("UNKNOWN") }

/** A player as known to the scorer. Only [id] and [name] are needed. */
public data class ScoringPlayer(
    val id: PlayerID,
    val name: String,
    val role: PlayerRole? = null,
    /** Encodes with the analysis contract's raw values (`"RIGHT"`, `"LEFT"`). */
    val battingHand: BattingHand? = null,
    val bowlingStyle: BowlingStyle? = null,
)

/** A side. [playerIDs] is the squad for this match; batters and bowlers must come from it. */
public data class ScoringTeam(
    val id: TeamID,
    val name: String,
    val shortName: String,
    val colorHex: String,
    val playerIDs: List<PlayerID>,
)

/**
 * Fixed rules of one limited-overs match.
 *
 * JSON: `date` is an ISO 8601 string; `ballsPerOver`, `wideRuns` and `noBallRuns` may be
 * omitted (defaults 6, 1, 1); `maxOversPerBowler` and `venue` may be omitted or null.
 * `ownerAccountID`/`scorerAccountIDs` (v0.2) and `format`/`houseRules` (v0.4) are written
 * only when set.
 */
public data class MatchConfig(
    val id: String,
    val teamA: TeamID,
    val teamB: TeamID,
    val oversPerInnings: Int,
    val ballsPerOver: Int = 6,
    /** The innings is all out at `playersPerSide - 1` wickets (standard rules). */
    val playersPerSide: Int,
    /** `null` = no limit. */
    val maxOversPerBowler: Int? = null,
    val wideRuns: Int = 1,
    val noBallRuns: Int = 1,
    val date: IsoDate,
    val venue: String? = null,
    /** The account that created the match (roles; null for matches from before accounts). */
    val ownerAccountID: String? = null,
    /** Accounts allowed to record balls. null or empty = anyone on the phone holding the match. */
    val scorerAccountIDs: List<String>? = null,
    /** The setup preset (v0.4). null = standard. */
    val format: MatchFormat? = null,
    /** Box cricket and house rules (v0.4). null = standard cricket. */
    val houseRules: HouseRules? = null,
) {
    /** Legal balls available in one innings. */
    val ballsPerInnings: Int get() = oversPerInnings * ballsPerOver

    /**
     * Whether [accountID] may record balls. Open when no scorers are listed; a null account
     * isn't restricted either (V1 can't verify anyone).
     */
    public fun canScore(accountID: String?): Boolean {
        if (accountID == null) return true
        val scorers = scorerAccountIDs
        if (scorers.isNullOrEmpty()) return true
        return accountID in scorers
    }

    /** Whether [accountID] may edit past balls: the owner or a listed scorer. */
    public fun canEdit(accountID: String?): Boolean {
        if (accountID != null && accountID == ownerAccountID) return true
        return canScore(accountID)
    }

    /** Played under house rules: a box or gully preset, or any active house rule. */
    val usesHouseRules: Boolean
        get() = when (format) {
            MatchFormat.BOX, MatchFormat.GULLY -> true
            else -> houseRules?.isActive == true
        }

    /** The rules in plain words for the scorecard header. Empty for a standard match. */
    val houseRuleItems: List<String>
        get() {
            if (!usesHouseRules) return emptyList()
            val items = mutableListOf<String>()
            if (format != null && format != MatchFormat.STANDARD && format != MatchFormat.CUSTOM) items.add(format.title)
            val rules = houseRules ?: HouseRules()
            if (playersPerSide != 11) items.add("$playersPerSide a side")
            if (ballsPerOver != 6) items.add("$ballsPerOver-ball overs")
            maxOversPerBowler?.let { items.add("$it ${if (it == 1) "over" else "overs"} per bowler") }
            if (rules.lastManStanding) items.add("last man standing")
            for ((zone, rule) in rules.walls) {
                items.add(if (rule.out) "${zone.displayName} = out" else "${zone.displayName} +${rule.runs}")
            }
            if (wideRuns != 1) items.add("wide = $wideRuns")
            if (noBallRuns != 1) items.add("no-ball = $noBallRuns")
            if (!rules.rebowlNoBalls) items.add("no-balls not re-bowled")
            if (rules.freeHit) items.add("free hit")
            rules.retireAt?.let { items.add("retire at $it${if (rules.retiredCanReturn) " (can return)" else ""}") }
            return items
        }

    /** "House rules: Box cricket · 6 a side · …", or null for a standard match. */
    val houseRulesSummary: String?
        get() = houseRuleItems.takeIf { it.isNotEmpty() }?.let { "House rules: " + it.joinToString(" · ") }

    /** The configured wall rule, if any. */
    public fun wallRule(zone: WallZone): WallRule? = houseRules?.wall(zone)

    /** The ball the scoring pad records for a wall or roof hit; null when there is no rule. */
    public fun wallBall(zone: WallZone, striker: PlayerID, freeHit: Boolean = false): BallEvent? {
        val rule = wallRule(zone) ?: return null
        if (rule.out) {
            return if (freeHit) BallEvent(wall = zone) else BallEvent(wicket = Wicket(DismissalKind.CAUGHT, striker), wall = zone)
        }
        return BallEvent(batRuns = rule.runs, wall = zone)
    }

    /** Why a bowler can't take the ball under the overs-per-bowler cap, in words for the scorer. */
    public fun overLimitMessage(bowlerName: String): String {
        val max = maxOversPerBowler ?: return "$bowlerName can't bowl any more overs."
        val overs = "$max ${if (max == 1) "over" else "overs"}"
        return "$bowlerName has bowled all $overs. Each bowler can bowl at most $overs in this match. Pick someone else."
    }
}
