package app.crickroutes.core.scoring

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull

/** The JSON doesn't fit the scoring contract (Swift: `DecodingError`). */
public class ContractDecodingException(message: String) : Exception(message)

/**
 * The scoring contract's JSON (contract/scoring/README.md, schema v0.1–v0.4), written out by
 * hand so it follows the Swift `Codable` code exactly:
 * - encoders write every key, `null` for missing optionals, except the v0.2/v0.4 optionals
 *   (`shot`, `wall`, `ownerAccountID`, `scorerAccountIDs`, `format`, `houseRules`) and a
 *   player's optional fields, which are omitted when absent;
 * - decoders accept omitted keys with the contract defaults, and treat `null` like omitted;
 * - an unknown event `type`, correction `edit`, extra, dismissal kind, role, bowling style,
 *   distance, format or wall is an error; an unknown `battingHand` decodes as `UNKNOWN` and an
 *   unknown stroke `type` as `other` (as in Swift);
 * - unknown keys are ignored.
 */
public object ContractJson {
    private val json = Json { prettyPrint = false }

    // MARK: Text

    public fun parse(text: String): JsonElement = try {
        Json.parseToJsonElement(text)
    } catch (e: Exception) {
        throw ContractDecodingException("Not JSON: ${e.message}")
    }

    /** Compact JSON with every object's keys sorted (Swift `.sortedKeys`): a stable byte form. */
    public fun canonical(element: JsonElement): String = json.encodeToString(JsonElement.serializer(), sorted(element))

    private fun sorted(e: JsonElement): JsonElement = when (e) {
        is JsonObject -> JsonObject(e.entries.sortedBy { it.key }.associateTo(LinkedHashMap()) { it.key to sorted(it.value) })
        is JsonArray -> JsonArray(e.map { sorted(it) })
        else -> e
    }

    public fun decodeMatch(text: String): Match = decodeMatch(parse(text))
    public fun encodeMatchString(match: Match): String = canonical(encode(match))

    // MARK: Match

    public fun encode(match: Match): JsonObject = obj(
        "config" to encode(match.config),
        "teams" to JsonArray(match.teams.map { encode(it) }),
        "players" to JsonArray(match.players.map { encode(it) }),
        "events" to JsonArray(match.events.map { encode(it) }),
    )

    public fun decodeMatch(e: JsonElement): Match {
        val o = Reader(e, "match")
        return Match(
            config = decodeConfig(o.required("config")),
            teams = o.array("teams").mapIndexed { i, t -> decodeTeam(t, "teams[$i]") },
            players = o.array("players").mapIndexed { i, p -> decodePlayer(p, "players[$i]") },
            events = o.array("events").mapIndexed { i, ev -> decodeEvent(ev, "events[$i]") },
        )
    }

    // MARK: Config, teams, players

    public fun encode(c: MatchConfig): JsonObject {
        val m = linkedMapOf<String, JsonElement>(
            "id" to str(c.id), "teamA" to str(c.teamA.rawValue), "teamB" to str(c.teamB.rawValue),
            "oversPerInnings" to num(c.oversPerInnings), "ballsPerOver" to num(c.ballsPerOver),
            "playersPerSide" to num(c.playersPerSide), "maxOversPerBowler" to num(c.maxOversPerBowler),
            "wideRuns" to num(c.wideRuns), "noBallRuns" to num(c.noBallRuns), "date" to str(c.date.format()),
            "venue" to str(c.venue),
        )
        c.ownerAccountID?.let { m["ownerAccountID"] = str(it) }
        c.scorerAccountIDs?.let { ids -> m["scorerAccountIDs"] = JsonArray(ids.map { str(it) }) }
        c.format?.let { m["format"] = str(it.raw) }
        c.houseRules?.let { m["houseRules"] = encode(it) }
        return JsonObject(m)
    }

    public fun decodeConfig(e: JsonElement, path: String = "config"): MatchConfig {
        val o = Reader(e, path)
        val raw = o.string("date")
        val date = IsoDate.parse(raw) ?: throw o.error("date", "Expected an ISO 8601 date, got $raw")
        return MatchConfig(
            id = o.string("id"),
            teamA = TeamID(o.string("teamA")),
            teamB = TeamID(o.string("teamB")),
            oversPerInnings = o.int("oversPerInnings"),
            ballsPerOver = o.intOrNull("ballsPerOver") ?: 6,
            playersPerSide = o.int("playersPerSide"),
            maxOversPerBowler = o.intOrNull("maxOversPerBowler"),
            wideRuns = o.intOrNull("wideRuns") ?: 1,
            noBallRuns = o.intOrNull("noBallRuns") ?: 1,
            date = date,
            venue = o.stringOrNull("venue"),
            ownerAccountID = o.stringOrNull("ownerAccountID"),
            scorerAccountIDs = o.arrayOrNull("scorerAccountIDs")?.mapIndexed { i, s -> Reader.string(s, "$path.scorerAccountIDs[$i]") },
            format = o.enumOrNull("format", MatchFormat.entries),
            houseRules = o.objOrNull("houseRules")?.let { decodeHouseRules(it, "$path.houseRules") },
        )
    }

    public fun encode(t: ScoringTeam): JsonObject = obj(
        "id" to str(t.id.rawValue), "name" to str(t.name), "shortName" to str(t.shortName), "colorHex" to str(t.colorHex),
        "playerIDs" to JsonArray(t.playerIDs.map { str(it.rawValue) }),
    )

    public fun decodeTeam(e: JsonElement, path: String = "team"): ScoringTeam {
        val o = Reader(e, path)
        return ScoringTeam(
            id = TeamID(o.string("id")), name = o.string("name"), shortName = o.string("shortName"), colorHex = o.string("colorHex"),
            playerIDs = o.array("playerIDs").mapIndexed { i, p -> PlayerID(Reader.string(p, "$path.playerIDs[$i]")) },
        )
    }

    /** Swift synthesizes `ScoringPlayer`'s Codable: optional fields are omitted when nil. */
    public fun encode(p: ScoringPlayer): JsonObject {
        val m = linkedMapOf<String, JsonElement>("id" to str(p.id.rawValue), "name" to str(p.name))
        p.role?.let { m["role"] = str(it.raw) }
        p.battingHand?.let { m["battingHand"] = str(it.raw) }
        p.bowlingStyle?.let { m["bowlingStyle"] = str(it.raw) }
        return JsonObject(m)
    }

    public fun decodePlayer(e: JsonElement, path: String = "player"): ScoringPlayer {
        val o = Reader(e, path)
        return ScoringPlayer(
            id = PlayerID(o.string("id")),
            name = o.string("name"),
            role = o.enumOrNull("role", PlayerRole.entries),
            battingHand = o.stringOrNull("battingHand")?.let { raw -> BattingHand.entries.firstOrNull { it.raw == raw } ?: BattingHand.UNKNOWN },
            bowlingStyle = o.enumOrNull("bowlingStyle", BowlingStyle.entries),
        )
    }

    // MARK: House rules

    public fun encode(r: HouseRules): JsonObject = obj(
        "lastManStanding" to JsonPrimitive(r.lastManStanding),
        "sideWall" to (r.sideWall?.let { encode(it) } ?: JsonNull),
        "backWall" to (r.backWall?.let { encode(it) } ?: JsonNull),
        "roof" to (r.roof?.let { encode(it) } ?: JsonNull),
        "rebowlNoBalls" to JsonPrimitive(r.rebowlNoBalls),
        "freeHit" to JsonPrimitive(r.freeHit),
        "retireAt" to num(r.retireAt),
        "retiredCanReturn" to JsonPrimitive(r.retiredCanReturn),
    )

    public fun decodeHouseRules(e: JsonElement, path: String = "houseRules"): HouseRules {
        val o = Reader(e, path)
        fun wall(key: String) = o.objOrNull(key)?.let { decodeWallRule(it, "$path.$key") }
        return HouseRules(
            lastManStanding = o.boolOrNull("lastManStanding") ?: false,
            sideWall = wall("sideWall"), backWall = wall("backWall"), roof = wall("roof"),
            rebowlNoBalls = o.boolOrNull("rebowlNoBalls") ?: true,
            freeHit = o.boolOrNull("freeHit") ?: false,
            retireAt = o.intOrNull("retireAt"),
            retiredCanReturn = o.boolOrNull("retiredCanReturn") ?: false,
        )
    }

    public fun encode(w: WallRule): JsonObject = obj("runs" to num(w.runs), "out" to JsonPrimitive(w.out))

    public fun decodeWallRule(e: JsonElement, path: String = "wall"): WallRule {
        val o = Reader(e, path)
        return WallRule(runs = o.intOrNull("runs") ?: 0, out = o.boolOrNull("out") ?: false)
    }

    // MARK: Events

    public fun encode(event: MatchEvent): JsonObject {
        val m = linkedMapOf<String, JsonElement>("type" to str(event.type))
        when (event) {
            is MatchEvent.Toss -> {
                m["winner"] = str(event.winner.rawValue)
                m["decision"] = str(event.decision.raw)
            }
            is MatchEvent.StartInnings -> {
                m["batting"] = str(event.batting.rawValue)
                m["striker"] = str(event.striker.rawValue)
                m["nonStriker"] = str(event.nonStriker.rawValue)
                m["bowler"] = str(event.bowler.rawValue)
            }
            is MatchEvent.Ball -> putBall(m, event.ball)
            is MatchEvent.NewBatter -> m["player"] = str(event.player.rawValue)
            is MatchEvent.NewBowler -> m["player"] = str(event.player.rawValue)
            is MatchEvent.RetiredHurt -> m["player"] = str(event.player.rawValue)
            MatchEvent.SwapStrike, MatchEvent.EndInnings -> Unit
            is MatchEvent.CorrectionEvent -> putCorrection(m, event.correction)
        }
        return JsonObject(m)
    }

    public fun decodeEvent(e: JsonElement, path: String = "event"): MatchEvent {
        val o = Reader(e, path)
        return when (val type = o.string("type")) {
            "toss" -> MatchEvent.Toss(TeamID(o.string("winner")), o.enum("decision", TossDecision.entries))
            "startInnings" -> MatchEvent.StartInnings(
                TeamID(o.string("batting")), PlayerID(o.string("striker")), PlayerID(o.string("nonStriker")), PlayerID(o.string("bowler")),
            )
            "ball" -> MatchEvent.Ball(decodeBall(e, path))
            "newBatter" -> MatchEvent.NewBatter(PlayerID(o.string("player")))
            "newBowler" -> MatchEvent.NewBowler(PlayerID(o.string("player")))
            "retiredHurt" -> MatchEvent.RetiredHurt(PlayerID(o.string("player")))
            "swapStrike" -> MatchEvent.SwapStrike
            "endInnings" -> MatchEvent.EndInnings
            "correction" -> MatchEvent.CorrectionEvent(decodeCorrection(e, path))
            else -> throw o.error("type", "Unknown match event type \"$type\"")
        }
    }

    public fun encode(ball: BallEvent): JsonObject = JsonObject(linkedMapOf<String, JsonElement>().also { putBall(it, ball) })

    private fun putBall(m: MutableMap<String, JsonElement>, b: BallEvent) {
        m["batRuns"] = num(b.batRuns)
        m["extra"] = str(b.extra?.raw)
        m["extraRuns"] = num(b.extraRuns)
        m["isBoundary"] = JsonPrimitive(b.isBoundary)
        m["wicket"] = b.wicket?.let { encode(it) } ?: JsonNull
        b.shot?.let { m["shot"] = encode(it) }
        b.wall?.let { m["wall"] = str(it.raw) }
    }

    public fun decodeBall(e: JsonElement, path: String = "ball"): BallEvent {
        val o = Reader(e, path)
        return BallEvent(
            batRuns = o.intOrNull("batRuns") ?: 0,
            extra = o.enumOrNull("extra", ExtraKind.entries),
            extraRuns = o.intOrNull("extraRuns") ?: 0,
            isBoundary = o.boolOrNull("isBoundary") ?: false,
            wicket = o.objOrNull("wicket")?.let { decodeWicket(it, "$path.wicket") },
            shot = o.objOrNull("shot")?.let { decodeShot(it, "$path.shot") },
            wall = o.enumOrNull("wall", WallZone.entries),
        )
    }

    public fun encode(w: Wicket): JsonObject =
        obj("kind" to str(w.kind.raw), "batter" to str(w.batter.rawValue), "fielder" to str(w.fielder?.rawValue))

    public fun decodeWicket(e: JsonElement, path: String = "wicket"): Wicket {
        val o = Reader(e, path)
        return Wicket(o.enum("kind", DismissalKind.entries), PlayerID(o.string("batter")), o.stringOrNull("fielder")?.let(::PlayerID))
    }

    public fun encode(s: ShotPlacement): JsonObject =
        obj("angleDeg" to num(s.angleDeg), "distance" to str(s.distance.raw), "type" to str(s.type?.raw))

    public fun decodeShot(e: JsonElement, path: String = "shot"): ShotPlacement {
        val o = Reader(e, path)
        val angle = o.double("angleDeg")
        if (!angle.isFinite()) throw o.error("angleDeg", "angleDeg must be a number")
        return ShotPlacement(
            ShotPlacement.roundHalfAwayFromZero(angle),
            o.enum("distance", ShotDistance.entries),
            o.stringOrNull("type")?.let { raw -> StrokeType.entries.firstOrNull { it.raw == raw } ?: StrokeType.OTHER },
        )
    }

    // MARK: Corrections

    private fun putCorrection(m: MutableMap<String, JsonElement>, c: Correction) {
        m["edit"] = str(c.edit.kind)
        when (val edit = c.edit) {
            is CorrectionEdit.BallEdit -> {
                m["target"] = num(edit.target)
                m["ball"] = encode(edit.ball)
                m["striker"] = str(edit.striker?.rawValue)
                m["bowler"] = str(edit.bowler?.rawValue)
                m["newBatter"] = str(edit.newBatter?.rawValue)
            }
            is CorrectionEdit.OverBowler -> {
                m["innings"] = num(edit.innings)
                m["overs"] = JsonArray(edit.overs.map { num(it) })
                m["bowler"] = str(edit.bowler.rawValue)
            }
            is CorrectionEdit.SwapPlayers -> {
                m["player"] = str(edit.player.rawValue)
                m["with"] = str(edit.with.rawValue)
            }
        }
        m["by"] = str(c.by)
        m["byName"] = str(c.byName)
        m["at"] = str(c.at.format())
    }

    public fun decodeCorrection(e: JsonElement, path: String = "correction"): Correction {
        val o = Reader(e, path)
        val edit = when (val kind = o.string("edit")) {
            "ball" -> CorrectionEdit.BallEdit(
                target = o.int("target"),
                ball = decodeBall(o.required("ball"), "$path.ball"),
                striker = o.stringOrNull("striker")?.let(::PlayerID),
                bowler = o.stringOrNull("bowler")?.let(::PlayerID),
                newBatter = o.stringOrNull("newBatter")?.let(::PlayerID),
            )
            "overBowler" -> CorrectionEdit.OverBowler(
                innings = o.int("innings"),
                overs = o.array("overs").mapIndexed { i, v -> Reader.int(v, "$path.overs[$i]") },
                bowler = PlayerID(o.string("bowler")),
            )
            "swapPlayers" -> CorrectionEdit.SwapPlayers(PlayerID(o.string("player")), PlayerID(o.string("with")))
            else -> throw o.error("edit", "Unknown correction \"$kind\"")
        }
        val raw = o.string("at")
        val at = IsoDate.parse(raw) ?: throw o.error("at", "Expected an ISO 8601 date, got $raw")
        return Correction(edit, o.stringOrNull("by"), o.stringOrNull("byName"), at)
    }

    // MARK: Helpers

    private fun obj(vararg pairs: Pair<String, JsonElement>): JsonObject = JsonObject(linkedMapOf(*pairs))
    private fun str(s: String?): JsonElement = if (s == null) JsonNull else JsonPrimitive(s)
    private fun num(n: Int?): JsonElement = if (n == null) JsonNull else JsonPrimitive(n)

    /** Strict, Swift-`JSONDecoder`-like access to one JSON object. */
    internal class Reader(e: JsonElement, private val path: String) {
        private val o: JsonObject = e as? JsonObject ?: throw ContractDecodingException("$path: expected an object")

        fun error(key: String, message: String) = ContractDecodingException("$path.$key: $message")

        /** The value, or null when the key is missing or `null` (Swift `decodeIfPresent`). */
        private fun present(key: String): JsonElement? = o[key]?.takeIf { it !is JsonNull }

        fun required(key: String): JsonElement = present(key) ?: throw error(key, "missing or null")

        fun string(key: String): String = string(required(key), "$path.$key")
        fun stringOrNull(key: String): String? = present(key)?.let { string(it, "$path.$key") }
        fun int(key: String): Int = int(required(key), "$path.$key")
        fun intOrNull(key: String): Int? = present(key)?.let { int(it, "$path.$key") }
        fun double(key: String): Double = double(required(key), "$path.$key")
        fun boolOrNull(key: String): Boolean? = present(key)?.let { bool(it, "$path.$key") }
        fun objOrNull(key: String): JsonElement? = present(key)?.also {
            if (it !is JsonObject) throw error(key, "expected an object")
        }
        fun array(key: String): JsonArray = required(key) as? JsonArray ?: throw error(key, "expected an array")
        fun arrayOrNull(key: String): JsonArray? = present(key)?.let { it as? JsonArray ?: throw error(key, "expected an array") }

        fun <E : RawEnum> enum(key: String, values: List<E>): E = enumOrNull(key, values) ?: throw error(key, "missing or null")
        fun <E : RawEnum> enumOrNull(key: String, values: List<E>): E? = stringOrNull(key)?.let { raw ->
            values.firstOrNull { it.raw == raw } ?: throw error(key, "unknown value \"$raw\"")
        }

        companion object {
            fun string(e: JsonElement, path: String): String {
                val p = e as? JsonPrimitive
                if (p == null || !p.isString) throw ContractDecodingException("$path: expected a string")
                return p.content
            }

            /** A JSON number with an integral value that fits an Int (`4` or `4.0`; not `"4"`, not `4.5`). */
            fun int(e: JsonElement, path: String): Int {
                val p = e as? JsonPrimitive
                if (p == null || p.isString || p is JsonNull) throw ContractDecodingException("$path: expected an integer")
                p.content.toIntOrNull()?.let { return it }
                val d = p.doubleOrNull
                if (d == null || d != kotlin.math.floor(d) || d < Int.MIN_VALUE || d > Int.MAX_VALUE) {
                    throw ContractDecodingException("$path: expected an integer, got ${p.content}")
                }
                return d.toInt()
            }

            fun double(e: JsonElement, path: String): Double {
                val p = e as? JsonPrimitive
                if (p == null || p.isString || p is JsonNull || p.booleanOrNull != null) throw ContractDecodingException("$path: expected a number")
                return p.doubleOrNull ?: throw ContractDecodingException("$path: expected a number")
            }

            fun bool(e: JsonElement, path: String): Boolean {
                val p = e as? JsonPrimitive
                if (p == null || p.isString) throw ContractDecodingException("$path: expected true or false")
                return p.booleanOrNull ?: throw ContractDecodingException("$path: expected true or false")
            }
        }
    }
}
