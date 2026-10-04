import Foundation

public enum TossDecision: String, Codable, Sendable, CaseIterable { case bat, bowl }
public enum ExtraKind: String, Codable, Sendable, CaseIterable { case wide, noBall, bye, legBye }

public enum DismissalKind: String, Codable, Sendable, CaseIterable {
    case bowled, caught, lbw, runOut, stumped, hitWicket, retiredOut, obstructingField

    /// Bowled, caught, LBW, stumped and hit wicket count for the bowler (law 7).
    public var creditsBowler: Bool {
        switch self {
        case .bowled, .caught, .lbw, .stumped, .hitWicket: true
        case .runOut, .retiredOut, .obstructingField: false
        }
    }

    /// Whether the non-striker can be the batter out this way.
    public var canDismissNonStriker: Bool {
        switch self {
        case .runOut, .obstructingField, .retiredOut: true
        default: false
        }
    }
}

public struct Wicket: Codable, Sendable, Hashable {
    public var kind: DismissalKind
    /// Who is out (the non-striker is possible for run out, obstructing the field, retired out).
    public var batter: PlayerID
    /// Catcher / run-out fielder / keeper. Optional: scoring never blocks on it.
    public var fielder: PlayerID?

    public init(kind: DismissalKind, batter: PlayerID, fielder: PlayerID? = nil) {
        self.kind = kind
        self.batter = batter
        self.fielder = fielder
    }

    private enum CodingKeys: String, CodingKey { case kind, batter, fielder }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(DismissalKind.self, forKey: .kind)
        batter = try c.decode(PlayerID.self, forKey: .batter)
        fielder = try c.decodeIfPresent(PlayerID.self, forKey: .fielder)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(batter, forKey: .batter)
        try c.encode(fielder, forKey: .fielder)
    }
}

/// One delivery (or, with a `.retiredOut` wicket, a dead-ball retirement — see `isRetirement`).
public struct BallEvent: Codable, Sendable, Hashable {
    /// Runs credited to the striker (0 for byes, leg byes and wides).
    public var batRuns: Int
    public var extra: ExtraKind?
    /// Runs run on byes/leg byes, or extra runs on a wide/no-ball beyond the automatic penalty.
    public var extraRuns: Int
    /// `batRuns` 4 or 6 reached the rope.
    public var isBoundary: Bool
    public var wicket: Wicket?
    /// Where the ball went (optional annotation; never changes the score). Omitted from the
    /// JSON when nil, so logs without placements encode exactly as before.
    public var shot: ShotPlacement?
    /// House rules (v0.4): the ball hit a side wall, the back wall or the roof. `batRuns` are
    /// then the match's fixed runs for it (not run, so strike doesn't change), or it's out caught
    /// (`MatchConfig.wallBall`). Omitted from the JSON when nil.
    public var wall: WallZone?

    public init(batRuns: Int = 0, extra: ExtraKind? = nil, extraRuns: Int = 0, isBoundary: Bool = false, wicket: Wicket? = nil,
                shot: ShotPlacement? = nil, wall: WallZone? = nil) {
        self.batRuns = batRuns
        self.extra = extra
        self.extraRuns = extraRuns
        self.isBoundary = isBoundary
        self.wicket = wicket
        self.shot = shot
        self.wall = wall
    }

    /// Not a wide and not a no-ball (law 1).
    public var isLegal: Bool { extra != .wide && extra != .noBall }

    /// A `.retiredOut` wicket is recorded as a `.ball` but is not a delivery: no ball is
    /// counted, nothing is charged to the bowler and it is not part of any over.
    public var isRetirement: Bool { wicket?.kind == .retiredOut }

    /// Runs the batters physically ran: boundaries, wall and roof runs and the automatic penalty
    /// excluded (law 6).
    public var runsRun: Int { (isBoundary || wall != nil ? 0 : batRuns) + extraRuns }

    // MARK: Shorthands for the scoring pad and tests

    public static let dot = BallEvent()
    public static func runs(_ n: Int) -> BallEvent { BallEvent(batRuns: n) }
    public static let four = BallEvent(batRuns: 4, isBoundary: true)
    public static let six = BallEvent(batRuns: 6, isBoundary: true)
    /// A wide plus `ran` extra runs beyond the penalty.
    public static func wide(_ ran: Int = 0) -> BallEvent { BallEvent(extra: .wide, extraRuns: ran) }
    /// A no-ball; `batRuns` off the bat, `boundary` if they reached the rope.
    public static func noBall(bat: Int = 0, boundary: Bool = false, byes: Int = 0) -> BallEvent {
        BallEvent(batRuns: bat, extra: .noBall, extraRuns: byes, isBoundary: boundary)
    }
    public static func byes(_ n: Int) -> BallEvent { BallEvent(extra: .bye, extraRuns: n) }
    public static func legByes(_ n: Int) -> BallEvent { BallEvent(extra: .legBye, extraRuns: n) }
    public static func out(_ kind: DismissalKind, _ batter: PlayerID, fielder: PlayerID? = nil) -> BallEvent {
        BallEvent(wicket: Wicket(kind: kind, batter: batter, fielder: fielder))
    }

    // MARK: Codable — every key written (except `shot` and `wall`, only when present); decoding
    // accepts omitted keys with defaults.

    private enum CodingKeys: String, CodingKey { case batRuns, extra, extraRuns, isBoundary, wicket, shot, wall }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        batRuns = try c.decodeIfPresent(Int.self, forKey: .batRuns) ?? 0
        extra = try c.decodeIfPresent(ExtraKind.self, forKey: .extra)
        extraRuns = try c.decodeIfPresent(Int.self, forKey: .extraRuns) ?? 0
        isBoundary = try c.decodeIfPresent(Bool.self, forKey: .isBoundary) ?? false
        wicket = try c.decodeIfPresent(Wicket.self, forKey: .wicket)
        shot = try c.decodeIfPresent(ShotPlacement.self, forKey: .shot)
        wall = try c.decodeIfPresent(WallZone.self, forKey: .wall)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try encodeFields(into: &c)
    }

    func encodeFields<K: CodingKey>(into c: inout KeyedEncodingContainer<K>) throws {
        func key(_ k: CodingKeys) -> K { K(stringValue: k.stringValue)! }
        try c.encode(batRuns, forKey: key(.batRuns))
        try c.encode(extra, forKey: key(.extra))
        try c.encode(extraRuns, forKey: key(.extraRuns))
        try c.encode(isBoundary, forKey: key(.isBoundary))
        try c.encode(wicket, forKey: key(.wicket))
        try c.encodeIfPresent(shot, forKey: key(.shot))
        try c.encodeIfPresent(wall, forKey: key(.wall))
    }
}

/// Everything a scorer can record. The match state is always derived by replaying these.
///
/// JSON uses a `"type"` discriminator with flat fields, e.g.
/// `{"type":"ball","batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null}` or
/// `{"type":"newBowler","player":"p7"}` (see `contract/scoring/match.schema.json`).
public enum MatchEvent: Codable, Sendable, Hashable {
    case toss(winner: TeamID, decision: TossDecision)
    case startInnings(batting: TeamID, striker: PlayerID, nonStriker: PlayerID, bowler: PlayerID)
    case ball(BallEvent)
    case newBatter(PlayerID)
    case newBowler(PlayerID)
    /// Not out; in V1 the batter does not return.
    case retiredHurt(PlayerID)
    /// Manual correction of who is on strike (also moves a vacancy after a run out).
    case swapStrike
    /// Declared / abandoned.
    case endInnings
    /// A fix to something already recorded (contract v0.3). It is appended like any other
    /// event and references what it changes; nothing recorded before it is rewritten.
    /// Replay applies it (see `Correction`).
    case correction(Correction)

    /// The JSON `"type"` value.
    public var type: String {
        switch self {
        case .toss: "toss"
        case .startInnings: "startInnings"
        case .ball: "ball"
        case .newBatter: "newBatter"
        case .newBowler: "newBowler"
        case .retiredHurt: "retiredHurt"
        case .swapStrike: "swapStrike"
        case .endInnings: "endInnings"
        case .correction: "correction"
        }
    }

    /// Something that happened on the field (every event except a correction).
    public var isPlay: Bool {
        if case .correction = self { return false }
        return true
    }

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(_ s: String) { stringValue = s }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: Key("type"))
        switch type {
        case "toss":
            self = .toss(winner: try c.decode(TeamID.self, forKey: Key("winner")),
                         decision: try c.decode(TossDecision.self, forKey: Key("decision")))
        case "startInnings":
            self = .startInnings(batting: try c.decode(TeamID.self, forKey: Key("batting")),
                                 striker: try c.decode(PlayerID.self, forKey: Key("striker")),
                                 nonStriker: try c.decode(PlayerID.self, forKey: Key("nonStriker")),
                                 bowler: try c.decode(PlayerID.self, forKey: Key("bowler")))
        case "ball": self = .ball(try BallEvent(from: decoder))
        case "newBatter": self = .newBatter(try c.decode(PlayerID.self, forKey: Key("player")))
        case "newBowler": self = .newBowler(try c.decode(PlayerID.self, forKey: Key("player")))
        case "retiredHurt": self = .retiredHurt(try c.decode(PlayerID.self, forKey: Key("player")))
        case "swapStrike": self = .swapStrike
        case "endInnings": self = .endInnings
        case "correction": self = .correction(try Correction(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(forKey: Key("type"), in: c, debugDescription: "Unknown match event type \"\(type)\"")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(type, forKey: Key("type"))
        switch self {
        case let .toss(winner, decision):
            try c.encode(winner, forKey: Key("winner"))
            try c.encode(decision, forKey: Key("decision"))
        case let .startInnings(batting, striker, nonStriker, bowler):
            try c.encode(batting, forKey: Key("batting"))
            try c.encode(striker, forKey: Key("striker"))
            try c.encode(nonStriker, forKey: Key("nonStriker"))
            try c.encode(bowler, forKey: Key("bowler"))
        case let .ball(ball):
            try ball.encodeFields(into: &c)
        case let .newBatter(p), let .newBowler(p), let .retiredHurt(p):
            try c.encode(p, forKey: Key("player"))
        case .swapStrike, .endInnings:
            break
        case let .correction(correction):
            try correction.encodeFields(into: &c)
        }
    }
}
