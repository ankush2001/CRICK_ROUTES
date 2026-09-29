import Foundation
import CRScoring

// Pure helpers for the Teams tab. They only read engine output (match results, per-innings
// scorecard lines); career numbers always come from `CareerStats`. No SwiftUI, so they can be
// exercised from a test harness.

/// The curated team colours: distinct from each other and from the volt accent.
enum TeamPalette {
    struct Swatch: Hashable, Sendable {
        let name: String
        let hex: String
    }

    static let colors: [Swatch] = [
        Swatch(name: "Ember", hex: "#F97316"),
        Swatch(name: "Sky", hex: "#38BDF8"),
        Swatch(name: "Crimson", hex: "#EF4444"),
        Swatch(name: "Indigo", hex: "#818CF8"),
        Swatch(name: "Teal", hex: "#14B8A6"),
        Swatch(name: "Gold", hex: "#EAB308"),
        Swatch(name: "Rose", hex: "#F472B6"),
        Swatch(name: "Slate", hex: "#94A3B8"),
    ]

    /// The first colour not already used by `teams`, so a new team stands apart.
    static func suggestion(avoiding teams: [ScoringTeam]) -> Swatch {
        let used = Set(teams.map { $0.colorHex.uppercased() })
        return colors.first { !used.contains($0.hex.uppercased()) } ?? colors[teams.count % colors.count]
    }
}

enum TeamNaming {
    /// "Riverside Rangers" → "RR", "Strikers" → "STR", "Royal Challengers Bengaluru" → "RCB".
    /// Initials for several words (max 4), else the first three letters. Empty for no letters.
    static func suggestShortName(_ name: String) -> String {
        let words = name.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !words.isEmpty else { return "" }
        if words.count == 1 { return String(words[0].prefix(3)).uppercased() }
        return String(words.prefix(4).compactMap(\.first)).uppercased()
    }
}

/// A team's results in completed saved matches.
struct TeamRecord: Hashable, Sendable {
    var played = 0
    var won = 0
    var lost = 0
    /// Ties and no results.
    var drawn = 0

    /// "3 played · 2W 1L", "No completed matches".
    var summary: String {
        guard played > 0 else { return "No completed matches" }
        var parts = ["\(won)W", "\(lost)L"]
        if drawn > 0 { parts.append("\(drawn)T/NR") }
        return "\(played) played · " + parts.joined(separator: " ")
    }

    /// `state` replays a match; the app passes `ScoringStore.state(of:)` so replays are cached.
    static func of(_ team: TeamID, in matches: [Match],
                   state: (Match) -> MatchState? = { try? $0.state() }) -> TeamRecord {
        var r = TeamRecord()
        for match in matches where match.config.teamA == team || match.config.teamB == team {
            guard let result = state(match)?.result else { continue }
            r.played += 1
            if let winner = result.winner {
                if winner == team { r.won += 1 } else { r.lost += 1 }
            } else {
                r.drawn += 1
            }
        }
        return r
    }
}

/// One match of a player, read straight from that match's scorecard.
struct PlayerMatchLine: Identifiable, Sendable {
    let matchID: String
    let date: Date
    let title: String
    /// Opponent short name, when the player's side is known.
    let opponent: String?
    let batting: BatterLine?
    let bowling: BowlerLine?
    var id: String { matchID }

    /// "34*", "0", or nil when the player didn't bat.
    var scoreText: String? { batting.map { "\($0.runs)\($0.isOut ? "" : "*")" } }

    /// Every match the player appears in (squad, batting or bowling), oldest first.
    static func lines(for player: PlayerID, in matches: [Match],
                      state replay: (Match) -> MatchState? = { try? $0.state() }) -> [PlayerMatchLine] {
        matches
            .sorted { $0.config.date < $1.config.date }
            .compactMap { match in
                guard let state = replay(match) else { return nil }
                let ownTeam = match.teams.first { $0.playerIDs.contains(player) }
                let batting = state.innings.lazy.compactMap { $0.batter(player) }.first
                let bowling = state.innings.lazy.compactMap { $0.bowler(player) }
                    .first { $0.legalBalls > 0 || $0.wides > 0 || $0.noBalls > 0 }
                guard ownTeam != nil || batting != nil || bowling != nil else { return nil }
                let opponentID = ownTeam.map { $0.id == match.config.teamA ? match.config.teamB : match.config.teamA }
                let a = match.team(match.config.teamA)?.name ?? match.config.teamA.rawValue
                let b = match.team(match.config.teamB)?.name ?? match.config.teamB.rawValue
                return PlayerMatchLine(matchID: match.id, date: match.config.date, title: "\(a) v \(b)",
                                       opponent: opponentID.flatMap { match.team($0)?.shortName },
                                       batting: batting, bowling: bowling)
            }
    }
}

/// Display text for career numbers. Every optional shows "—" (docs/SCORING.md §1).
enum StatText {
    static let none = "—"

    static func average(_ v: Double?) -> String { v.map { String(format: "%.2f", $0) } ?? none }
    static func strikeRate(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? none }
    static func economy(_ v: Double?) -> String { v.map { String(format: "%.2f", $0) } ?? none }
    static func bowlingStrikeRate(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? none }

    /// "52*" or "52"; "—" before the first innings.
    static func highest(_ c: BattingCareer) -> String {
        c.innings > 0 ? "\(c.highest)\(c.highestNotOut ? "*" : "")" : none
    }

    /// "3/12"; "—" if never bowled.
    static func best(_ c: BowlingCareer) -> String {
        c.best.map { "\($0.wickets)/\($0.runs)" } ?? none
    }

    /// Cricket notation ("11.4") when every over was six balls, else a decimal.
    static func overs(_ c: BowlingCareer) -> String {
        if abs(c.oversBowled * 6 - Double(c.legalBalls)) < 0.0001 {
            return oversText(legalBalls: c.legalBalls, ballsPerOver: 6)
        }
        return String(format: "%.1f", c.oversBowled)
    }

    static func plural(_ n: Int, _ word: String, _ plural: String? = nil) -> String {
        "\(n) \(n == 1 ? word : (plural ?? word + "s"))"
    }
}

extension PlayerRole {
    var title: String {
        switch self {
        case .batter: "Batter"
        case .bowler: "Bowler"
        case .allRounder: "All-rounder"
        case .wicketKeeper: "Wicketkeeper"
        }
    }

    var systemImage: String {
        switch self {
        case .batter: "figure.cricket"
        case .bowler: "cricket.ball"
        case .allRounder: "arrow.triangle.2.circlepath"
        case .wicketKeeper: "hand.raised"
        }
    }
}

extension BowlingStyle {
    var title: String {
        switch self {
        case .pace: "Pace"
        case .spin: "Spin"
        case .none: "Doesn't bowl"
        }
    }
}

extension ScoringPlayer {
    /// "AM" for "Arjun Mehta", "P" for "Priya".
    var initials: String {
        let parts = name.split(separator: " ")
        let letters = [parts.first, parts.count > 1 ? parts.last : nil].compactMap { $0?.first }
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }

    /// "Batter · Right-hand bat · Spin", skipping what isn't set.
    var detailLine: String {
        var parts: [String] = []
        if let role { parts.append(role.title) }
        switch battingHand {
        case .right: parts.append("Right-hand bat")
        case .left: parts.append("Left-hand bat")
        default: break
        }
        if let bowlingStyle, bowlingStyle != .none { parts.append(bowlingStyle.title) }
        return parts.isEmpty ? "No details yet" : parts.joined(separator: " · ")
    }
}
