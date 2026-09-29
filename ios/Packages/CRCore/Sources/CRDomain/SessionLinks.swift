import Foundation
import CRContract

// Links between video sessions and roster players (workstream G). Player IDs are plain strings
// here (a CRScoring `PlayerID.rawValue`) so CRDomain stays independent of the scoring package.

/// What linking needs to know about one session.
public struct LinkableSession: Sendable, Equatable, Identifiable {
    public var id: String
    public var date: Date
    /// The player batting in the video, if the user said.
    public var batterID: String?
    /// A bundled example rather than the user's own video. Examples are never linked to a player.
    public var isExample: Bool
    /// The analysis finished with at least one delivery.
    public var isAnalysed: Bool

    public init(id: String, date: Date, batterID: String?, isExample: Bool, isAnalysed: Bool) {
        self.id = id
        self.date = date
        self.batterID = batterID
        self.isExample = isExample
        self.isAnalysed = isAnalysed
    }
}

public enum SessionLinks {
    /// Analysed sessions explicitly linked to `playerID`, newest first. Unlinked sessions are
    /// not guessed to be anyone's, even the Me player's, so a profile only shows video the user
    /// said is that player.
    public static func sessions(for playerID: String, in all: [LinkableSession]) -> [LinkableSession] {
        all.filter { !$0.isExample && $0.isAnalysed && $0.batterID == playerID }
            .sorted { $0.date > $1.date }
    }

    /// Whether a session counts as "My sessions" on the Me tab.
    ///
    /// - No "This is me" link: every one of the user's sessions counts (the original behaviour).
    /// - Linked to player P: sessions batted by P count, and so do sessions with no batter set.
    ///   Sessions from before batter linking existed have no batter, and nearly all of them are
    ///   the user's own nets, so dropping them would wipe out their history. Sessions the user
    ///   said were someone else are left out, so a teammate's video never enters their trend.
    /// Examples never count.
    public static func countsAsMine(_ session: LinkableSession, meLinkedPlayerID: String?) -> Bool {
        guard !session.isExample else { return false }
        guard let me = meLinkedPlayerID else { return true }
        return session.batterID == nil || session.batterID == me
    }

    /// The batter a new analysis starts with: the Me-linked player when they are still on the
    /// roster, otherwise not set. Never blocks analysis; the user can change or clear it.
    public static func defaultBatter(meLinkedPlayerID: String?, roster: Set<String>) -> String? {
        guard let me = meLinkedPlayerID, roster.contains(me) else { return nil }
        return me
    }

    /// Filters roster entries by a search string (case- and diacritic-insensitive, any word).
    public static func search<T>(_ items: [T], query: String, name: (T) -> String) -> [T] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            name($0).range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

/// The few skills worth showing for a session on a player profile.
public enum SkillHighlights {
    /// Up to `limit` measured 0–100 skills, strongest first. Skills measured with at least medium
    /// confidence come before low-confidence ones, whatever their score, so a thin number never
    /// headlines. Ties go to the larger sample. Distributions and unmeasurable skills are skipped.
    public static func top(_ outcomes: [SkillMetricOutcome], limit: Int = 3) -> [SkillMetricResult] {
        let scored: [(SkillMetricResult, Int)] = outcomes.compactMap {
            guard case .measured(let r) = $0, case .score(let s) = r.value else { return nil }
            return (r, s)
        }
        return scored.sorted { a, b in
            let aTrusted = a.0.confidence >= .medium, bTrusted = b.0.confidence >= .medium
            if aTrusted != bTrusted { return aTrusted }
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.sampleSize > b.0.sampleSize
        }
        .prefix(max(0, limit))
        .map(\.0)
    }
}
