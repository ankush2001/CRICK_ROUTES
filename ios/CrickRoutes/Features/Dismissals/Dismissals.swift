import Foundation
import CRScoring

// Pure logic for "Why I got out" (Cycle 1 #19): a player's dismissals from scored matches, how
// links follow corrections, honest counts, and the player profile's Dismissals model.
// Wording rule (DECISIONS #19, #20): counts with their sample size, no "because", no predictions.

/// How a batter was out, for the counts. Like `DismissalKind`, with caught split in two.
enum HowOut: String, CaseIterable, Comparable, Sendable {
    case bowled, caughtBehind, caught, lbw, stumped, runOut, hitWicket, obstructingField

    /// "Caught behind" is caught by the player whose roster role is wicket-keeper (the scorer
    /// doesn't record who kept on the day, so the profile says how it is worked out).
    init?(_ wicket: Wicket, fielderRole: PlayerRole?) {
        switch wicket.kind {
        case .bowled: self = .bowled
        case .caught: self = fielderRole == .wicketKeeper ? .caughtBehind : .caught
        case .lbw: self = .lbw
        case .stumped: self = .stumped
        case .runOut: self = .runOut
        case .hitWicket: self = .hitWicket
        case .obstructingField: self = .obstructingField
        case .retiredOut: return nil
        }
    }

    var title: String {
        switch self {
        case .bowled: "Bowled"
        case .caughtBehind: "Caught behind"
        case .caught: "Caught"
        case .lbw: "LBW"
        case .stumped: "Stumped"
        case .runOut: "Run out"
        case .hitWicket: "Hit wicket"
        case .obstructingField: "Obstructing the field"
        }
    }

    static func < (a: Self, b: Self) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// One dismissal of a batter in a scored match, as it stands after corrections.
struct PlayerDismissal: Identifiable, Hashable {
    var key: DismissalKey
    var batter: PlayerID
    var wicket: Wicket
    var howOut: HowOut
    /// Who bowled the ball (for a run out too; the bowler isn't credited then).
    var bowler: PlayerID?
    /// "b Ravi", "c Tom b Ravi", as on the scorecard.
    var scorecardText: String
    var bowlerName: String?
    var matchTitle: String
    var date: Date
    /// "12.3"
    var ballLabel: String
    /// 0-based.
    var innings: Int
    /// Where the ball went, if the scorer placed the shot (shot map, m15).
    var shotRegion: ShotRegion?
    /// Runs and balls in that innings, e.g. "23 (18)".
    var score: String?
    /// A correction changed this ball.
    var isEdited: Bool
    var isExampleMatch: Bool

    var id: String { key.storageKey }

    var matchID: String { key.matchID }
}

/// What a link record points at now, after any corrections.
enum DismissalLinkStatus: Hashable {
    /// The ball is still a dismissal of the batter the clips were linked for.
    case current
    /// An edit removed the wicket (or the ball itself is gone).
    case dismissalRemoved
    /// An edit says someone else was out on that ball.
    case batterChanged(PlayerID)
    /// The match was deleted from this phone.
    case matchRemoved

    /// Short words for the profile.
    func title(name: (PlayerID) -> String) -> String {
        switch self {
        case .current: "Current"
        case .dismissalRemoved: "Dismissal removed"
        case .batterChanged(let p): "Dismissal removed: an edit says \(name(p)) was out"
        case .matchRemoved: "Dismissal removed: match deleted"
        }
    }
}

enum Dismissals {
    /// Every dismissal in `match` (retirements left out), in the order they happened.
    static func all(in match: Match, deliveries: [CRScoring.Delivery]? = nil, state: MatchState? = nil) -> [PlayerDismissal] {
        let balls = deliveries ?? match.deliveries()
        let title = matchTitle(match)
        let example = ExampleData.isExample(matchID: match.id)
        return balls.compactMap { d in
            guard let w = d.ball.wicket, !d.ball.isRetirement,
                  let how = HowOut(w, fielderRole: w.fielder.flatMap { match.player($0)?.role }) else { return nil }
            let credited = w.kind.creditsBowler ? d.bowler : nil
            let line = BatterLine(player: w.batter, dismissal: w, dismissedBy: credited)
            let score = state.flatMap { $0.innings[safe: d.innings] }?.batting.first { $0.player == w.batter }
                .map { "\($0.runs) (\($0.balls))" }
            return PlayerDismissal(key: DismissalKey(matchID: match.id, eventIndex: d.eventIndex), batter: w.batter, wicket: w,
                                   howOut: how, bowler: d.bowler, scorecardText: MatchText.dismissal(line, in: match),
                                   bowlerName: d.bowler.map(match.name(of:)), matchTitle: title, date: match.config.date,
                                   ballLabel: d.label, innings: d.innings, shotRegion: d.ball.shot?.region, score: score,
                                   isEdited: d.isEdited, isExampleMatch: example)
        }
    }

    /// The dismissal at `key`, if that ball is (still) one.
    static func dismissal(at key: DismissalKey, in match: Match) -> PlayerDismissal? {
        all(in: match).first { $0.key == key }
    }

    /// Where `record` stands after every correction in its match (`nil` = match deleted).
    static func status(of record: DismissalLinkRecord, in match: Match?, deliveries: [CRScoring.Delivery]? = nil) -> DismissalLinkStatus {
        guard let match else { return .matchRemoved }
        let balls = deliveries ?? match.deliveries()
        guard let d = balls.first(where: { $0.eventIndex == record.key.eventIndex }),
              let w = d.ball.wicket, !d.ball.isRetirement else { return .dismissalRemoved }
        return w.batter.rawValue == record.batterID ? .current : .batterChanged(w.batter)
    }

    /// Who may change the links on a dismissal: the batter (the Me profile's "This is me"
    /// player), or the match's owner or a scorer (as for editing balls). Viewers only see them.
    static func canLink(batter: PlayerID, meLinkedPlayerID: PlayerID?, canEditMatch: Bool) -> Bool {
        meLinkedPlayerID == batter || canEditMatch
    }

    /// "Rangers v Hawks" (short names), or the team IDs if a team is missing.
    static func matchTitle(_ match: Match) -> String {
        let a = match.team(match.config.teamA)?.shortName ?? match.config.teamA.rawValue
        let b = match.team(match.config.teamB)?.shortName ?? match.config.teamB.rawValue
        return "\(a) v \(b)"
    }
}

/// What the "Link net clips" sheet saves.
enum NetClipSelection {
    /// Clips already linked stay first, in their order, unless they were shown and unticked;
    /// ones the sheet couldn't show (their video was deleted) are kept. Newly ticked clips follow
    /// in list order.
    static func merged(current: [NetClipRef], shown: [NetClipRef], selected: Set<NetClipRef>) -> [NetClipRef] {
        let kept = current.filter { selected.contains($0) || !shown.contains($0) }
        let added = shown.filter { selected.contains($0) && !current.contains($0) }
        return kept + added
    }
}

// MARK: - Counts

/// "Caught behind: 3 of 7 dismissals". Always the count *and* the sample it's out of.
struct DismissalCount: Hashable, Identifiable {
    var howOut: HowOut
    var count: Int
    var total: Int

    var id: HowOut { howOut }

    var text: String { "\(howOut.title): \(count) of \(StatText.plural(total, "dismissal", "dismissals"))" }

    /// One row per way out that happened, most frequent first (ties in `HowOut` order).
    static func make(_ dismissals: [PlayerDismissal]) -> [DismissalCount] {
        let total = dismissals.count
        let grouped = Dictionary(grouping: dismissals, by: \.howOut)
        return grouped.map { DismissalCount(howOut: $0.key, count: $0.value.count, total: total) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.howOut < $1.howOut }
    }
}

// MARK: - Player profile model

/// A linked clip, with what's known about its session on this phone.
struct LinkedClip: Identifiable, Hashable {
    var ref: NetClipRef
    /// Nil when the session was deleted (Me › Settings › My videos); the link is kept, shown as
    /// "Video deleted", until someone removes it.
    var session: SessionSummary?

    var id: String { ref.id }
}

/// The profile's "Dismissals" section.
struct PlayerDismissalsModel {
    struct Row: Identifiable, Hashable {
        var dismissal: PlayerDismissal
        var clips: [LinkedClip]
        /// How they were out when the clips were linked, if an edit has changed it since.
        var linkedAs: DismissalKind?

        var id: String { dismissal.id }
    }

    /// Links whose dismissal an edit removed (or whose match was deleted). Kept, never silently dropped.
    struct Removed: Identifiable, Hashable {
        var record: DismissalLinkRecord
        var status: DismissalLinkStatus
        var clips: [LinkedClip]
        /// "Rangers v Hawks · ball 12.3" when the match is still here.
        var context: String?

        var id: String { record.id }
    }

    var rows: [Row] = []
    var counts: [DismissalCount] = []
    var removed: [Removed] = []

    var total: Int { rows.count }
    var linkedCount: Int { rows.filter { !$0.clips.isEmpty }.count }

    /// "Net clips linked to 2 of 7 dismissals".
    var linkedText: String { "Net clips linked to \(linkedCount) of \(StatText.plural(total, "dismissal", "dismissals"))" }

    static func build(player: PlayerID, matches: [Match], links: [DismissalLinkRecord], sessions: [SessionSummary],
                      state: (Match) -> MatchState? = { try? $0.state() }) -> PlayerDismissalsModel {
        let byID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func clips(_ r: DismissalLinkRecord) -> [LinkedClip] { r.clips.map { LinkedClip(ref: $0, session: byID[$0.sessionID]) } }
        let mine = links.filter { $0.batterID == player.rawValue }
        let linkByKey = Dictionary(mine.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let matchesByID = Dictionary(matches.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var model = PlayerDismissalsModel()
        var deliveriesByMatch: [String: [CRScoring.Delivery]] = [:]
        for m in matches { deliveriesByMatch[m.id] = m.deliveries() }

        var dismissals: [PlayerDismissal] = []
        for m in matches {
            dismissals += Dismissals.all(in: m, deliveries: deliveriesByMatch[m.id], state: state(m)).filter { $0.batter == player }
        }
        dismissals.sort(by: newestFirst)

        model.rows = dismissals.map { d in
            let record = linkByKey[d.key]
            let linkedAs = record.flatMap { $0.kindWhenLinked != d.wicket.kind ? $0.kindWhenLinked : nil }
            return Row(dismissal: d, clips: record.map(clips) ?? [], linkedAs: linkedAs)
        }
        model.counts = DismissalCount.make(dismissals)

        let shown = Set(dismissals.map { $0.key })
        model.removed = mine.filter { !shown.contains($0.key) }.map { r in
            let match = matchesByID[r.key.matchID]
            let status = Dismissals.status(of: r, in: match, deliveries: deliveriesByMatch[r.key.matchID])
            let label = deliveriesByMatch[r.key.matchID]?.first { $0.eventIndex == r.key.eventIndex }?.label
            let context: String? = match.map { m in
                let title = Dismissals.matchTitle(m)
                guard let label else { return title }
                return "\(title) · ball \(label)"
            }
            return Removed(record: r, status: status, clips: clips(r), context: context)
        }
        .sorted { $0.record.updatedAt > $1.record.updatedAt }
        return model
    }

    /// Newest match first; within a match, the latest wicket first.
    static func newestFirst(_ a: PlayerDismissal, _ b: PlayerDismissal) -> Bool {
        if a.date != b.date { return a.date > b.date }
        if a.matchID != b.matchID { return a.matchID > b.matchID }
        return a.key.eventIndex > b.key.eventIndex
    }
}
