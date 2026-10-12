package app.crickroutes.core.scoring

// Box cricket and house rules (Cycle 2 #6, contract v0.4). Swift: CRScoring/HouseRules.swift.

/** The preset a match was set up from: a label and the source of defaults only. */
public enum class MatchFormat(override val raw: String) : RawEnum {
    STANDARD("standard"), BOX("box"), GULLY("gully"), CUSTOM("custom");

    /** "Standard", "Box cricket", "Gully / tennis ball", "Custom". */
    public val title: String
        get() = when (this) {
            STANDARD -> "Standard"
            BOX -> "Box cricket"
            GULLY -> "Gully / tennis ball"
            CUSTOM -> "Custom"
        }

    /** Sensible defaults for the preset (docs/SCORING.md §9). `custom` starts from standard. */
    public val preset: FormatPreset
        get() = when (this) {
            STANDARD, CUSTOM -> FormatPreset(this, oversPerInnings = 20, playersPerSide = 11, maxOversPerBowler = 4)
            BOX -> FormatPreset(
                BOX, oversPerInnings = 6, playersPerSide = 6, maxOversPerBowler = 2,
                houseRules = HouseRules(
                    lastManStanding = true, sideWall = WallRule.runs(1), backWall = WallRule.runs(2), roof = WallRule.OUT,
                    freeHit = true,
                ),
            )
            GULLY -> FormatPreset(
                GULLY, oversPerInnings = 5, playersPerSide = 8, maxOversPerBowler = 2,
                houseRules = HouseRules(lastManStanding = true, retireAt = 25, retiredCanReturn = true),
            )
        }
}

/** Where a ball hit in an enclosed (box, turf, net) ground. */
public enum class WallZone(override val raw: String) : RawEnum {
    SIDE_WALL("sideWall"), BACK_WALL("backWall"), ROOF("roof");

    /** "side wall", "back wall", "roof" (Swift `name`). */
    public val displayName: String
        get() = when (this) {
            SIDE_WALL -> "side wall"
            BACK_WALL -> "back wall"
            ROOF -> "roof"
        }

    /** "Side wall", "Back wall", "Roof". */
    public val title: String get() = displayName.replaceFirstChar { it.uppercaseChar() }
}

/** What hitting a wall or the roof is worth: fixed runs off the bat, or out (counted as caught). */
public data class WallRule(val runs: Int = 0, val out: Boolean = false) {
    public companion object {
        public fun runs(n: Int): WallRule = WallRule(runs = n)
        public val OUT: WallRule = WallRule(runs = 0, out = true)
    }
}

/** Rules beyond standard limited-overs cricket. */
public data class HouseRules(
    val lastManStanding: Boolean = false,
    val sideWall: WallRule? = null,
    val backWall: WallRule? = null,
    val roof: WallRule? = null,
    /** `false`: a no-ball counts as one of the over's balls. */
    val rebowlNoBalls: Boolean = true,
    /** The delivery after a no-ball is a free hit. */
    val freeHit: Boolean = false,
    /** A batter who reaches this many runs retires not out, if someone else is left to bat. */
    val retireAt: Int? = null,
    /** Retired batters may bat again once everyone else has batted. */
    val retiredCanReturn: Boolean = false,
) {
    /** The rule for a wall, if the match has one. */
    public fun wall(zone: WallZone): WallRule? = when (zone) {
        WallZone.SIDE_WALL -> sideWall
        WallZone.BACK_WALL -> backWall
        WallZone.ROOF -> roof
    }

    public fun withWall(zone: WallZone, rule: WallRule?): HouseRules = when (zone) {
        WallZone.SIDE_WALL -> copy(sideWall = rule)
        WallZone.BACK_WALL -> copy(backWall = rule)
        WallZone.ROOF -> copy(roof = rule)
    }

    /** The walls with a rule, in [WallZone] order (the scoring pad's quick keys). */
    val walls: List<Pair<WallZone, WallRule>>
        get() = WallZone.entries.mapNotNull { zone -> wall(zone)?.let { zone to it } }

    /** Any rule differs from standard cricket. */
    val isActive: Boolean get() = this != HouseRules()
}

/** The defaults a format preset fills in on the setup screen. Every value stays editable. */
public data class FormatPreset(
    val format: MatchFormat,
    val oversPerInnings: Int,
    val ballsPerOver: Int = 6,
    val playersPerSide: Int,
    val maxOversPerBowler: Int?,
    val wideRuns: Int = 1,
    val noBallRuns: Int = 1,
    val houseRules: HouseRules? = null,
)

/** Which matches career stats and leaderboards count. `STANDARD_ONLY` is the default everywhere. */
public enum class StatsFormatFilter(override val raw: String) : RawEnum {
    STANDARD_ONLY("standardOnly"), HOUSE_RULES("houseRules"), ALL("all");

    /** "Standard only", "Box and house rules", "All". */
    public val title: String
        get() = when (this) {
            STANDARD_ONLY -> "Standard only"
            HOUSE_RULES -> "Box and house rules"
            ALL -> "All"
        }

    public fun includes(config: MatchConfig): Boolean = when (this) {
        STANDARD_ONLY -> !config.usesHouseRules
        HOUSE_RULES -> config.usesHouseRules
        ALL -> true
    }

    public fun includes(match: Match): Boolean = includes(match.config)

    /** The matches this filter counts, in their original order. */
    public fun apply(matches: List<Match>): List<Match> = if (this == ALL) matches else matches.filter { includes(it) }

    public companion object {
        public val DEFAULT: StatsFormatFilter = STANDARD_ONLY
    }
}
