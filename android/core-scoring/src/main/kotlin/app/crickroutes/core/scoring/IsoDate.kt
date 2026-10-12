package app.crickroutes.core.scoring

/**
 * A point in time as the scoring contract stores it: an ISO 8601 string (`config.date`,
 * `correction.at`). Pure Kotlin (no `java.time`) so the core stays KMP-ready.
 *
 * Mirrors Swift's `ISO8601` helper in `CRScoring/Models.swift`:
 * - **parse** accepts `yyyy-MM-ddTHH:mm:ss` with an optional fraction (`.250`) and a `Z` or
 *   `±hh:mm` / `±hhmm` offset;
 * - **format** always writes UTC to the whole second (`2026-09-29T10:00:00Z`): a fraction read
 *   from JSON is kept in memory but **not written back** (Swift's `Date.ISO8601FormatStyle()`
 *   default does the same). See android/docs/CONTRACT_NOTES.md.
 */
public data class IsoDate(val epochSeconds: Long, val nanos: Int = 0) : Comparable<IsoDate> {
    init {
        require(nanos in 0..999_999_999) { "nanos out of range" }
    }

    override fun compareTo(other: IsoDate): Int =
        compareValuesBy(this, other, { it.epochSeconds }, { it.nanos })

    /** The same instant without its fraction of a second. */
    public fun truncatedToSecond(): IsoDate = IsoDate(epochSeconds, 0)

    /** `2026-09-29T10:00:00Z` (UTC, whole seconds). */
    public fun format(): String {
        val days = floorDiv(epochSeconds, 86_400L)
        val secOfDay = epochSeconds - days * 86_400L
        val (y, m, d) = civilFromDays(days)
        val hh = secOfDay / 3600
        val mm = (secOfDay % 3600) / 60
        val ss = secOfDay % 60
        return "${pad(y, 4)}-${pad(m.toLong(), 2)}-${pad(d.toLong(), 2)}T${pad(hh, 2)}:${pad(mm, 2)}:${pad(ss, 2)}Z"
    }

    override fun toString(): String = format()

    public companion object {
        private val pattern = Regex(
            """^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(\.(\d{1,9}))?(Z|[+-]\d{2}:?\d{2})$""",
        )

        /** Whole seconds since 1970 (as Swift's `Date(timeIntervalSince1970:)` with no fraction). */
        public fun ofEpochSeconds(seconds: Long): IsoDate = IsoDate(seconds, 0)

        /** Parses an ISO 8601 string, or `null` if it isn't one. */
        public fun parse(text: String): IsoDate? {
            val m = pattern.matchEntire(text) ?: return null
            val g = m.groupValues
            val year = g[1].toInt()
            val month = g[2].toInt()
            val day = g[3].toInt()
            val hour = g[4].toInt()
            val minute = g[5].toInt()
            val second = g[6].toInt()
            if (month !in 1..12 || day < 1 || day > daysInMonth(year, month)) return null
            if (hour > 23 || minute > 59 || second > 59) return null
            val nanos = if (g[8].isEmpty()) 0 else g[8].padEnd(9, '0').toInt()
            val offsetSeconds = when (val z = g[9]) {
                "Z" -> 0
                else -> {
                    val digits = z.substring(1).replace(":", "")
                    val oh = digits.substring(0, 2).toInt()
                    val om = digits.substring(2, 4).toInt()
                    if (oh > 23 || om > 59) return null
                    val sign = if (z[0] == '-') -1 else 1
                    sign * (oh * 3600 + om * 60)
                }
            }
            val days = daysFromCivil(year.toLong(), month, day)
            val seconds = days * 86_400L + hour * 3600L + minute * 60L + second - offsetSeconds
            return IsoDate(seconds, nanos)
        }

        private fun pad(n: Long, width: Int): String = n.toString().padStart(width, '0')

        private fun floorDiv(a: Long, b: Long): Long {
            val q = a / b
            return if ((a % b != 0L) && ((a < 0) != (b < 0))) q - 1 else q
        }

        private fun isLeap(y: Int): Boolean = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0

        private fun daysInMonth(y: Int, m: Int): Int = when (m) {
            2 -> if (isLeap(y)) 29 else 28
            4, 6, 9, 11 -> 30
            else -> 31
        }

        // Howard Hinnant's civil-calendar algorithms (proleptic Gregorian).
        private fun daysFromCivil(year: Long, month: Int, day: Int): Long {
            val y = if (month <= 2) year - 1 else year
            val era = (if (y >= 0) y else y - 399) / 400
            val yoe = y - era * 400
            val mp = (month + 9) % 12
            val doy = (153 * mp + 2) / 5 + day - 1
            val doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
            return era * 146_097 + doe - 719_468
        }

        private fun civilFromDays(days: Long): Triple<Long, Int, Int> {
            val z = days + 719_468
            val era = (if (z >= 0) z else z - 146_096) / 146_097
            val doe = z - era * 146_097
            val yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
            val y = yoe + era * 400
            val doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
            val mp = (5 * doy + 2) / 153
            val d = (doy - (153 * mp + 2) / 5 + 1).toInt()
            val m = (if (mp < 10) mp + 3 else mp - 9).toInt()
            return Triple(if (m <= 2) y + 1 else y, m, d)
        }
    }
}
