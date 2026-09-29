import Foundation
import CRContract

// Batting progress across sessions (Phase 14). Pure logic so the honesty rules are tested:
// - a skill that wasn't measurable in a session is left out, never plotted as zero;
// - a change is only stated when both ends have enough balls and at least medium confidence;
// - wording gives the two numbers and the session count, never "you improved X%".

/// One analysed session, as progress sees it.
public struct ProgressSession: Sendable, Equatable, Identifiable {
    public var id: String
    public var date: Date
    public var title: String
    public var isSimulated: Bool
    /// A bundled example rather than the user's own video.
    public var isExample: Bool

    public init(id: String, date: Date, title: String, isSimulated: Bool, isExample: Bool) {
        self.id = id
        self.date = date
        self.title = title
        self.isSimulated = isSimulated
        self.isExample = isExample
    }
}

/// A measured 0–100 skill score from one session.
public struct SkillReading: Sendable, Equatable {
    public var metricId: String
    public var score: Int
    public var sampleSize: Int
    public var confidence: ConfidenceLevel

    public init(metricId: String, score: Int, sampleSize: Int, confidence: ConfidenceLevel) {
        self.metricId = metricId
        self.score = score
        self.sampleSize = sampleSize
        self.confidence = confidence
    }
}

/// A pattern rule that fired in a session.
public struct FiredPattern: Sendable, Equatable {
    public var ruleId: String
    public var title: String
    public var kind: PatternRule.Kind

    public init(ruleId: String, title: String, kind: PatternRule.Kind) {
        self.ruleId = ruleId
        self.title = title
        self.kind = kind
    }
}

/// Everything progress needs from one session.
public struct ProgressSnapshot: Sendable, Equatable {
    public var session: ProgressSession
    /// Measured scores only. Distributions and unmeasurable skills are not here.
    public var readings: [SkillReading]
    public var patterns: [FiredPattern]

    public init(session: ProgressSession, readings: [SkillReading], patterns: [FiredPattern]) {
        self.session = session
        self.readings = readings
        self.patterns = patterns
    }

    /// From the evaluators' output for one session.
    public init(session: ProgressSession, metrics: [SkillMetricOutcome], insights: [PatternInsight]) {
        let readings: [SkillReading] = metrics.compactMap {
            guard case .measured(let r) = $0, case .score(let score) = r.value else { return nil }
            return SkillReading(metricId: r.metricId, score: score, sampleSize: r.sampleSize, confidence: r.confidence)
        }
        self.init(session: session, readings: readings,
                  patterns: insights.map { FiredPattern(ruleId: $0.ruleId, title: $0.title, kind: $0.kind) })
    }
}

/// One plotted point: a skill's score in one session.
public struct SkillPoint: Sendable, Equatable, Identifiable {
    public var id: String { session.id }
    public var session: ProgressSession
    public var score: Int
    public var sampleSize: Int
    public var confidence: ConfidenceLevel

    public init(session: ProgressSession, score: Int, sampleSize: Int, confidence: ConfidenceLevel) {
        self.session = session
        self.score = score
        self.sampleSize = sampleSize
        self.confidence = confidence
    }
}

/// What can honestly be said about a skill across sessions.
public enum SkillTrendVerdict: Sendable, Equatable {
    /// Not measured in any session.
    case noData
    /// Measured once: a number, not a trend.
    case single(SkillPoint)
    /// Measured more than once, but the first or latest session is too thin to compare.
    case notComparable(first: SkillPoint, latest: SkillPoint, sessions: Int, reason: String)
    /// First and latest both have enough balls and at least medium confidence.
    case comparable(first: SkillPoint, latest: SkillPoint, sessions: Int, change: Int, confidence: ConfidenceLevel)
}

/// A skill's scores across sessions, oldest first.
public struct SkillTrend: Sendable, Equatable, Identifiable {
    public var id: String { metricId }
    public var metricId: String
    public var title: String
    /// Sessions where the skill was measured. Unmeasurable sessions are left out, not zeroed.
    public var points: [SkillPoint]
    /// Sessions in range where this skill couldn't be measured.
    public var unmeasuredSessions: Int
    public var verdict: SkillTrendVerdict

    /// Whose sessions these are, for the wording ("your first" vs "the first").
    public var perspective: ProgressPerspective = .yours

    public var headline: String { ProgressRules.headline(title: title, verdict: verdict) }
    public var detail: String {
        ProgressRules.detail(verdict: verdict, unmeasuredSessions: unmeasuredSessions, perspective: perspective)
    }
}

/// Whose batting a trend describes. Bundled examples and another player's sessions aren't the
/// user's, so their wording must not say "your".
public enum ProgressPerspective: Sendable, Equatable {
    /// The user's own sessions: "your first … session".
    case yours
    /// Examples or someone else's sessions: "the first … session".
    case neutral

    /// `.neutral` when every snapshot is a bundled example, else `.yours`.
    public static func automatic(for snapshots: [ProgressSnapshot]) -> ProgressPerspective {
        !snapshots.isEmpty && snapshots.allSatisfy(\.session.isExample) ? .neutral : .yours
    }
}

/// A focus area that fired in more than one session.
public struct RecurringPattern: Sendable, Equatable, Identifiable {
    public var id: String { ruleId }
    public var ruleId: String
    public var title: String
    /// Sessions it fired in, oldest first.
    public var sessionIds: [String]
    /// Sessions looked at.
    public var outOf: Int

    public var summary: String { "Flagged in \(sessionIds.count) of \(outOf) sessions" }
}

public enum ProgressRules {
    /// Fewest balls behind a score, at each end, before a change is stated.
    public static let minimumBallsToCompare = 10
    /// Lowest confidence, at each end, before a change is stated.
    public static let minimumConfidenceToCompare = ConfidenceLevel.medium
    /// A focus area has to fire in this many sessions to count as recurring.
    public static let recurringMinimumSessions = 2

    public static func verdict(for points: [SkillPoint],
                               minimumBalls: Int = minimumBallsToCompare,
                               minimumConfidence: ConfidenceLevel = minimumConfidenceToCompare) -> SkillTrendVerdict {
        guard let first = points.first, let latest = points.last else { return .noData }
        guard points.count > 1 else { return .single(first) }
        func problem(_ p: SkillPoint, _ which: String) -> String? {
            if p.sampleSize < minimumBalls {
                return "the \(which) session had only \(p.sampleSize) \(p.sampleSize == 1 ? "ball" : "balls") for it"
            }
            if p.confidence < minimumConfidence { return "the \(which) session had \(name(p.confidence)) confidence" }
            return nil
        }
        let problems = [problem(first, "first"), problem(latest, "latest")].compactMap { $0 }
        if !problems.isEmpty {
            return .notComparable(first: first, latest: latest, sessions: points.count,
                                  reason: problems.joined(separator: " and "))
        }
        return .comparable(first: first, latest: latest, sessions: points.count,
                           change: latest.score - first.score, confidence: min(first.confidence, latest.confidence))
    }

    /// e.g. "Footwork: 68 → 74 across 2 sessions (medium confidence)".
    public static func headline(title: String, verdict: SkillTrendVerdict) -> String {
        switch verdict {
        case .noData:
            return "\(title): not measured yet"
        case .single(let p):
            return "\(title): \(p.score) from 1 session (\(name(p.confidence)) confidence, \(balls(p.sampleSize)))"
        case .notComparable(let first, let latest, let n, _):
            return "\(title): \(first.score) → \(latest.score) across \(n) sessions (\(name(min(first.confidence, latest.confidence))) confidence)"
        case .comparable(let first, let latest, let n, _, let confidence):
            return "\(title): \(first.score) → \(latest.score) across \(n) sessions (\(name(confidence)) confidence)"
        }
    }

    /// The sentence under the headline: whether a change can be claimed, and why not.
    public static func detail(verdict: SkillTrendVerdict, unmeasuredSessions: Int,
                              perspective: ProgressPerspective = .yours) -> String {
        let whose = perspective == .yours ? "your" : "the"
        var text: String
        switch verdict {
        case .noData:
            text = "No session had enough clear balls to measure this yet."
        case .single:
            text = "One session is a starting point, not a trend. Analyse another session to compare."
        case .notComparable(_, _, _, let reason):
            text = "Not enough data to call this a change yet: \(reason)."
        case .comparable(_, _, _, let change, _):
            if change == 0 {
                text = "Level between \(whose) first and latest measured sessions."
            } else {
                let points = abs(change) == 1 ? "point" : "points"
                text = "\(change > 0 ? "Up" : "Down") \(abs(change)) \(points) from \(whose) first to \(whose) latest measured session."
            }
        }
        if unmeasuredSessions > 0, verdict != .noData {
            text += " Not measurable in \(unmeasuredSessions) \(unmeasuredSessions == 1 ? "session" : "sessions"), so \(unmeasuredSessions == 1 ? "it's" : "they're") left out."
        }
        return text
    }

    static func name(_ c: ConfidenceLevel) -> String { c.rawValue.lowercased() }
    static func balls(_ n: Int) -> String { "\(n) \(n == 1 ? "ball" : "balls")" }
}

public enum ProgressBuilder {
    /// One trend per score metric (distributions have no single number to trend), in config order.
    /// `perspective` defaults to `.automatic(for:)`: neutral wording when every session is an example.
    public static func trends(from snapshots: [ProgressSnapshot], metrics: [MetricDefinition],
                              perspective: ProgressPerspective? = nil) -> [SkillTrend] {
        let perspective = perspective ?? .automatic(for: snapshots)
        let ordered = snapshots.sorted { $0.session.date < $1.session.date }
        return metrics.filter { $0.kind != .directionDistribution && $0.kind != .unknown }.map { def in
            let points: [SkillPoint] = ordered.compactMap { snap in
                snap.readings.first { $0.metricId == def.id }.map {
                    SkillPoint(session: snap.session, score: $0.score, sampleSize: $0.sampleSize, confidence: $0.confidence)
                }
            }
            return SkillTrend(metricId: def.id, title: def.title, points: points,
                              unmeasuredSessions: ordered.count - points.count,
                              verdict: ProgressRules.verdict(for: points), perspective: perspective)
        }
    }

    /// Focus areas that fired in at least `minimumSessions` sessions, most frequent first.
    public static func recurringFocusAreas(from snapshots: [ProgressSnapshot],
                                           minimumSessions: Int = ProgressRules.recurringMinimumSessions) -> [RecurringPattern] {
        let ordered = snapshots.sorted { $0.session.date < $1.session.date }
        var byRule: [String: RecurringPattern] = [:]
        var order: [String] = []
        for snap in ordered {
            for p in snap.patterns where p.kind == .focusArea {
                if byRule[p.ruleId] == nil {
                    byRule[p.ruleId] = RecurringPattern(ruleId: p.ruleId, title: p.title, sessionIds: [], outOf: ordered.count)
                    order.append(p.ruleId)
                }
                if byRule[p.ruleId]?.sessionIds.contains(snap.session.id) == false {
                    byRule[p.ruleId]?.sessionIds.append(snap.session.id)
                }
            }
        }
        return order.compactMap { byRule[$0] }
            .filter { $0.sessionIds.count >= minimumSessions }
            .enumerated()
            .sorted { a, b in
                a.element.sessionIds.count != b.element.sessionIds.count
                    ? a.element.sessionIds.count > b.element.sessionIds.count : a.offset < b.offset
            }
            .map(\.element)
    }
}
