package app.crickroutes.core.scoring

import kotlin.math.floor

// Shot placement (contract v0.2). Swift: CRScoring/Shot.swift.

/** How far the ball went: inside the 30-yard circle, beyond it, or to the rope. */
public enum class ShotDistance(override val raw: String) : RawEnum { INNER("inner"), OUTER("outer"), BOUNDARY("boundary") }

/**
 * The stroke played. Unknown values (from a newer app) decode as [OTHER]: a shot is an
 * annotation, never part of the score, so it must not stop a match from loading.
 */
public enum class StrokeType(override val raw: String) : RawEnum {
    DRIVE("drive"), CUT("cut"), PULL("pull"), HOOK("hook"), FLICK("flick"), GLANCE("glance"), SWEEP("sweep"),
    REVERSE_SWEEP("reverseSweep"), LOFT("loft"), DEFENCE("defence"), EDGE("edge"), OTHER("other"),
}

/**
 * Where a ball went, in the batter frame: `angleDeg` 0 is straight back past the bowler,
 * positive is the off side, negative the leg side, ±180 straight behind the keeper.
 */
public class ShotPlacement(angleDeg: Int, public val distance: ShotDistance, public val type: StrokeType? = null) {
    /** Whole degrees in -179...180. */
    public val angleDeg: Int = normalize(angleDeg)

    public val region: ShotRegion get() = ShotRegion.of(angleDeg)
    public val isOffSide: Boolean get() = angleDeg > 0 && angleDeg < 180

    public fun viewAngle(hand: BattingHand?): Double = viewAngle(angleDeg.toDouble(), hand)

    override fun equals(other: Any?): Boolean =
        other is ShotPlacement && other.angleDeg == angleDeg && other.distance == distance && other.type == type

    override fun hashCode(): Int = (angleDeg * 31 + distance.hashCode()) * 31 + (type?.hashCode() ?: 0)
    override fun toString(): String = "ShotPlacement(angleDeg=$angleDeg, distance=$distance, type=$type)"

    public fun copy(angleDeg: Int = this.angleDeg, distance: ShotDistance = this.distance, type: StrokeType? = this.type): ShotPlacement =
        ShotPlacement(angleDeg, distance, type)

    public companion object {
        /** From a (possibly fractional or out-of-range) angle, rounded to whole degrees. */
        public fun fromAngle(angle: Double, distance: ShotDistance, type: StrokeType? = null): ShotPlacement =
            ShotPlacement(roundHalfAwayFromZero(angle), distance, type)

        /** Wraps any angle into -179...180 (Swift `%` truncates, as Kotlin's does). */
        public fun normalize(angle: Int): Int {
            var a = angle % 360
            if (a > 180) a -= 360
            if (a <= -180) a += 360
            return a
        }

        /** The angle as drawn on a field seen from behind the batter (left-handers mirrored). */
        public fun viewAngle(batterAngle: Double, hand: BattingHand?): Double = if (hand == BattingHand.LEFT) -batterAngle else batterAngle

        /** Inverse of [viewAngle]: a tap on the drawing back to the batter frame. */
        public fun batterAngle(viewAngle: Double, hand: BattingHand?): Double = if (hand == BattingHand.LEFT) -viewAngle else viewAngle

        /** Swift's `Double.rounded()` (schoolbook: halves away from zero), not Kotlin's half-even `round`. */
        internal fun roundHalfAwayFromZero(x: Double): Int = (if (x >= 0) floor(x + 0.5) else -floor(-x + 0.5)).toInt()
    }
}

/** The named fielding regions of a wagon wheel, by batter-frame angle. */
public enum class ShotRegion(override val raw: String, public val lower: Double, public val upper: Double, public val centreAngle: Int) : RawEnum {
    STRAIGHT("straight", -15.0, 15.0, 0),
    MID_OFF("midOff", 15.0, 40.0, 28),
    COVER("cover", 40.0, 75.0, 58),
    POINT("point", 75.0, 110.0, 92),
    THIRD_MAN("thirdMan", 110.0, 180.0, 140),
    FINE_LEG("fineLeg", -180.0, -125.0, -150),
    SQUARE_LEG("squareLeg", -125.0, -75.0, -100),
    MID_WICKET("midWicket", -75.0, -40.0, -58),
    MID_ON("midOn", -40.0, -15.0, -28);

    public val title: String
        get() = when (this) {
            STRAIGHT -> "Straight"
            MID_OFF -> "Mid-off"
            COVER -> "Cover"
            POINT -> "Point"
            THIRD_MAN -> "Third man"
            FINE_LEG -> "Fine leg"
            SQUARE_LEG -> "Square leg"
            MID_WICKET -> "Mid-wicket"
            MID_ON -> "Mid-on"
        }

    public val isOffSide: Boolean get() = this == MID_OFF || this == COVER || this == POINT || this == THIRD_MAN

    /** The stroke most often played into this region. */
    public val defaultShot: StrokeType
        get() = when (this) {
            STRAIGHT, MID_OFF, COVER, MID_ON -> StrokeType.DRIVE
            POINT, THIRD_MAN -> StrokeType.CUT
            FINE_LEG -> StrokeType.GLANCE
            SQUARE_LEG -> StrokeType.PULL
            MID_WICKET -> StrokeType.FLICK
        }

    public companion object {
        /** Half-open ranges so each angle has exactly one region; 180 belongs to third man. */
        public fun of(angleDeg: Int): ShotRegion {
            val a = ShotPlacement.normalize(angleDeg).toDouble()
            if (a == 180.0) return THIRD_MAN
            return entries.firstOrNull { it.lower <= a && a < it.upper } ?: THIRD_MAN
        }
    }
}

/** A ball with a recorded placement, with who faced it (derived by replaying the events). */
public data class PlacedShot(
    val matchID: String,
    /** 0-based innings index. */
    val innings: Int,
    val batter: PlayerID,
    val bowler: PlayerID?,
    /** Runs off the bat. */
    val runs: Int,
    val isBoundary: Boolean,
    val shot: ShotPlacement,
)

/** Runs and shot counts per region: a wagon wheel as numbers. */
public class ShotZones(shots: List<PlacedShot>) {
    public data class Zone(val region: ShotRegion, val shots: Int, val runs: Int, val fours: Int, val sixes: Int)

    /** Every region, in [ShotRegion] order (zero rows included). */
    public val zones: List<Zone> = ShotRegion.entries.map { r ->
        val inRegion = shots.filter { it.shot.region == r }
        Zone(
            region = r,
            shots = inRegion.size,
            runs = inRegion.sumOf { it.runs },
            fours = inRegion.count { it.isBoundary && it.runs == 4 },
            sixes = inRegion.count { it.isBoundary && it.runs == 6 },
        )
    }

    public val totalShots: Int get() = zones.sumOf { it.shots }
    public val totalRuns: Int get() = zones.sumOf { it.runs }

    /** Share of runs scored on the off side (null with no runs). */
    public val offSideShare: Double?
        get() {
            val runs = totalRuns
            if (runs <= 0) return null
            return zones.filter { it.region.isOffSide }.sumOf { it.runs }.toDouble() / runs
        }

    /** Regions with runs, most runs first (ties keep region order). */
    public val ranked: List<Zone> get() = zones.filter { it.runs > 0 }.sortedByDescending { it.runs }
}
