import Foundation
import CoreGraphics
import CRContract
import CRScoring

/// Share cards (Cycle 1 #14): images of a match, one innings or a player's best knock, sized for
/// WhatsApp and Instagram. This file is the card's *content*, built only from engine output
/// (`Match.state()`, after corrections), so every number on a card is the scorecard's own. The
/// drawing is in `ScorecardShareCardView.swift` and the preview sheet in `ScorecardShareSheet.swift`.
///
/// Content rules (DECISIONS.md #7, #9, #14):
/// - Names only, never contact details; no venue and no scorer names either.
/// - Players appear by initials unless the data says they may be named (see `ShareCardNames`).
/// - A match edited after scoring carries an "Edited" mark.
/// - Example and demo data carry an "Example data" label.
/// - The footer is plain text ("Scored with Crick Routes"): no link, no tracking, no ads.
struct ShareCardContent: Equatable, Identifiable {
    enum Kind: Hashable {
        case match
        /// 0-based innings index.
        case innings(Int)
        case bestKnock(PlayerID)
    }

    /// One batter's line as shown on a card.
    struct Batting: Equatable {
        var name: String
        var runs: Int
        var balls: Int
        var notOut: Bool
        var fours: Int
        var sixes: Int

        /// "62*", "0"
        var score: String { "\(runs)\(notOut ? "*" : "")" }
        /// Runs per 100 balls, "—" with no balls faced (as on the scorecard).
        var strikeRate: String { MatchText.strikeRate(balls > 0 ? Double(runs) * 100 / Double(balls) : nil) }
    }

    /// One bowler's line as shown on a card.
    struct Bowling: Equatable {
        var name: String
        var overs: String
        var maidens: Int
        var runs: Int
        var wickets: Int
        /// Runs per over, "—" with no legal balls (as on the scorecard).
        var economy: String

        /// "3-21" (wickets-runs).
        var figures: String { "\(wickets)-\(runs)" }
    }

    /// One innings' total and its standout performers.
    struct Innings: Equatable {
        var team: String
        var teamColorHex: String
        var runs: Int
        var wickets: Int
        var overs: String
        var extras: Int
        var runRate: String
        /// In batting order (innings card) or best first (match card).
        var batting: [Batting]
        var bowling: [Bowling]
        /// Batters and bowlers left off the card because it's full.
        var moreBatters = 0
        var moreBowlers = 0

        /// "78-3"
        var score: String { "\(runs)-\(wickets)" }
    }

    /// A player's best innings.
    struct Knock: Equatable {
        var batting: Batting
        var team: String?
        var opponent: String?
        var shots: [PlacedShot]
        var hand: BattingHand?
    }

    var kind: Kind
    /// Small heading: "Match result", "1st innings", "Best knock".
    var eyebrow: String
    /// The match ("Strikers v Titans") or, for a best knock, the player.
    var title: String
    /// "T10 · 1 Oct 2026"
    var subtitle: String
    /// The result or state: "Titans won by 4 wickets".
    var headline: String
    var innings: [Innings]
    var knock: Knock?
    var isEdited: Bool
    var isExample: Bool
    /// The shared file's name, without extension: "Strikers v Titans 2026-10-01 match card".
    var fileName: String
    /// "House rules: Box cricket · 6 a side · roof = out", for a match played under house rules
    /// (Cycle 2 #6), so a box score is never passed off as standard cricket.
    var houseRules: String? = nil

    var id: Kind { kind }

    static let footer = "Scored with Crick Routes"
    static let editedMark = "Edited"
    static let exampleMark = "Example data"

    /// The card in words, line by line: the preview shows it under the image (it follows the
    /// text size) and VoiceOver reads it.
    var summary: [String] {
        var lines = [eyebrow, title, subtitle, houseRules ?? "", headline].filter { !$0.isEmpty }
        if let knock {
            let b = knock.batting
            lines.append("\(b.score) off \(StatText.plural(b.balls, "ball")) · \(StatText.plural(b.fours, "four")) · \(StatText.plural(b.sixes, "six", "sixes")) · strike rate \(b.strikeRate)")
            if !knock.shots.isEmpty { lines.append("Wagon wheel of \(StatText.plural(knock.shots.count, "placed shot"))") }
        }
        for inn in innings {
            lines.append("\(inn.team) \(inn.score) (\(inn.overs) overs)")
            if !inn.batting.isEmpty {
                lines.append("Batting: " + inn.batting.map { "\($0.name) \($0.score) (\($0.balls))" }.joined(separator: ", ")
                             + (inn.moreBatters > 0 ? ", and \(inn.moreBatters) more" : ""))
            }
            if !inn.bowling.isEmpty {
                lines.append("Bowling: " + inn.bowling.map { "\($0.name) \($0.figures)" }.joined(separator: ", ")
                             + (inn.moreBowlers > 0 ? ", and \(inn.moreBowlers) more" : ""))
            }
        }
        if isEdited { lines.append("Edited after scoring") }
        if isExample { lines.append(Self.exampleMark) }
        lines.append(Self.footer)
        return lines
    }
}

/// Image sizes. Cards are laid out in points at a third of the pixel size and rendered at 3x.
enum ShareCardSize: String, CaseIterable, Identifiable {
    case square, story

    var id: String { rawValue }

    /// Pixels of the shared image.
    var pixels: CGSize {
        switch self {
        case .square: CGSize(width: 1080, height: 1080)
        case .story: CGSize(width: 1080, height: 1920)
        }
    }

    static let renderScale: CGFloat = 3
    /// The layout size (pixels / `renderScale`): 360 × 360 or 360 × 640.
    var points: CGSize { CGSize(width: pixels.width / Self.renderScale, height: pixels.height / Self.renderScale) }

    var title: String {
        switch self {
        case .square: "Square"
        case .story: "Story"
        }
    }

    var detail: String {
        switch self {
        case .square: "WhatsApp and feed posts"
        case .story: "Instagram Stories"
        }
    }

    /// "1080 × 1920 px"
    var pixelText: String { "\(Int(pixels.width)) × \(Int(pixels.height)) px" }

    /// How many batters and bowlers fit on an innings card. A story has room for a full XI of
    /// batters and five bowlers, or four when ten or more batted.
    func inningsRows(batters: Int) -> (batting: Int, bowling: Int) {
        switch self {
        case .square: (6, 3)
        case .story: (11, batters >= 10 ? 4 : 5)
        }
    }
}

/// How players are named on a card.
///
/// The rule (DECISIONS.md #7 and #9): under-18s appear by initials, unless a parent's consent is
/// recorded. Crick Routes records **no age and no parent consent** today (#9's junior-safe mode
/// is Cycle 2), so nobody can be shown to be 18 or over: every player is shown by initials.
/// When #9 adds those fields, pass them in here and adults (and consenting juniors) get names.
struct ShareCardNames {
    /// Recorded as 18 or over. Nothing records this yet.
    var isKnownAdult: (PlayerID) -> Bool = { _ in false }
    /// A parent's consent to name an under-18, recorded in the app. Nothing records this yet.
    var hasParentConsent: (PlayerID) -> Bool = { _ in false }

    static let initialsOnly = ShareCardNames()

    func mayShowFullName(_ id: PlayerID) -> Bool { isKnownAdult(id) || hasParentConsent(id) }

    /// The full name when allowed, else initials ("AM" for "Arjun Mehta"). Never a phone number,
    /// email or any other detail: the only input is the name the scorer typed.
    func name(_ id: PlayerID, in match: Match) -> String {
        guard let player = match.player(id) else { return "?" }
        return mayShowFullName(id) ? player.name : player.initials
    }

    /// Whether any player on a card is shown by initials (the preview explains why).
    func usesInitials(for ids: [PlayerID]) -> Bool { ids.contains { !mayShowFullName($0) } }
}

/// A player's best innings across stored matches.
struct BestKnock: Equatable, Identifiable {
    var matchID: String
    /// 0-based.
    var inningsIndex: Int
    var line: BatterLine
    var date: Date

    var id: String { "\(matchID)#\(inningsIndex)" }

    /// The highest score, the same one `CareerStats` reports as "Highest" on the profile.
    ///
    /// Tie-break, in order: most runs; not out before out (as `CareerStats.highestNotOut`);
    /// fewer balls (the faster innings); the more recent match; then the match ID, so the
    /// choice never depends on the order matches are stored in. Innings in live matches count,
    /// as they do in career stats. Matches that don't replay are skipped.
    static func best(for player: PlayerID, in matches: [Match],
                     state replay: (Match) -> MatchState? = { try? $0.state() }) -> BestKnock? {
        var candidates: [BestKnock] = []
        for match in matches {
            guard let state = replay(match) else { continue }
            for (i, inn) in state.innings.enumerated() {
                if let line = inn.batter(player) {
                    candidates.append(BestKnock(matchID: match.id, inningsIndex: i, line: line, date: match.config.date))
                }
            }
        }
        return candidates.max { a, b in b.ranksAbove(a) }
    }

    /// Strictly better by the tie-break above.
    func ranksAbove(_ other: BestKnock) -> Bool {
        if line.runs != other.line.runs { return line.runs > other.line.runs }
        if line.isOut != other.line.isOut { return !line.isOut }
        if line.balls != other.line.balls { return line.balls < other.line.balls }
        if date != other.date { return date > other.date }
        if matchID != other.matchID { return matchID > other.matchID }
        return inningsIndex < other.inningsIndex
    }
}

// MARK: - Building cards

extension ShareCardContent {
    /// Matches made by "Load examples" (`example_`) or the debug demo flags (`demo_`).
    static func isExample(_ match: Match) -> Bool {
        ExampleData.isExample(matchID: match.id) || match.id.hasPrefix("demo_")
    }

    /// "T10 · 1 Oct 2026"
    static func subtitle(_ match: Match) -> String {
        "\(MatchText.format(match.config)) · \(match.config.date.formatted(date: .abbreviated, time: .omitted))"
    }

    /// "1st innings", "2nd innings"
    static func inningsTitle(_ index: Int) -> String {
        switch index {
        case 0: "1st innings"
        case 1: "2nd innings"
        case 2: "3rd innings"
        default: "\(index + 1)th innings"
        }
    }

    /// The cards a scorecard offers: the match, then each innings. Empty if the match doesn't
    /// replay or no ball has been bowled.
    static func scorecardCards(for match: Match, size: ShareCardSize, names: ShareCardNames = .initialsOnly) -> [ShareCardContent] {
        guard let state = try? match.state(), !state.innings.isEmpty else { return [] }
        return [matchCard(match, state: state, names: names)]
            + state.innings.indices.map { inningsCard(match, state: state, index: $0, size: size, names: names) }
    }

    /// Teams, result, each innings' total, its top two batters and its best bowler.
    static func matchCard(_ match: Match, state: MatchState, names: ShareCardNames = .initialsOnly) -> ShareCardContent {
        let innings = state.innings.map { inn -> Innings in
            let batters = inn.batting
                .enumerated()
                .filter { $0.element.balls > 0 || $0.element.runs > 0 }
                .sorted { a, b in
                    (a.element.runs, -a.element.balls, -a.offset) > (b.element.runs, -b.element.balls, -b.offset)
                }
                .prefix(2)
                .map { batting($0.element, match: match, names: names) }
            let bowler = inn.bowling
                .enumerated()
                .filter { $0.element.legalBalls > 0 }
                .sorted { a, b in
                    (a.element.wickets, -a.element.runsConceded, -a.offset) > (b.element.wickets, -b.element.runsConceded, -b.offset)
                }
                .prefix(1)
                .map { bowling($0.element, match: match, names: names) }
            return summary(inn, match: match, batting: Array(batters), bowling: Array(bowler))
        }
        return ShareCardContent(kind: .match, eyebrow: state.result == nil ? "Match in progress" : "Match result",
                                title: match.title, subtitle: subtitle(match), headline: match.headline(state),
                                innings: innings, knock: nil, isEdited: !match.corrections.isEmpty, isExample: isExample(match),
                                fileName: MatchExport.fileName(for: match) + " match card",
                                houseRules: match.config.houseRulesSummary)
    }

    /// One innings: total, every batter who came in (batting order) and every bowler who bowled
    /// (bowling order), as many as `size` fits, then "and N more".
    static func inningsCard(_ match: Match, state: MatchState, index: Int, size: ShareCardSize,
                            names: ShareCardNames = .initialsOnly) -> ShareCardContent {
        let inn = state.innings[index]
        let batted = inn.batting
        let rows = size.inningsRows(batters: batted.count)
        let bowled = inn.bowling.filter { $0.legalBalls > 0 || $0.runsConceded > 0 }
        var card = summary(inn, match: match,
                           batting: batted.prefix(rows.batting).map { batting($0, match: match, names: names) },
                           bowling: bowled.prefix(rows.bowling).map { bowling($0, match: match, names: names) })
        card.moreBatters = max(0, batted.count - rows.batting)
        card.moreBowlers = max(0, bowled.count - rows.bowling)
        return ShareCardContent(kind: .innings(index), eyebrow: inningsTitle(index), title: match.title,
                                subtitle: subtitle(match), headline: match.headline(state), innings: [card], knock: nil,
                                isEdited: !match.corrections.isEmpty, isExample: isExample(match),
                                fileName: MatchExport.fileName(for: match) + " innings \(index + 1) card",
                                houseRules: match.config.houseRulesSummary)
    }

    /// A player's best knock: runs (balls), 4s, 6s, strike rate, opponent and date, and that
    /// innings' wagon wheel when shots were placed.
    static func bestKnockCard(_ knock: BestKnock, player: PlayerID, in matches: [Match],
                              names: ShareCardNames = .initialsOnly) -> ShareCardContent? {
        guard let match = matches.first(where: { $0.id == knock.matchID }), let state = try? match.state(),
              state.innings.indices.contains(knock.inningsIndex) else { return nil }
        let inn = state.innings[knock.inningsIndex]
        let shots = match.placedShots().filter { $0.innings == knock.inningsIndex && $0.batter == player }
        let line = batting(knock.line, match: match, names: names)
        let k = Knock(batting: line, team: match.team(inn.battingTeam)?.name, opponent: match.team(inn.bowlingTeam)?.name,
                      shots: shots, hand: match.player(player)?.battingHand)
        let against = k.opponent.map { "v \($0) · " } ?? ""
        return ShareCardContent(kind: .bestKnock(player), eyebrow: "Best knock", title: line.name,
                                subtitle: against + match.config.date.formatted(date: .abbreviated, time: .omitted),
                                headline: match.headline(state), innings: [], knock: k,
                                isEdited: !match.corrections.isEmpty,
                                isExample: isExample(match) || ExampleData.isExample(player),
                                fileName: "Best knock " + MatchExport.fileName(for: match),
                                houseRules: match.config.houseRulesSummary)
    }

    private static func summary(_ inn: InningsState, match: Match, batting: [Batting], bowling: [Bowling]) -> Innings {
        let team = match.team(inn.battingTeam)
        return Innings(team: team?.name ?? inn.battingTeam.rawValue, teamColorHex: team?.colorHex ?? "#94A3B8",
                       runs: inn.runs, wickets: inn.wickets, overs: inn.oversText, extras: inn.extras.total,
                       runRate: MatchText.rate(inn.runRate), batting: batting, bowling: bowling)
    }

    private static func batting(_ line: BatterLine, match: Match, names: ShareCardNames) -> Batting {
        Batting(name: names.name(line.player, in: match), runs: line.runs, balls: line.balls, notOut: !line.isOut,
                fours: line.fours, sixes: line.sixes)
    }

    private static func bowling(_ line: BowlerLine, match: Match, names: ShareCardNames) -> Bowling {
        Bowling(name: names.name(line.player, in: match), overs: line.oversText, maidens: line.maidens,
                runs: line.runsConceded, wickets: line.wickets, economy: MatchText.rate(line.economy))
    }
}
