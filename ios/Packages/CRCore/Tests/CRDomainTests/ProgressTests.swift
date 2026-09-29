import Testing
import Foundation
@testable import CRContract
@testable import CRDomain

@Suite("Progress across sessions")
struct ProgressTests {
    func session(_ i: Int, example: Bool = false) -> ProgressSession {
        ProgressSession(id: "s\(i)", date: Date(timeIntervalSince1970: Double(i) * 86_400), title: "Session \(i)",
                        isSimulated: true, isExample: example)
    }

    func point(_ i: Int, _ score: Int, n: Int = 20, _ c: ConfidenceLevel = .medium) -> SkillPoint {
        SkillPoint(session: session(i), score: score, sampleSize: n, confidence: c)
    }

    func snap(_ i: Int, _ readings: [SkillReading], _ patterns: [FiredPattern] = []) -> ProgressSnapshot {
        ProgressSnapshot(session: session(i), readings: readings, patterns: patterns)
    }

    // MARK: Verdict and wording

    @Test func noPointsMeansNoData() {
        let v = ProgressRules.verdict(for: [])
        #expect(v == .noData)
        #expect(ProgressRules.headline(title: "Footwork", verdict: v) == "Footwork: not measured yet")
    }

    @Test func oneSessionIsNotATrend() {
        let v = ProgressRules.verdict(for: [point(1, 68, n: 14)])
        #expect(ProgressRules.headline(title: "Footwork", verdict: v) == "Footwork: 68 from 1 session (medium confidence, 14 balls)")
        #expect(ProgressRules.detail(verdict: v, unmeasuredSessions: 0).contains("not a trend"))
    }

    @Test func comparableWhenBothEndsAreMediumWithEnoughBalls() {
        let v = ProgressRules.verdict(for: [point(1, 68), point(2, 74, .high)])
        #expect(v == .comparable(first: point(1, 68), latest: point(2, 74, .high), sessions: 2, change: 6, confidence: .medium))
        #expect(ProgressRules.headline(title: "Footwork", verdict: v) == "Footwork: 68 → 74 across 2 sessions (medium confidence)")
        #expect(ProgressRules.detail(verdict: v, unmeasuredSessions: 0)
                == "Up 6 points from your first to your latest measured session.")
    }

    @Test func declineAndLevelAreWorded() {
        let down = ProgressRules.verdict(for: [point(1, 70), point(2, 69)])
        #expect(ProgressRules.detail(verdict: down, unmeasuredSessions: 0).hasPrefix("Down 1 point "))
        let level = ProgressRules.verdict(for: [point(1, 70), point(2, 70)])
        #expect(ProgressRules.detail(verdict: level, unmeasuredSessions: 0).hasPrefix("Level"))
    }

    @Test func lowConfidenceAtEitherEndBlocksAChangeClaim() {
        let v = ProgressRules.verdict(for: [point(1, 50, .low), point(2, 80)])
        guard case .notComparable(_, _, 2, let reason) = v else { Issue.record("\(v)"); return }
        #expect(reason == "the first session had low confidence")
        let detail = ProgressRules.detail(verdict: v, unmeasuredSessions: 0)
        #expect(detail.hasPrefix("Not enough data to call this a change yet"))
        #expect(!detail.contains("Up"))
        #expect(!detail.contains("%"))
        #expect(ProgressRules.headline(title: "Balance", verdict: v) == "Balance: 50 → 80 across 2 sessions (low confidence)")
    }

    @Test func tooFewBallsBlocksAChangeClaimEvenAtHighConfidence() {
        let v = ProgressRules.verdict(for: [point(1, 60), point(2, 61), point(3, 90, n: 6, .high)])
        guard case .notComparable(_, _, 3, let reason) = v else { Issue.record("\(v)"); return }
        #expect(reason == "the latest session had only 6 balls for it")
    }

    @Test func middleSessionsDoNotAffectTheComparison() {
        let v = ProgressRules.verdict(for: [point(1, 60), point(2, 20, n: 3, .low), point(3, 66)])
        #expect(v == .comparable(first: point(1, 60), latest: point(3, 66), sessions: 3, change: 6, confidence: .medium))
    }

    @Test func unmeasuredSessionsAreMentioned() {
        let v = ProgressRules.verdict(for: [point(1, 60), point(3, 66)])
        #expect(ProgressRules.detail(verdict: v, unmeasuredSessions: 1).hasSuffix("Not measurable in 1 session, so it's left out."))
    }

    // MARK: Building trends

    @Test func unmeasurableSessionsAreSkippedNotZeroed() throws {
        let config = try metricsConfig()
        let trends = ProgressBuilder.trends(from: [
            snap(3, [SkillReading(metricId: "footwork", score: 74, sampleSize: 20, confidence: .medium)]),
            snap(1, [SkillReading(metricId: "footwork", score: 68, sampleSize: 20, confidence: .medium)]),
            snap(2, []),
        ], metrics: config.metrics)
        let footwork = try #require(trends.first { $0.metricId == "footwork" })
        #expect(footwork.points.map(\.score) == [68, 74])
        #expect(footwork.points.map(\.session.id) == ["s1", "s3"])
        #expect(footwork.unmeasuredSessions == 1)
        #expect(footwork.headline == "Footwork: 68 → 74 across 2 sessions (medium confidence)")
        let balance = try #require(trends.first { $0.metricId == "balance" })
        #expect(balance.points.isEmpty && balance.verdict == .noData)
    }

    @Test func distributionsAreNotTrended() throws {
        let config = try metricsConfig()
        let trends = ProgressBuilder.trends(from: [], metrics: config.metrics)
        #expect(!trends.contains { $0.metricId == "scoring_zones" })
        #expect(trends.count == config.metrics.filter { $0.kind != .directionDistribution }.count)
    }

    @Test func snapshotFromRealEvaluatorKeepsOnlyScores() throws {
        let result = try fixture("session-nets-pace-rhb")
        let metrics = try metricsEvaluator().evaluate(result)
        let insights = try defaultEvaluator().insights(for: result)
        let s = ProgressSnapshot(session: session(1), metrics: metrics, insights: insights)
        #expect(!s.readings.isEmpty)
        #expect(!s.readings.contains { $0.metricId == "scoring_zones" })
        #expect(s.patterns.count == insights.count)
        let short = try fixture("session-insufficient-data")
        let empty = ProgressSnapshot(session: session(2), metrics: try metricsEvaluator().evaluate(short), insights: [])
        #expect(empty.readings.isEmpty)
    }

    // MARK: Recurring focus areas

    @Test func focusAreasFiringInTwoSessionsRecur() {
        let a = FiredPattern(ruleId: "a", title: "Late on short balls", kind: .focusArea)
        let b = FiredPattern(ruleId: "b", title: "Edges outside off", kind: .focusArea)
        let strength = FiredPattern(ruleId: "s", title: "Driving full balls", kind: .strength)
        let recurring = ProgressBuilder.recurringFocusAreas(from: [
            snap(1, [], [a, strength]),
            snap(2, [], [a, b, strength]),
            snap(3, [], [b, a]),
            snap(4, [], []),
        ])
        #expect(recurring.map(\.ruleId) == ["a", "b"])
        #expect(recurring[0].sessionIds == ["s1", "s2", "s3"])
        #expect(recurring[0].summary == "Flagged in 3 of 4 sessions")
        #expect(recurring[1].summary == "Flagged in 2 of 4 sessions")
    }

    @Test func aSingleSessionNeverRecurs() {
        let a = FiredPattern(ruleId: "a", title: "A", kind: .focusArea)
        #expect(ProgressBuilder.recurringFocusAreas(from: [snap(1, [], [a, a])]).isEmpty)
    }
}
