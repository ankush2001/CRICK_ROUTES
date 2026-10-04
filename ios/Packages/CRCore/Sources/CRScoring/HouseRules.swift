import Foundation

// Box cricket and house rules (Cycle 2 #6, contract v0.4). Everything here is optional and
// additive: a config without `format` or `houseRules` is a standard match and replays exactly
// as before.

/// The preset a match was set up from. A label and the source of defaults only: the rules
/// themselves are the config's fields and `HouseRules`, and every one stays editable.
public enum MatchFormat: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case standard, box, gully, custom

    public var id: String { rawValue }

    /// "Standard", "Box cricket", "Gully / tennis ball", "Custom".
    public var title: String {
        switch self {
        case .standard: "Standard"
        case .box: "Box cricket"
        case .gully: "Gully / tennis ball"
        case .custom: "Custom"
        }
    }
}

/// Where a ball hit in an enclosed (box, turf, net) ground.
public enum WallZone: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case sideWall, backWall, roof

    public var id: String { rawValue }

    /// "side wall", "back wall", "roof".
    public var name: String {
        switch self {
        case .sideWall: "side wall"
        case .backWall: "back wall"
        case .roof: "roof"
        }
    }

    /// "Side wall", "Back wall", "Roof".
    public var title: String { name.prefix(1).uppercased() + name.dropFirst() }
}

/// What hitting a wall or the roof is worth: fixed runs off the bat, or out (counted as caught).
public struct WallRule: Codable, Sendable, Hashable {
    /// Runs credited to the striker. Ignored when `out`.
    public var runs: Int
    /// The batter is out caught (credited to the bowler, no fielder).
    public var out: Bool

    public init(runs: Int = 0, out: Bool = false) {
        self.runs = runs
        self.out = out
    }

    public static func runs(_ n: Int) -> WallRule { WallRule(runs: n) }
    public static let out = WallRule(runs: 0, out: true)

    private enum CodingKeys: String, CodingKey { case runs, out }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        runs = try c.decodeIfPresent(Int.self, forKey: .runs) ?? 0
        out = try c.decodeIfPresent(Bool.self, forKey: .out) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(runs, forKey: .runs)
        try c.encode(out, forKey: .out)
    }
}

/// Rules beyond standard limited-overs cricket. Balls per over, overs per bowler, players per
/// side and runs per wide or no-ball are `MatchConfig` fields already; these are the rest.
///
/// JSON (`config.houseRules`, omitted for a standard match): every key written, `null` for a
/// wall without a rule; decoders accept omitted keys with the defaults below.
public struct HouseRules: Codable, Sendable, Hashable {
    /// The last batter bats on alone: no non-striker, they keep strike, and the side is all out
    /// at `playersPerSide` wickets instead of `playersPerSide - 1`.
    public var lastManStanding: Bool
    public var sideWall: WallRule?
    public var backWall: WallRule?
    public var roof: WallRule?
    /// `false`: a no-ball counts as one of the over's balls (it isn't bowled again). The
    /// penalty, the free hit and "only run out" still apply.
    public var rebowlNoBalls: Bool
    /// The delivery after a no-ball is a free hit: the striker can only be run out (or
    /// obstructing the field). A wide on a free hit keeps it for the next ball.
    public var freeHit: Bool
    /// A batter who reaches this many runs retires not out, if someone else is left to bat.
    public var retireAt: Int?
    /// Retired batters may bat again once everyone else has batted.
    public var retiredCanReturn: Bool

    public init(lastManStanding: Bool = false, sideWall: WallRule? = nil, backWall: WallRule? = nil, roof: WallRule? = nil,
                rebowlNoBalls: Bool = true, freeHit: Bool = false, retireAt: Int? = nil, retiredCanReturn: Bool = false) {
        self.lastManStanding = lastManStanding
        self.sideWall = sideWall
        self.backWall = backWall
        self.roof = roof
        self.rebowlNoBalls = rebowlNoBalls
        self.freeHit = freeHit
        self.retireAt = retireAt
        self.retiredCanReturn = retiredCanReturn
    }

    /// The rule for a wall, if the match has one.
    public func wall(_ zone: WallZone) -> WallRule? {
        switch zone {
        case .sideWall: sideWall
        case .backWall: backWall
        case .roof: roof
        }
    }

    public mutating func setWall(_ zone: WallZone, _ rule: WallRule?) {
        switch zone {
        case .sideWall: sideWall = rule
        case .backWall: backWall = rule
        case .roof: roof = rule
        }
    }

    /// The walls with a rule, in `WallZone` order (the scoring pad's quick keys).
    public var walls: [(zone: WallZone, rule: WallRule)] {
        WallZone.allCases.compactMap { zone in wall(zone).map { (zone, $0) } }
    }

    /// Any rule differs from standard cricket.
    public var isActive: Bool { self != HouseRules() }

    private enum CodingKeys: String, CodingKey {
        case lastManStanding, sideWall, backWall, roof, rebowlNoBalls, freeHit, retireAt, retiredCanReturn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lastManStanding = try c.decodeIfPresent(Bool.self, forKey: .lastManStanding) ?? false
        sideWall = try c.decodeIfPresent(WallRule.self, forKey: .sideWall)
        backWall = try c.decodeIfPresent(WallRule.self, forKey: .backWall)
        roof = try c.decodeIfPresent(WallRule.self, forKey: .roof)
        rebowlNoBalls = try c.decodeIfPresent(Bool.self, forKey: .rebowlNoBalls) ?? true
        freeHit = try c.decodeIfPresent(Bool.self, forKey: .freeHit) ?? false
        retireAt = try c.decodeIfPresent(Int.self, forKey: .retireAt)
        retiredCanReturn = try c.decodeIfPresent(Bool.self, forKey: .retiredCanReturn) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(lastManStanding, forKey: .lastManStanding)
        try c.encode(sideWall, forKey: .sideWall)
        try c.encode(backWall, forKey: .backWall)
        try c.encode(roof, forKey: .roof)
        try c.encode(rebowlNoBalls, forKey: .rebowlNoBalls)
        try c.encode(freeHit, forKey: .freeHit)
        try c.encode(retireAt, forKey: .retireAt)
        try c.encode(retiredCanReturn, forKey: .retiredCanReturn)
    }
}

// MARK: - Presets

/// The defaults a format preset fills in on the setup screen. Every value stays editable.
public struct FormatPreset: Sendable, Hashable {
    public var format: MatchFormat
    public var oversPerInnings: Int
    public var ballsPerOver: Int
    public var playersPerSide: Int
    public var maxOversPerBowler: Int?
    public var wideRuns: Int
    public var noBallRuns: Int
    public var houseRules: HouseRules?

    public init(format: MatchFormat, oversPerInnings: Int, ballsPerOver: Int = 6, playersPerSide: Int, maxOversPerBowler: Int?,
                wideRuns: Int = 1, noBallRuns: Int = 1, houseRules: HouseRules? = nil) {
        self.format = format
        self.oversPerInnings = oversPerInnings
        self.ballsPerOver = ballsPerOver
        self.playersPerSide = playersPerSide
        self.maxOversPerBowler = maxOversPerBowler
        self.wideRuns = wideRuns
        self.noBallRuns = noBallRuns
        self.houseRules = houseRules
    }
}

extension MatchFormat {
    /// Sensible defaults for the preset (docs/SCORING.md §9). `custom` starts from standard.
    public var preset: FormatPreset {
        switch self {
        case .standard, .custom:
            FormatPreset(format: self, oversPerInnings: 20, playersPerSide: 11, maxOversPerBowler: 4)
        case .box:
            // A 6-over turf game, 6 a side, walls and a net roof.
            FormatPreset(format: .box, oversPerInnings: 6, playersPerSide: 6, maxOversPerBowler: 2,
                         houseRules: HouseRules(lastManStanding: true, sideWall: .runs(1), backWall: .runs(2), roof: .out,
                                                freeHit: true))
        case .gully:
            // Street or tennis-ball cricket: short, last man stands, big hitters retire.
            FormatPreset(format: .gully, oversPerInnings: 5, playersPerSide: 8, maxOversPerBowler: 2,
                         houseRules: HouseRules(lastManStanding: true, retireAt: 25, retiredCanReturn: true))
        }
    }
}

// MARK: - Tagging and the header line

extension MatchConfig {
    /// Played under house rules: a box or gully preset, or any active house rule. Career stats
    /// and leaderboards keep these apart from standard cricket by default (`StatsFormatFilter`).
    /// Balls per over, overs per bowler, players per side and wide/no-ball runs alone don't tag a
    /// match: they existed before v0.4, and matches scored then stay standard.
    public var usesHouseRules: Bool {
        switch format {
        case .box?, .gully?: true
        default: houseRules?.isActive == true
        }
    }

    /// The rules, in plain words, for the scorecard header: "Box cricket", "6 a side",
    /// "2 overs per bowler", "last man standing", "side wall +1", "roof = out", "free hit"…
    /// Empty for a standard match.
    public var houseRuleItems: [String] {
        guard usesHouseRules else { return [] }
        var items: [String] = []
        if let format, format != .standard, format != .custom { items.append(format.title) }
        let rules = houseRules ?? HouseRules()
        if playersPerSide != 11 { items.append("\(playersPerSide) a side") }
        if ballsPerOver != 6 { items.append("\(ballsPerOver)-ball overs") }
        if let max = maxOversPerBowler { items.append("\(max) \(max == 1 ? "over" : "overs") per bowler") }
        if rules.lastManStanding { items.append("last man standing") }
        for (zone, rule) in rules.walls {
            items.append(rule.out ? "\(zone.name) = out" : "\(zone.name) +\(rule.runs)")
        }
        if wideRuns != 1 { items.append("wide = \(wideRuns)") }
        if noBallRuns != 1 { items.append("no-ball = \(noBallRuns)") }
        if !rules.rebowlNoBalls { items.append("no-balls not re-bowled") }
        if rules.freeHit { items.append("free hit") }
        if let cap = rules.retireAt { items.append("retire at \(cap)\(rules.retiredCanReturn ? " (can return)" : "")") }
        return items
    }

    /// "House rules: Box cricket · 6 a side · last man standing · roof = out", or nil for a
    /// standard match. Shown on the scorecard, the share card and the PDF/CSV export.
    public var houseRulesSummary: String? {
        let items = houseRuleItems
        return items.isEmpty ? nil : "House rules: " + items.joined(separator: " · ")
    }

    /// The configured wall rule, if any.
    public func wallRule(_ zone: WallZone) -> WallRule? { houseRules?.wall(zone) }

    /// The ball the scoring pad records for a wall or roof hit: the fixed runs, or out caught
    /// (not out, 0 runs, on a free hit). Nil when the match has no rule for it.
    public func wallBall(_ zone: WallZone, striker: PlayerID, freeHit: Bool = false) -> BallEvent? {
        guard let rule = wallRule(zone) else { return nil }
        if rule.out {
            return freeHit ? BallEvent(wall: zone) : BallEvent(wicket: Wicket(kind: .caught, batter: striker), wall: zone)
        }
        return BallEvent(batRuns: rule.runs, wall: zone)
    }

    /// Why a bowler can't take the ball under the overs-per-bowler cap, in words for the scorer.
    public func overLimitMessage(bowler name: String) -> String {
        guard let max = maxOversPerBowler else { return "\(name) can't bowl any more overs." }
        let overs = "\(max) \(max == 1 ? "over" : "overs")"
        return "\(name) has bowled all \(overs). Each bowler can bowl at most \(overs) in this match. Pick someone else."
    }
}

// MARK: - Stats separation

/// Which matches career stats and leaderboards count. Standard cricket is never mixed with
/// house-rule matches silently: `.standardOnly` is the default everywhere.
public enum StatsFormatFilter: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case standardOnly, houseRules, all

    public static let `default`: StatsFormatFilter = .standardOnly

    public var id: String { rawValue }

    /// "Standard only", "Box and house rules", "All".
    public var title: String {
        switch self {
        case .standardOnly: "Standard only"
        case .houseRules: "Box and house rules"
        case .all: "All"
        }
    }

    public func includes(_ config: MatchConfig) -> Bool {
        switch self {
        case .standardOnly: !config.usesHouseRules
        case .houseRules: config.usesHouseRules
        case .all: true
        }
    }

    public func includes(_ match: Match) -> Bool { includes(match.config) }

    /// The matches this filter counts, in their original order.
    public func apply(_ matches: [Match]) -> [Match] {
        self == .all ? matches : matches.filter(includes)
    }
}
