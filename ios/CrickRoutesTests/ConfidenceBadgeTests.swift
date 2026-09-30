import Foundation
import Testing
import CRContract
import CRDomain
import CRDesign
@testable import CrickRoutes

/// The confidence badge (Cycle 1 #10): how levels become words, what VoiceOver says, and how the
/// domain's confidence reaches the badge. No measured number without a badge (docs/DESIGN.md).
@Suite("Confidence badge")
struct ConfidenceBadgeTests {
    typealias Level = ConfidenceBadge.Level

    // MARK: Levels

    @Test("A single 0–1 value uses the token thresholds: ≥0.8 high, <0.6 low")
    func levelFromValue() {
        #expect(Level(value: 1) == .high)
        #expect(Level(value: 0.8) == .high)
        #expect(Level(value: 0.79) == .medium)
        #expect(Level(value: 0.6) == .medium)
        #expect(Level(value: 0.59) == .low)
        #expect(Level(value: 0) == .low)
    }

    @Test("The thresholds match design/tokens.json")
    func thresholdsMatchTokens() throws {
        // The tokens file lives in the repo, next to the app's sources.
        let tokens = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "design/tokens.json")
        guard let data = try? Data(contentsOf: tokens) else { return } // not readable from this host
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let encoding = try #require(json["encoding"] as? [String: Any])
        let confidence = try #require(encoding["confidence"] as? [String: Any])
        #expect(confidence["highAtLeast"] as? Double == CRConfidence.highAtLeast)
        #expect(confidence["lowBelow"] as? Double == CRConfidence.lowBelow)
    }

    @Test("Every domain level maps to the badge level of the same name")
    func domainLevelsMap() {
        #expect(Level(ConfidenceLevel.high) == .high)
        #expect(Level(ConfidenceLevel.medium) == .medium)
        #expect(Level(ConfidenceLevel.low) == .low)
    }

    // MARK: Labels

    @Test("Labels read level · sample size", arguments: [
        (ConfidenceBadge.Reading.measured(.medium, sampleSize: 18), "Medium · 18 balls"),
        (.measured(.high, sampleSize: 24), "High · 24 balls"),
        (.measured(.low, sampleSize: 1), "Low · 1 ball"),
        (.measured(.high, sampleSize: nil), "High"),
        (.notMeasurable, "Not measurable"),
    ])
    func labels(reading: ConfidenceBadge.Reading, expected: String) {
        #expect(ConfidenceBadgeText.label(reading) == expected)
    }

    @Test("Not measurable never shows a number, anywhere")
    func notMeasurableHasNoNumber() {
        for simulated in [false, true] {
            let texts = [ConfidenceBadgeText.label(.notMeasurable),
                         ConfidenceBadgeText.accessibilityLabel(.notMeasurable, simulated: simulated)]
                + ConfidenceBadgeText.explanation(.notMeasurable, simulated: simulated)
            for text in texts {
                #expect(text.rangeOfCharacter(from: .decimalDigits) == nil, "\(text)")
            }
        }
    }

    // MARK: Accessibility

    @Test("VoiceOver says the level in words and what it's based on", arguments: [
        (ConfidenceBadge.Reading.measured(.medium, sampleSize: 18), false, "Medium confidence, based on 18 balls"),
        (.measured(.low, sampleSize: 1), false, "Low confidence, based on 1 ball"),
        (.measured(.high, sampleSize: nil), false, "High confidence"),
        (.notMeasurable, false, "Not measurable"),
        (.measured(.high, sampleSize: 30), true, "High confidence, based on 30 balls. Simulated"),
        (.notMeasurable, true, "Not measurable. Simulated"),
    ])
    func accessibilityLabels(reading: ConfidenceBadge.Reading, simulated: Bool, expected: String) {
        #expect(ConfidenceBadgeText.accessibilityLabel(reading, simulated: simulated) == expected)
    }

    @Test("Each reading has its own identifier for UI tests")
    func identifiers() {
        #expect(ConfidenceBadgeText.identifier(.measured(.high, sampleSize: 3)) == "confidenceBadge.high")
        #expect(ConfidenceBadgeText.identifier(.measured(.medium, sampleSize: nil)) == "confidenceBadge.medium")
        #expect(ConfidenceBadgeText.identifier(.measured(.low, sampleSize: 3)) == "confidenceBadge.low")
        #expect(ConfidenceBadgeText.identifier(.notMeasurable) == "confidenceBadge.notMeasurable")
    }

    // MARK: "What does this mean?"

    @Test("The explanation names the sample, and simulated data says so first")
    func explanation() {
        let medium = ConfidenceBadgeText.explanation(.measured(.medium, sampleSize: 18))
        #expect(medium.contains { $0.contains("18 balls") })
        #expect(!medium.contains { $0.contains("Simulated") })

        let single = ConfidenceBadgeText.explanation(.measured(.high, sampleSize: nil))
        #expect(single.contains { $0.contains("one ball") })

        let simulated = ConfidenceBadgeText.explanation(.measured(.low, sampleSize: 9), simulated: true)
        #expect(simulated.first?.hasPrefix("Simulated") == true)

        for level in Level.allCases {
            let text = ConfidenceBadgeText.explanation(.measured(level, sampleSize: 12))
            #expect(text.count >= 2)
        }
    }

    // MARK: From the domain

    @Test("A measured skill's badge carries its own level and sample size")
    func metricBadges() throws {
        let result = try Contract.result()
        let config = try #require(MeProgressData.metricsConfig)
        let metrics = SkillMetricEvaluator(config: config, zones: try Contract.zones()).measured(result)
        #expect(!metrics.isEmpty)
        for m in metrics {
            let badge = ConfidenceBadge(metric: m, simulated: true)
            #expect(badge.reading == .measured(Level(m.confidence), sampleSize: m.sampleSize))
            #expect(badge.simulated)
        }
    }

    @Test("An insight's badge carries the balls it looked at")
    func insightBadges() throws {
        let result = try Contract.result()
        let insights = try Contract.patterns().insights(for: result)
        #expect(!insights.isEmpty)
        for i in insights {
            #expect(ConfidenceBadge(insight: i, simulated: false).reading
                    == .measured(Level(i.confidence), sampleSize: i.stats.sampleSize))
        }
    }

    @Test("A progress point's badge follows its session's simulated flag")
    func pointBadge() {
        let session = ProgressSession(id: "s", date: .now, title: "Nets", isSimulated: true, isExample: false)
        let badge = ConfidenceBadge(point: SkillPoint(session: session, score: 64, sampleSize: 14, confidence: .medium))
        #expect(badge.reading == .measured(.medium, sampleSize: 14))
        #expect(badge.simulated)
    }

    @Test("A session's badge uses its overall confidence over the deliveries it kept")
    func sessionBadge() throws {
        let result = try Contract.result()
        let badge = ConfidenceBadge(session: result)
        let kept = result.deliveries.filter { $0.reviewState != .rejected }.count
        #expect(badge.reading == .measured(Level(value: result.overallConfidence), sampleSize: kept))
        #expect(badge.simulated == result.engine.isSimulated)

        let empty = try Contract.result { $0["deliveries"] = [] as [Any] }
        #expect(ConfidenceBadge(session: empty).reading == .notMeasurable)
    }

    @Test("A single measurement shows its level with no count, or not measurable when missing")
    func measurementBadge() {
        #expect(ConfidenceBadge(measurement: 0.9, simulated: false).reading == .measured(.high, sampleSize: nil))
        #expect(ConfidenceBadge(measurement: 0.5, simulated: false).reading == .measured(.low, sampleSize: nil))
        #expect(ConfidenceBadge(measurement: nil, simulated: false).reading == .notMeasurable)
    }
}
