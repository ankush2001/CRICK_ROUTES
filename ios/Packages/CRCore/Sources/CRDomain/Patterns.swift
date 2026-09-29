import Foundation
import CRContract

public enum ShotIntent: String, Codable, Sendable, CaseIterable {
    case leave = "LEAVE"
    case defend = "DEFEND"
    case attack = "ATTACK"
}

extension ShotType {
    /// `nil` when the shot type carries no reliable intent (`other` / `unknown`).
    public var intent: ShotIntent? {
        switch self {
        case .leave: .leave
        case .forwardDefence, .backDefence: .defend
        case .other, .unknown: nil
        default: .attack
        }
    }
}

// MARK: - Config (mirror of contract/config/patterns.v1.json)

public struct PatternConfig: Codable, Sendable, Equatable {
    public var configVersion: String
    public var id: String
    /// Below this many usable deliveries, no pattern is reported at all.
    public var sessionMinimumDeliveries: Int
    public var rules: [PatternRule]
}

public struct PatternRule: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case focusArea = "FOCUS_AREA", strength = "STRENGTH" }

    /// Which deliveries the rule is about. `nil` = no restriction.
    public struct Scope: Codable, Sendable, Equatable {
        public var length: [LengthZone]?
        public var line: [LineZone]?
        public var intent: [ShotIntent]?
        public var bowlerTypes: [BowlerType]?
    }

    /// What counts as a "hit" within the scope. Every specified condition must hold.
    public struct Signal: Codable, Sendable, Equatable {
        public var contactTiming: [ContactTiming]?
        public var contactQuality: [ContactQuality]?
        public var initialMovement: [InitialMovement]?
        public var shotIntent: [ShotIntent]?
        public var headStabilityBelow: Double?
        public var balanceBelow: Double?
    }

    public struct Copy: Codable, Sendable, Equatable {
        /// Supports `{n}`, `{hits}`, `{rate}`, `{baseline}` (percentages are whole numbers).
        public var observation: String
        public var interpretation: String
        public var impact: String
        public var recommendation: String
    }

    public var id: String
    public var kind: Kind
    public var title: String
    public var scope: Scope
    public var signal: Signal
    public var minSamples: Int
    public var minRate: Double
    public var minLiftOverBaseline: Double
    public var minConfidence: Double
    public var copy: Copy
    public var drillId: String
}

// MARK: - Output

/// Inputs a rule can need. Used to explain *why* something is not measurable.
public enum AnalysisRequirement: String, Sendable, Hashable, CaseIterable {
    case pitchLocation, shotType, bowlerInfo, contactTiming, contactQuality, initialMovement, headStability, balance
    case shotDirection

    public var userFacingName: String {
        switch self {
        case .pitchLocation: "where the ball pitched"
        case .shotType: "shot type"
        case .bowlerInfo: "bowler type"
        case .contactTiming: "contact timing"
        case .contactQuality: "contact quality"
        case .initialMovement: "foot movement"
        case .headStability: "head movement"
        case .balance: "balance"
        case .shotDirection: "shot direction"
        }
    }
}

public enum ConfidenceLevel: String, Sendable, Comparable {
    case low = "LOW", medium = "MEDIUM", high = "HIGH"

    private var rank: Int { switch self { case .low: 0; case .medium: 1; case .high: 2 } }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }

    static func from(sampleSize n: Int, meanConfidence c: Double) -> ConfidenceLevel {
        if n >= 20 && c >= 0.8 { return .high }
        if n >= 10 && c >= 0.65 { return .medium }
        return .low
    }
}

public struct PatternStats: Sendable, Equatable {
    public var sampleSize: Int
    public var hits: Int
    public var rate: Double
    public var baselineSampleSize: Int
    public var baselineRate: Double?
    public var meanConfidence: Double
}

/// Observation → interpretation → impact → recommendation, always with its evidence.
public struct PatternInsight: Sendable, Equatable, Identifiable {
    public var id: String { ruleId }
    public var ruleId: String
    public var kind: PatternRule.Kind
    public var title: String
    public var observation: String
    public var interpretation: String
    public var impact: String
    public var recommendation: String
    public var drillId: String
    /// Deliveries that matched the signal — what the Evidence Reel plays.
    public var evidenceDeliveryIds: [String]
    /// Every delivery the rule looked at.
    public var scopeDeliveryIds: [String]
    public var stats: PatternStats
    public var confidence: ConfidenceLevel
}

public enum PatternOutcome: Sendable, Equatable {
    case detected(PatternInsight)
    case notDetected(ruleId: String, PatternStats)
    case insufficientSample(ruleId: String, have: Int, need: Int)
    case notMeasurable(ruleId: String, missing: Set<AnalysisRequirement>)
    case insufficientSession(have: Int, need: Int)
}

// MARK: - Evaluator

public struct PatternEvaluator: Sendable {
    public let config: PatternConfig
    public let zones: ZoneClassifier

    public init(config: PatternConfig, zones: ZoneClassifier) {
        self.config = config
        self.zones = zones
    }

    /// Detected insights only, focus areas first, most confident first.
    public func insights(for result: AnalysisResult) -> [PatternInsight] {
        evaluate(result).compactMap { if case .detected(let i) = $0 { i } else { nil } }
            .sorted { a, b in
                if a.kind != b.kind { return a.kind == .focusArea }
                if a.confidence != b.confidence { return a.confidence > b.confidence }
                return a.stats.rate > b.stats.rate
            }
    }

    public func evaluate(_ result: AnalysisResult) -> [PatternOutcome] {
        let usable = result.deliveries.filter { $0.reviewState != .rejected }
        guard usable.count >= config.sessionMinimumDeliveries else {
            return [.insufficientSession(have: usable.count, need: config.sessionMinimumDeliveries)]
        }
        return config.rules.map { evaluate($0, deliveries: usable, in: result) }
    }

    func evaluate(_ rule: PatternRule, deliveries: [Delivery], in result: AnalysisResult) -> PatternOutcome {
        var scoped: [(Delivery, hit: Bool, confidence: Double)] = []
        var baselineHits = 0, baselineCount = 0
        var missing = Set<AnalysisRequirement>()

        for delivery in deliveries {
            let bowler = result.bowler(for: delivery)
            let scope = inScope(delivery, bowler: bowler, rule: rule)
            let signal = matchesSignal(delivery, rule: rule)

            switch (scope, signal) {
            case (.unknown(let reasons), _):
                missing.formUnion(reasons)
            case (_, .unknown(let reasons)):
                missing.formUnion(reasons)
            case (.yes(let c1), .yes(let hit, let c2)):
                scoped.append((delivery, hit, min(c1, c2)))
            case (.no, .yes(let hit, _)):
                baselineCount += 1
                if hit { baselineHits += 1 }
            }
        }

        let n = scoped.count
        if n == 0 && !missing.isEmpty {
            return .notMeasurable(ruleId: rule.id, missing: missing)
        }
        guard n >= rule.minSamples else {
            return .insufficientSample(ruleId: rule.id, have: n, need: rule.minSamples)
        }

        let hits = scoped.filter(\.hit)
        let rate = Double(hits.count) / Double(n)
        let baselineRate = baselineCount >= rule.minSamples ? Double(baselineHits) / Double(baselineCount) : nil
        let meanConfidence = scoped.map(\.confidence).reduce(0, +) / Double(n)
        let stats = PatternStats(sampleSize: n, hits: hits.count, rate: rate, baselineSampleSize: baselineCount,
                                 baselineRate: baselineRate, meanConfidence: meanConfidence)

        let liftOK: Bool
        if rule.minLiftOverBaseline > 0 {
            // A pattern that is just as common everywhere else isn't specific to this scope.
            guard let baselineRate else { return .notDetected(ruleId: rule.id, stats) }
            liftOK = rate - baselineRate >= rule.minLiftOverBaseline
        } else {
            liftOK = true
        }
        guard rate >= rule.minRate, liftOK else { return .notDetected(ruleId: rule.id, stats) }

        return .detected(PatternInsight(
            ruleId: rule.id, kind: rule.kind, title: rule.title,
            observation: Self.fill(rule.copy.observation, stats),
            interpretation: rule.copy.interpretation, impact: rule.copy.impact,
            recommendation: rule.copy.recommendation, drillId: rule.drillId,
            evidenceDeliveryIds: hits.map(\.0.id), scopeDeliveryIds: scoped.map(\.0.id),
            stats: stats, confidence: .from(sampleSize: n, meanConfidence: meanConfidence)))
    }

    // MARK: Predicates

    private enum Match { case yes(Double), no, unknown(Set<AnalysisRequirement>) }
    private enum SignalMatch { case yes(hit: Bool, confidence: Double), unknown(Set<AnalysisRequirement>) }

    private func inScope(_ d: Delivery, bowler: Bowler?, rule: PatternRule) -> Match {
        let s = rule.scope, minC = rule.minConfidence
        var confidence = 1.0
        var missing = Set<AnalysisRequirement>()
        var outOfScope = false

        if s.length != nil || s.line != nil {
            if let z = zones.zones(of: d, bowler: bowler), z.confidence >= minC {
                confidence = min(confidence, z.confidence)
                if let allowed = s.length, !allowed.contains(z.length) { outOfScope = true }
                if let allowed = s.line, !allowed.contains(z.line) { outOfScope = true }
            } else {
                missing.insert(.pitchLocation)
            }
        }
        if let allowed = s.intent {
            if let shot = d.shot?.type, shot.confidence >= minC, let intent = shot.value.intent {
                confidence = min(confidence, shot.confidence)
                if !allowed.contains(intent) { outOfScope = true }
            } else {
                missing.insert(.shotType)
            }
        }
        if let allowed = s.bowlerTypes {
            if let type = bowler?.type { if !allowed.contains(type) { outOfScope = true } }
            else { missing.insert(.bowlerInfo) }
        }
        // A delivery already known to be out of scope doesn't need the missing fields.
        if outOfScope { return .no }
        return missing.isEmpty ? .yes(confidence) : .unknown(missing)
    }

    private func matchesSignal(_ d: Delivery, rule: PatternRule) -> SignalMatch {
        let s = rule.signal, minC = rule.minConfidence
        var hit = true
        var confidence = 1.0
        var missing = Set<AnalysisRequirement>()

        func check<V>(_ m: Measured<V>?, _ req: AnalysisRequirement, _ test: (V) -> Bool) {
            guard let m, m.confidence >= minC else { missing.insert(req); return }
            confidence = min(confidence, m.confidence)
            if !test(m.value) { hit = false }
        }

        if let allowed = s.contactTiming { check(d.contact?.timing, .contactTiming) { allowed.contains($0) } }
        if let allowed = s.contactQuality { check(d.contact?.quality, .contactQuality) { allowed.contains($0) } }
        if let allowed = s.initialMovement { check(d.movement?.initial, .initialMovement) { allowed.contains($0) } }
        if let allowed = s.shotIntent {
            check(d.shot?.type, .shotType) { $0.intent.map(allowed.contains) ?? false }
        }
        if let limit = s.headStabilityBelow { check(d.movement?.headStability, .headStability) { $0 < limit } }
        if let limit = s.balanceBelow { check(d.movement?.balanceAtContact, .balance) { $0 < limit } }

        return missing.isEmpty ? .yes(hit: hit, confidence: confidence) : .unknown(missing)
    }

    static func fill(_ template: String, _ s: PatternStats) -> String {
        func pct(_ v: Double) -> String { String(Int((v * 100).rounded())) }
        return template
            .replacingOccurrences(of: "{n}", with: String(s.sampleSize))
            .replacingOccurrences(of: "{hits}", with: String(s.hits))
            .replacingOccurrences(of: "{rate}", with: pct(s.rate))
            .replacingOccurrences(of: "{baseline}", with: s.baselineRate.map(pct) ?? "—")
    }
}
