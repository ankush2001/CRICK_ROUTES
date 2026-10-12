package app.crickroutes.core.scoring

import kotlin.jvm.JvmInline

/** Stable identifier of a player. Encodes as a plain JSON string (`"p1"`). Swift: `PlayerID`. */
@JvmInline
public value class PlayerID(public val rawValue: String) : Comparable<PlayerID> {
    override fun compareTo(other: PlayerID): Int = rawValue.compareTo(other.rawValue)
    override fun toString(): String = rawValue
}

/** Stable identifier of a team. Encodes as a plain JSON string (`"t1"`). Swift: `TeamID`. */
@JvmInline
public value class TeamID(public val rawValue: String) : Comparable<TeamID> {
    override fun compareTo(other: TeamID): Int = rawValue.compareTo(other.rawValue)
    override fun toString(): String = rawValue
}
