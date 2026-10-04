import Foundation

/// What one phone can hand another through a QR code (or a pasted link): a team roster, a
/// read-only match snapshot, or a match with scoring rights (handover).
///
/// Wire format (docs/SOCIAL.md, contract/scoring/README.md "Share codes"):
/// `crickroutes://import?v=1&k=<team|match|handover>&d=<base64url(zlib(JSON))>&c=<crc32>`
/// where the CRC-32 (8 lowercase hex digits) covers `"<v>|<k>|<d>"`. Phone numbers are never
/// part of a payload: `ScoringPlayer` has no phone field, and the app keeps numbers elsewhere.
public enum SharePayload: Sendable {
    case team(TeamShare)
    /// A read-only snapshot: the receiver sees the scorecard but can't score it.
    case match(Match)
    /// The match plus scoring rights: the receiver becomes the scorer.
    case handover(Match, HandoverInfo)

    public var kind: ShareKind {
        switch self {
        case .team: .team
        case .match: .match
        case .handover: .handover
        }
    }
}

public enum ShareKind: String, Sendable, CaseIterable, Identifiable {
    case team, match, handover
    public var id: String { rawValue }
}

/// A team and its players, in batting order.
public struct TeamShare: Codable, Sendable, Hashable {
    public var team: ScoringTeam
    public var players: [ScoringPlayer]

    /// Keeps only the team's own players, in its batting order.
    public init(team: ScoringTeam, players: [ScoringPlayer]) {
        self.team = team
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.players = team.playerIDs.compactMap { byID[$0] }
    }
}

public struct HandoverInfo: Codable, Sendable, Hashable {
    /// The scorer handing over (nil when signed out or before accounts).
    public var fromAccountID: String?
    public var issuedAt: Date

    public init(fromAccountID: String?, issuedAt: Date = Date()) {
        self.fromAccountID = fromAccountID
        self.issuedAt = issuedAt
    }

    private enum CodingKeys: String, CodingKey { case fromAccountID, issuedAt }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fromAccountID = try c.decodeIfPresent(String.self, forKey: .fromAccountID)
        let raw = try c.decode(String.self, forKey: .issuedAt)
        guard let d = ISO8601.parse(raw) else {
            throw DecodingError.dataCorruptedError(forKey: .issuedAt, in: c, debugDescription: "Expected an ISO 8601 date")
        }
        issuedAt = d
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(fromAccountID, forKey: .fromAccountID)
        try c.encode(ISO8601.format(issuedAt), forKey: .issuedAt)
    }
}

public enum ShareCodeError: Error, Equatable, Sendable {
    /// Not a Crick Routes code at all (another app's QR, a web link…).
    case notACrickRoutesCode
    /// Looks like ours but is incomplete or damaged.
    case malformed
    /// The data doesn't match its checksum (a misread or edited code).
    case checksumMismatch
    /// Made by a newer (or unknown) format version.
    case unsupportedVersion(Int)
    case unknownKind(String)
    /// The code is longer than `limit` characters (one QR code's capacity).
    case tooLarge(length: Int, limit: Int)
    /// The match can't be written compactly (its events don't belong to its two teams).
    case unencodable
}

public enum ShareCode {
    public static let version = 1
    public static let prefix = "crickroutes://import?"
    /// Characters one QR code holds in byte mode at error correction L (version 40).
    public static let qrCapacity = 2953
    /// Pasted codes longer than this are rejected before decompressing.
    public static let maxPasteLength = 400_000
    /// Decompressed payloads larger than this are rejected.
    public static let maxBodyBytes = 4_000_000

    /// The share code for `payload`. Throws `.tooLarge` if it's longer than `maxLength`
    /// (pass nil to allow any length, e.g. for a link shared as text).
    public static func encode(_ payload: SharePayload, maxLength: Int? = qrCapacity) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json: Data = switch payload {
        case let .team(share): try encoder.encode(share)
        case let .match(match): try encoder.encode(try CompactMatch(match, handover: nil))
        case let .handover(match, info): try encoder.encode(try CompactMatch(match, handover: info))
        }
        guard let compressed = try? (json as NSData).compressed(using: .zlib) as Data else { throw ShareCodeError.unencodable }
        let d = base64URL(compressed)
        let k = payload.kind.rawValue
        let code = "\(prefix)v=\(version)&k=\(k)&d=\(d)&c=\(checksum(version: version, kind: k, data: d))"
        if let maxLength, code.utf8.count > maxLength { throw ShareCodeError.tooLarge(length: code.utf8.count, limit: maxLength) }
        return code
    }

    /// Decodes a scanned or pasted code (surrounding whitespace ignored).
    public static func decode(_ text: String) throws -> SharePayload {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix(prefix) else { throw ShareCodeError.notACrickRoutesCode }
        guard text.utf8.count <= maxPasteLength else { throw ShareCodeError.tooLarge(length: text.utf8.count, limit: maxPasteLength) }
        var fields: [String: String] = [:]
        for pair in text.dropFirst(prefix.count).split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { throw ShareCodeError.malformed }
            fields[String(kv[0])] = String(kv[1])
        }
        guard let vRaw = fields["v"], let v = Int(vRaw) else { throw ShareCodeError.malformed }
        guard v == version else { throw ShareCodeError.unsupportedVersion(v) }
        guard let k = fields["k"], let d = fields["d"], let c = fields["c"] else { throw ShareCodeError.malformed }
        guard c.lowercased() == checksum(version: v, kind: k, data: d) else { throw ShareCodeError.checksumMismatch }
        guard let kind = ShareKind(rawValue: k) else { throw ShareCodeError.unknownKind(k) }
        guard let compressed = fromBase64URL(d),
              let json = try? (compressed as NSData).decompressed(using: .zlib) as Data,
              json.count <= maxBodyBytes else { throw ShareCodeError.malformed }
        do {
            switch kind {
            case .team:
                return .team(try JSONDecoder().decode(TeamShare.self, from: json))
            case .match, .handover:
                let compact = try JSONDecoder().decode(CompactMatch.self, from: json)
                let match = try compact.match()
                if kind == .match { return .match(match) }
                guard let info = compact.handover else { throw ShareCodeError.malformed }
                return .handover(match, info)
            }
        } catch let error as ShareCodeError {
            throw error
        } catch {
            throw ShareCodeError.malformed
        }
    }

    // MARK: Checksum and base64url

    static func checksum(version: Int, kind: String, data: String) -> String {
        String(format: "%08x", crc32(Data("\(version)|\(kind)|\(data)".utf8)))
    }

    private static let crcTable: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    /// CRC-32 (IEEE 802.3, as zip/PNG).
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data { crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFF_FFFF
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func fromBase64URL(_ string: String) -> Data? {
        var s = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        return Data(base64Encoded: s)
    }
}

// MARK: - Compact match

/// A match with its events as short tokens instead of JSON objects, so a whole T20 fits in
/// one QR code. Players in tokens are indexes into `ids`; teams are `a`/`b` (teamA/teamB).
///
/// Tokens (space-separated):
/// - `Tat`/`Tal` toss won by team a/b, chose to bat (`t`) or bowl (`l`)
/// - `Sa3,4,9` start of innings: batting team, striker, non-striker, bowler
/// - `B<runs>` a ball, then optionally `x<w|n|b|l><extraRuns>` (wide, no-ball, bye, leg bye),
///   `!` (boundary), `W<kind><batter>[,<fielder>]`, `@<angle>,<i|o|b>[,<type>]` (shot) and
///   `#<s|k|r>` (house rules, v0.4: hit the side wall, back wall or roof)
/// - `N3` new batter, `O9` new bowler, `R3` retired hurt, `X` swap strike, `E` end innings
/// - `C<base64url(JSON)>` a correction (v0.3): its JSON fields as in the match file
struct CompactMatch: Codable {
    var config: MatchConfig
    var teams: [ScoringTeam]
    var players: [ScoringPlayer]
    var ids: [PlayerID]
    var ev: String
    var handover: HandoverInfo?

    init(_ match: Match, handover: HandoverInfo?) throws {
        config = match.config
        teams = match.teams
        players = match.players
        self.handover = handover
        var ids: [PlayerID] = []
        var index: [PlayerID: Int] = [:]
        func ref(_ p: PlayerID) -> String {
            if let i = index[p] { return String(i) }
            index[p] = ids.count
            ids.append(p)
            return String(ids.count - 1)
        }
        let a = match.config.teamA, b = match.config.teamB
        func team(_ t: TeamID) throws -> String {
            if t == a { return "a" }
            if t == b { return "b" }
            throw ShareCodeError.unencodable
        }
        var tokens: [String] = []
        for event in match.events {
            switch event {
            case let .toss(winner, decision):
                tokens.append("T\(try team(winner))\(decision == .bat ? "t" : "l")")
            case let .startInnings(batting, striker, nonStriker, bowler):
                tokens.append("S\(try team(batting))\(ref(striker)),\(ref(nonStriker)),\(ref(bowler))")
            case let .ball(ball):
                var t = "B\(ball.batRuns)"
                if let extra = ball.extra { t += "x\(Self.extraCode[extra]!)\(ball.extraRuns)" }
                else if ball.extraRuns != 0 { t += "x-\(ball.extraRuns)" }
                if ball.isBoundary { t += "!" }
                if let w = ball.wicket {
                    t += "W\(Self.dismissalCode[w.kind]!)\(ref(w.batter))"
                    if let f = w.fielder { t += ",\(ref(f))" }
                }
                if let s = ball.shot {
                    t += "@\(s.angleDeg),\(Self.distanceCode[s.distance]!)"
                    if let type = s.type { t += ",\(Self.shotCode[type]!)" }
                }
                if let wall = ball.wall { t += "#\(Self.wallCode[wall]!)" }
                tokens.append(t)
            case let .newBatter(p): tokens.append("N\(ref(p))")
            case let .newBowler(p): tokens.append("O\(ref(p))")
            case let .retiredHurt(p): tokens.append("R\(ref(p))")
            case .swapStrike: tokens.append("X")
            case .endInnings: tokens.append("E")
            case let .correction(correction):
                let json = try JSONEncoder().encode(correction)
                tokens.append("C" + ShareCode.base64URL(json))
            }
        }
        self.ids = ids
        ev = tokens.joined(separator: " ")
    }

    /// Rebuilds the match. Events are restored as recorded, then checked by replaying them.
    func match() throws -> Match {
        let events = try ev.split(separator: " ").map { try event(Substring($0)) }
        do {
            return try Match(config: config, teams: teams, players: players, recording: events)
        } catch {
            throw ShareCodeError.malformed
        }
    }

    private func event(_ token: Substring) throws -> MatchEvent {
        var s = Scanner(token)
        let head = try s.char()
        switch head {
        case "T":
            let t = try team(s.char())
            let d = try s.char()
            guard d == "t" || d == "l", s.isAtEnd else { throw ShareCodeError.malformed }
            return .toss(winner: t, decision: d == "t" ? .bat : .bowl)
        case "S":
            let t = try team(s.char())
            let striker = try player(s.int()); try s.expect(",")
            let non = try player(s.int()); try s.expect(",")
            let bowler = try player(s.int())
            guard s.isAtEnd else { throw ShareCodeError.malformed }
            return .startInnings(batting: t, striker: striker, nonStriker: non, bowler: bowler)
        case "B":
            var ball = BallEvent(batRuns: try s.int())
            while !s.isAtEnd {
                switch try s.char() {
                case "x":
                    if s.peek == "-" {
                        _ = try s.char()
                        ball.extraRuns = try s.int()
                    } else {
                        let code = try s.char()
                        guard let kind = Self.extraCode.first(where: { $0.value == code })?.key else { throw ShareCodeError.malformed }
                        ball.extra = kind
                        ball.extraRuns = try s.int()
                    }
                case "!": ball.isBoundary = true
                case "W":
                    let code = try s.char()
                    guard let kind = Self.dismissalCode.first(where: { $0.value == code })?.key else { throw ShareCodeError.malformed }
                    let batter = try player(s.int())
                    var fielder: PlayerID?
                    if s.peek == "," { _ = try s.char(); fielder = try player(s.int()) }
                    ball.wicket = Wicket(kind: kind, batter: batter, fielder: fielder)
                case "@":
                    let angle = try s.int(); try s.expect(",")
                    let dc = try s.char()
                    guard let distance = Self.distanceCode.first(where: { $0.value == dc })?.key else { throw ShareCodeError.malformed }
                    var type: StrokeType?
                    if s.peek == "," {
                        _ = try s.char()
                        let code = String([try s.char(), try s.char()])
                        type = Self.shotCode.first(where: { $0.value == code })?.key ?? .other
                    }
                    ball.shot = ShotPlacement(angleDeg: angle, distance: distance, type: type)
                case "#":
                    let code = try s.char()
                    guard let wall = Self.wallCode.first(where: { $0.value == code })?.key else { throw ShareCodeError.malformed }
                    ball.wall = wall
                default:
                    throw ShareCodeError.malformed
                }
            }
            return .ball(ball)
        case "N", "O", "R":
            let p = try player(s.int())
            guard s.isAtEnd else { throw ShareCodeError.malformed }
            return head == "N" ? .newBatter(p) : head == "O" ? .newBowler(p) : .retiredHurt(p)
        case "X", "E":
            guard s.isAtEnd else { throw ShareCodeError.malformed }
            return head == "X" ? .swapStrike : .endInnings
        case "C":
            guard let data = ShareCode.fromBase64URL(String(token.dropFirst())),
                  let correction = try? JSONDecoder().decode(Correction.self, from: data) else { throw ShareCodeError.malformed }
            return .correction(correction)
        default:
            throw ShareCodeError.malformed
        }
    }

    private func team(_ c: Character) throws -> TeamID {
        switch c {
        case "a": config.teamA
        case "b": config.teamB
        default: throw ShareCodeError.malformed
        }
    }

    private func player(_ i: Int) throws -> PlayerID {
        guard ids.indices.contains(i) else { throw ShareCodeError.malformed }
        return ids[i]
    }

    static let extraCode: [ExtraKind: Character] = [.wide: "w", .noBall: "n", .bye: "b", .legBye: "l"]
    /// House rules (v0.4): side wall, back wall, roof.
    static let wallCode: [WallZone: Character] = [.sideWall: "s", .backWall: "k", .roof: "r"]
    static let dismissalCode: [DismissalKind: Character] = [
        .bowled: "b", .caught: "c", .lbw: "l", .runOut: "r", .stumped: "s", .hitWicket: "h", .retiredOut: "o", .obstructingField: "f",
    ]
    static let distanceCode: [ShotDistance: Character] = [.inner: "i", .outer: "o", .boundary: "b"]
    static let shotCode: [StrokeType: String] = [
        .drive: "dr", .cut: "ct", .pull: "pu", .hook: "hk", .flick: "fl", .glance: "gl", .sweep: "sw",
        .reverseSweep: "rs", .loft: "lo", .defence: "de", .edge: "ed", .other: "ot",
    ]

    /// Tiny cursor over one token.
    private struct Scanner {
        private let chars: [Character]
        private var i = 0
        init(_ s: Substring) { chars = Array(s) }
        var isAtEnd: Bool { i >= chars.count }
        var peek: Character? { isAtEnd ? nil : chars[i] }

        mutating func char() throws -> Character {
            guard !isAtEnd else { throw ShareCodeError.malformed }
            defer { i += 1 }
            return chars[i]
        }

        mutating func expect(_ c: Character) throws {
            guard try char() == c else { throw ShareCodeError.malformed }
        }

        /// An optionally negative decimal integer.
        mutating func int() throws -> Int {
            var digits = ""
            if peek == "-" { digits.append(try char()) }
            while let c = peek, c.isASCII, c.isNumber { digits.append(try char()); if digits.count > 9 { break } }
            guard let n = Int(digits) else { throw ShareCodeError.malformed }
            return n
        }
    }
}

// MARK: - Importing a team

/// How a scanned team lands in this phone's roster.
public struct TeamImportPlan: Sendable, Hashable {
    /// The team to save (new, or the merge target with players appended).
    public var team: ScoringTeam
    /// Players to add to the roster (not already on this phone).
    public var newPlayers: [ScoringPlayer]
    /// Scanned players matched to someone already on this phone: scanned id → roster id.
    public var matched: [PlayerID: PlayerID]
}

extension TeamShare {
    public enum ImportMode: Sendable, Hashable {
        case newTeam
        case merge(into: TeamID)
    }

    /// Plans an import without touching anything.
    ///
    /// A scanned player is the same person as a roster player with the same id (a team shared
    /// before), or, when merging, a player in the target team with the same name (ignoring
    /// case and spaces). Everyone else is added as a new player, keeping the scanned id so
    /// later match snapshots of this team link to them.
    public func plan(_ mode: ImportMode, roster: [ScoringPlayer], teams: [ScoringTeam], newTeamID: () -> TeamID) -> TeamImportPlan {
        let rosterIDs = Set(roster.map(\.id))
        let target: ScoringTeam? = if case let .merge(id) = mode { teams.first { $0.id == id } } else { nil }
        let targetByName: [String: PlayerID] = Dictionary(
            (target?.playerIDs ?? []).compactMap { id in roster.first { $0.id == id }.map { (Self.key($0.name), id) } },
            uniquingKeysWith: { a, _ in a })

        var matched: [PlayerID: PlayerID] = [:]
        var newPlayers: [ScoringPlayer] = []
        var order: [PlayerID] = []
        for p in players {
            if rosterIDs.contains(p.id) {
                matched[p.id] = p.id
                order.append(p.id)
            } else if let existing = targetByName[Self.key(p.name)] {
                matched[p.id] = existing
                order.append(existing)
            } else {
                newPlayers.append(p)
                order.append(p.id)
            }
        }

        var team: ScoringTeam
        if let target {
            team = target
            for id in order where !team.playerIDs.contains(id) { team.playerIDs.append(id) }
        } else {
            team = self.team
            if teams.contains(where: { $0.id == team.id }) { team.id = newTeamID() }
            team.playerIDs = order.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }
        return TeamImportPlan(team: team, newPlayers: newPlayers, matched: matched)
    }

    private static func key(_ name: String) -> String {
        name.lowercased().filter { !$0.isWhitespace }
    }
}
