import Foundation
import CRContract

public enum PlayerRole: String, Codable, Sendable, CaseIterable { case batter, bowler, allRounder, wicketKeeper }
public enum BowlingStyle: String, Codable, Sendable, CaseIterable { case pace, spin, none }

/// A player as known to the scorer. Only `id` and `name` are needed; the rest is optional
/// so casual matches can start with "Batter 3" and fill details in later.
public struct ScoringPlayer: Codable, Sendable, Identifiable, Hashable {
    public var id: PlayerID
    public var name: String
    public var role: PlayerRole?
    /// Encodes with the analysis contract's raw values (`"RIGHT"`, `"LEFT"`).
    public var battingHand: BattingHand?
    public var bowlingStyle: BowlingStyle?

    public init(id: PlayerID, name: String, role: PlayerRole? = nil,
                battingHand: BattingHand? = nil, bowlingStyle: BowlingStyle? = nil) {
        self.id = id
        self.name = name
        self.role = role
        self.battingHand = battingHand
        self.bowlingStyle = bowlingStyle
    }
}

/// A side. `playerIDs` is the squad for this match; batters and bowlers must come from it.
public struct ScoringTeam: Codable, Sendable, Identifiable, Hashable {
    public var id: TeamID
    public var name: String
    public var shortName: String
    public var colorHex: String
    public var playerIDs: [PlayerID]

    public init(id: TeamID, name: String, shortName: String, colorHex: String, playerIDs: [PlayerID]) {
        self.id = id
        self.name = name
        self.shortName = shortName
        self.colorHex = colorHex
        self.playerIDs = playerIDs
    }
}

/// Fixed rules of one limited-overs match.
///
/// JSON: `date` is an ISO 8601 string; `ballsPerOver`, `wideRuns` and `noBallRuns` may be
/// omitted (defaults 6, 1, 1); `maxOversPerBowler` and `venue` may be omitted or `null`.
/// `ownerAccountID` and `scorerAccountIDs` (roles, v0.2) and `format` and `houseRules` (box
/// cricket and house rules, v0.4) are written only when set.
public struct MatchConfig: Codable, Sendable, Hashable {
    public var id: String
    public var teamA: TeamID
    public var teamB: TeamID
    /// e.g. 20.
    public var oversPerInnings: Int
    public var ballsPerOver: Int = 6
    /// The innings is all out at `playersPerSide - 1` wickets.
    public var playersPerSide: Int
    /// `nil` = no limit.
    public var maxOversPerBowler: Int?
    public var wideRuns: Int = 1
    public var noBallRuns: Int = 1
    public var date: Date
    public var venue: String?
    /// The account that created the match (roles; nil for matches from before accounts).
    public var ownerAccountID: String?
    /// Accounts allowed to record balls. nil or empty = anyone on the phone holding the match.
    public var scorerAccountIDs: [String]?
    /// The setup preset (v0.4). nil = standard, as for every match before v0.4.
    public var format: MatchFormat?
    /// Box cricket and house rules (v0.4). nil = standard cricket.
    public var houseRules: HouseRules?

    public init(id: String, teamA: TeamID, teamB: TeamID, oversPerInnings: Int, ballsPerOver: Int = 6,
                playersPerSide: Int, maxOversPerBowler: Int? = nil, wideRuns: Int = 1, noBallRuns: Int = 1,
                date: Date = Date(), venue: String? = nil, ownerAccountID: String? = nil, scorerAccountIDs: [String]? = nil,
                format: MatchFormat? = nil, houseRules: HouseRules? = nil) {
        self.id = id
        self.teamA = teamA
        self.teamB = teamB
        self.oversPerInnings = oversPerInnings
        self.ballsPerOver = ballsPerOver
        self.playersPerSide = playersPerSide
        self.maxOversPerBowler = maxOversPerBowler
        self.wideRuns = wideRuns
        self.noBallRuns = noBallRuns
        self.date = date
        self.venue = venue
        self.ownerAccountID = ownerAccountID
        self.scorerAccountIDs = scorerAccountIDs
        self.format = format
        self.houseRules = houseRules
    }

    /// Legal balls available in one innings.
    public var ballsPerInnings: Int { oversPerInnings * ballsPerOver }

    /// Whether `accountID` may record balls. Open when no scorers are listed; a nil account
    /// (signed out, or accounts not available) isn't restricted either: V1 can't verify
    /// anyone, so the list only decides between known accounts on this phone.
    public func canScore(accountID: String?) -> Bool {
        guard let accountID, let scorers = scorerAccountIDs, !scorers.isEmpty else { return true }
        return scorers.contains(accountID)
    }

    private enum CodingKeys: String, CodingKey {
        case id, teamA, teamB, oversPerInnings, ballsPerOver, playersPerSide, maxOversPerBowler
        case wideRuns, noBallRuns, date, venue, ownerAccountID, scorerAccountIDs, format, houseRules
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        teamA = try c.decode(TeamID.self, forKey: .teamA)
        teamB = try c.decode(TeamID.self, forKey: .teamB)
        oversPerInnings = try c.decode(Int.self, forKey: .oversPerInnings)
        ballsPerOver = try c.decodeIfPresent(Int.self, forKey: .ballsPerOver) ?? 6
        playersPerSide = try c.decode(Int.self, forKey: .playersPerSide)
        maxOversPerBowler = try c.decodeIfPresent(Int.self, forKey: .maxOversPerBowler)
        wideRuns = try c.decodeIfPresent(Int.self, forKey: .wideRuns) ?? 1
        noBallRuns = try c.decodeIfPresent(Int.self, forKey: .noBallRuns) ?? 1
        let raw = try c.decode(String.self, forKey: .date)
        guard let parsed = ISO8601.parse(raw) else {
            throw DecodingError.dataCorruptedError(forKey: .date, in: c, debugDescription: "Expected an ISO 8601 date, got \(raw)")
        }
        date = parsed
        venue = try c.decodeIfPresent(String.self, forKey: .venue)
        ownerAccountID = try c.decodeIfPresent(String.self, forKey: .ownerAccountID)
        scorerAccountIDs = try c.decodeIfPresent([String].self, forKey: .scorerAccountIDs)
        format = try c.decodeIfPresent(MatchFormat.self, forKey: .format)
        houseRules = try c.decodeIfPresent(HouseRules.self, forKey: .houseRules)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(teamA, forKey: .teamA)
        try c.encode(teamB, forKey: .teamB)
        try c.encode(oversPerInnings, forKey: .oversPerInnings)
        try c.encode(ballsPerOver, forKey: .ballsPerOver)
        try c.encode(playersPerSide, forKey: .playersPerSide)
        try c.encode(maxOversPerBowler, forKey: .maxOversPerBowler)
        try c.encode(wideRuns, forKey: .wideRuns)
        try c.encode(noBallRuns, forKey: .noBallRuns)
        try c.encode(ISO8601.format(date), forKey: .date)
        try c.encode(venue, forKey: .venue)
        try c.encodeIfPresent(ownerAccountID, forKey: .ownerAccountID)
        try c.encodeIfPresent(scorerAccountIDs, forKey: .scorerAccountIDs)
        try c.encodeIfPresent(format, forKey: .format)
        try c.encodeIfPresent(houseRules, forKey: .houseRules)
    }
}

/// ISO 8601 dates independent of the encoder's `dateEncodingStrategy`, so the JSON is the
/// same on every platform.
enum ISO8601 {
    static func format(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle())
    }

    static func parse(_ string: String) -> Date? {
        if let d = try? Date(string, strategy: Date.ISO8601FormatStyle()) { return d }
        return try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }
}
