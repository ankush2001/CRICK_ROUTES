import SwiftUI
import CRContract
import CRDomain
import CRDesign

// Connects the domain's confidence to the design system's `ConfidenceBadge`. CRDesign knows
// nothing about the domain, so every screen goes through these, whichever engine produced the
// numbers: the badge only needs a level (or a 0–1 value) and a sample size from the contract.

extension ConfidenceBadge.Level {
    /// The level `CRDomain` worked out from a sample size and mean confidence.
    init(_ level: ConfidenceLevel) {
        switch level {
        case .high: self = .high
        case .medium: self = .medium
        case .low: self = .low
        }
    }
}

extension ConfidenceBadge {
    /// A skill measured in one session: its level and the balls it counted.
    init(metric: SkillMetricResult, simulated: Bool, explains: Bool = true) {
        self.init(.init(metric.confidence), sampleSize: metric.sampleSize, simulated: simulated, explains: explains)
    }

    /// A pattern (focus area or strength): its level and the balls it looked at.
    init(insight: PatternInsight, simulated: Bool, explains: Bool = true) {
        self.init(.init(insight.confidence), sampleSize: insight.stats.sampleSize, simulated: simulated, explains: explains)
    }

    /// One session's score on a progress trend.
    init(point: SkillPoint, explains: Bool = true) {
        self.init(.init(point.confidence), sampleSize: point.sampleSize, simulated: point.session.isSimulated,
                  explains: explains)
    }

    /// A whole session: the engine's overall 0–1 confidence over the deliveries it found.
    init(session result: AnalysisResult, explains: Bool = true) {
        let usable = result.deliveries.filter { $0.reviewState != .rejected }.count
        if usable == 0 {
            self.init(.notMeasurable, simulated: result.engine.isSimulated, explains: explains)
        } else {
            self.init(value: result.overallConfidence, sampleSize: usable, simulated: result.engine.isSimulated,
                      explains: explains)
        }
    }

    /// A single measurement on one ball, or "not measurable" when the engine had nothing.
    init(measurement confidence: Double?, simulated: Bool, explains: Bool = true) {
        if let confidence {
            self.init(value: confidence, simulated: simulated, explains: explains)
        } else {
            self.init(.notMeasurable, simulated: simulated, explains: explains)
        }
    }
}
