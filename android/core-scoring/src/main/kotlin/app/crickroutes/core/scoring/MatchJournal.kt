package app.crickroutes.core.scoring

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * A match's crash-safe journal (Cycle 1 #5, "never lose a match"): an append-only log with one
 * JSON line per change, written and flushed *before* the match file is replaced. Port of
 * Swift's `CRScoring/MatchJournal.swift`; the same line format:
 *
 * - `{"match":{…},"n":12,"op":"snapshot","v":1}`: the whole match (the first line, and after any
 *   change that isn't a plain append or undo);
 * - `{"event":{…},"n":13,"op":"append","v":1}`: one event recorded;
 * - `{"n":12,"op":"undo","v":1}`: the last event removed.
 *
 * `n` is the event count after the line, so a line that doesn't fit is caught. A torn last line
 * (the app died mid-write) is dropped. Pure Kotlin: the durable file writes (fsync, atomic
 * rename) belong to the Android app layer (Phase 2), as `DurableFile` is the iOS app's.
 */
public object MatchJournal {
    public const val VERSION: Int = 1

    public sealed class Entry {
        public data class Snapshot(val match: Match) : Entry() {
            override fun equals(other: Any?): Boolean = other is Snapshot && encode(other.match) == encode(match)
            override fun hashCode(): Int = encode(match).hashCode()
        }

        public data class Append(val event: MatchEvent) : Entry()
        public data object Undo : Entry()
    }

    /** The smallest line that turns [old] into [new]; `old == null` always starts with a snapshot. */
    public fun entry(old: Match?, new: Match): Entry {
        if (old == null || old.config != new.config || old.teams != new.teams || old.players != new.players) return Entry.Snapshot(new)
        val a = old.events
        val b = new.events
        if (b.size == a.size + 1 && b.subList(0, a.size) == a) return Entry.Append(b.last())
        if (b.size + 1 == a.size && a.subList(0, b.size) == b) return Entry.Undo
        return Entry.Snapshot(new)
    }

    /** One journal line (sorted-key JSON and a trailing newline) for [entry], leaving [eventCount] events. */
    public fun line(entry: Entry, eventCount: Int): ByteArray {
        val m = linkedMapOf<String, JsonElement>("v" to JsonPrimitive(VERSION), "n" to JsonPrimitive(eventCount))
        when (entry) {
            is Entry.Snapshot -> {
                m["op"] = JsonPrimitive("snapshot")
                m["match"] = ContractJson.encode(entry.match)
            }
            is Entry.Append -> {
                m["op"] = JsonPrimitive("append")
                m["event"] = ContractJson.encode(entry.event)
            }
            Entry.Undo -> m["op"] = JsonPrimitive("undo")
        }
        return (ContractJson.canonical(JsonObject(m)) + "\n").encodeToByteArray()
    }

    /** The journal line that replaces a whole journal with [match]. */
    public fun snapshotLine(match: Match): ByteArray = line(Entry.Snapshot(match), match.events.size)

    /** What a journal replays to. */
    public data class Recovery(
        /** The match after the last good line, or null if not even the first line could be read. */
        val match: Match?,
        /** Lines applied. */
        val lines: Int,
        /** The last line was incomplete (the app stopped mid-write) and was left out. */
        val droppedTornTail: Boolean,
        /** 1-based number of a damaged line before the end; replay stopped just before it. */
        val damagedLine: Int?,
    ) {
        /** Every line was applied (a torn last line is expected after a crash, so it still counts). */
        val isClean: Boolean get() = damagedLine == null
    }

    /** Replays a journal's bytes. Never throws: it returns what could be recovered. */
    public fun recover(data: ByteArray): Recovery {
        var match: Match? = null
        var lines = 0
        var start = 0
        var number = 0
        while (start < data.size) {
            var end = -1
            for (k in start until data.size) if (data[k] == 0x0A.toByte()) {
                end = k
                break
            }
            val isTail = end < 0
            val stop = if (isTail) data.size else end
            val slice = data.copyOfRange(start, stop)
            start = stop + 1
            number += 1
            if (slice.all { it == 0x20.toByte() || it == 0x0D.toByte() }) continue
            val next = try {
                parseLine(slice)?.let { apply(it, match) }
            } catch (e: Exception) {
                null
            }
            if (next == null) {
                return Recovery(match, lines, droppedTornTail = isTail, damagedLine = if (isTail) null else number)
            }
            match = next
            lines += 1
        }
        return Recovery(match, lines, droppedTornTail = false, damagedLine = null)
    }

    /** The match's JSON exactly as the journal writes it (sorted keys), for comparing two copies. */
    public fun encode(match: Match): String = ContractJson.encodeMatchString(match)

    public fun decodeMatch(text: String): Match = ContractJson.decodeMatch(text)

    private class Line(val v: Int, val n: Int, val entry: Entry)

    private fun parseLine(bytes: ByteArray): Line? {
        val text = bytes.decodeToString(throwOnInvalidSequence = true)
        val o = ContractJson.Reader(ContractJson.parse(text), "line")
        val v = o.int("v")
        val n = o.int("n")
        val entry = when (o.string("op")) {
            "snapshot" -> Entry.Snapshot(ContractJson.decodeMatch(o.required("match")))
            "append" -> Entry.Append(ContractJson.decodeEvent(o.required("event")))
            "undo" -> Entry.Undo
            else -> return null
        }
        return if (v <= VERSION) Line(v, n, entry) else null
    }

    private fun apply(line: Line, match: Match?): Match? {
        val m = when (val e = line.entry) {
            is Entry.Snapshot -> e.match.copy()
            is Entry.Append -> match?.copy(events = match.events + e.event) ?: return null
            Entry.Undo -> {
                if (match == null || match.events.isEmpty()) return null
                match.copy(events = match.events.dropLast(1))
            }
        }
        return if (m.events.size == line.n) m else null
    }
}
