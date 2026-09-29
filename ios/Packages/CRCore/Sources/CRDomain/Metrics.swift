import Foundation
import CRContract

// MARK: - Config (mirror of contract/config/metrics.v1.json)

/// Skill metrics: one number (or one spread) per skill, never an overall score.
/// Every threshold lives in the JSON so iOS and Android share one definition.
public struct MetricsConfig: Codable, Sendable, Equatable {
    public struct ScoreBands: Codable, Sendable, Equatable {
        /// Scores at or above this use the "strong" observation.
        public var strong: Int
        /// Scores at or above this (and below `strong`) use "steady"; lower scores use "focus".
        public var steady: Int
    }

    public var configVersion: String
    public var id: String
    /// Below this many usable deliveries, no metric is reported at all.
    public var sessionMinimumDeliveries: Int
    public var defaultMinSamples: Int
    /// Measurements below this confidence are left out of every metric.
    public var defaultMinConfidence: Double
    public var scoreBands: ScoreBands
    /// Appended to "how it's calculated" when balls were left out. Supports `{excluded}`, `{minConfidence}`.
    public var excludedNote: String
    /// How to fix each missing input, keyed by `AnalysisRequirement` raw value.
    public var fixHints: [String: String]
    public var metrics: [MetricDefinition]

    public static func decode(from data: Data) throws -> MetricsConfig {
        try JSONDecoder().decode(MetricsConfig.self, from: data)
    }

    public func hint(for requirement: AnalysisRequirement) -> String? {
        fixHints[requirement.rawValue]
    }

    public func definition(_ id: String) -> MetricDefinition? {
        metrics.first { $0.id == id }
    }
}

public struct MetricDefinition: Codable, Sendable, Equatable, Identifiable {
    /// How the metric is computed. Unknown kinds (from a newer config) are skipped, not fatal.
    public enum Kind: String, ContractEnum {
        /// First movement suits the length: forward to fuller balls, back to shorter ones.
        case lengthMatchedMovement = "LENGTH_MATCHED_MOVEMENT"
        /// Share of balls where a 0–1 pose measure is at or above a threshold.
        case shareAtOrAbove = "SHARE_AT_OR_ABOVE"
        /// Share of shots (filtered by intent) with a successful contact.
        case contactSuccess = "CONTACT_SUCCESS"
        /// Leaves outside off plus plays at balls on the stumps.
        case shotSelection = "SHOT_SELECTION"
        /// Off / straight / leg spread of shot direction. A distribution, not a score.
        case directionDistribution = "DIRECTION_DISTRIBUTION"
        case unknown = "UNKNOWN"
    }

    public enum Measure: String, ContractEnum {
        case headStability = "HEAD_STABILITY"
        case balance = "BALANCE"
        case unknown = "UNKNOWN"
    }

    public struct LengthMovement: Codable, Sendable, Equatable {
        public var lengths: [LengthZone]
        public var movements: [InitialMovement]
    }

    /// Zone filter. `nil` = any.
    public struct ZoneScope: Codable, Sendable, Equatable {
        public var length: [LengthZone]?
        public var line: [LineZone]?

        public func contains(_ z: DeliveryZones) -> Bool {
            (length?.contains(z.length) ?? true) && (line?.contains(z.line) ?? true)
        }
    }

    /// Kind-specific settings. Only the fields a kind uses need to be present.
    public struct Params: Codable, Sendable, Equatable {
        public var lengthMovements: [LengthMovement]?
        public var measure: Measure?
        public var threshold: Double?
        public var intents: [ShotIntent]?
        public var successQualities: [ContactQuality]?
        public var successTimings: [ContactTiming]?
        public var includeLabelledRuns: Bool?
        public var leaveScope: ZoneScope?
        public var playScope: ZoneScope?
        public var straightHalfWidthDeg: Double?
        public var concentratedShare: Double?
    }

    public struct Copy: Codable, Sendable, Equatable {
        /// Plain-English method with the real numbers filled in.
        public var howCalculated: String
        /// Keyed by score band (`strong` / `steady` / `focus`) or, for distributions,
        /// `concentrated` / `balanced`.
        public var observation: [String: String]
        /// Caption for the Evidence Reel.
        public var evidence: String
        /// Sentence fragments joined into `{breakdown}` (shot selection).
        public var parts: [String: String]?
        /// Appended to the observation when the user has labelled runs (`{runs}`, `{runsBalls}`).
        public var runsNote: String?
        /// Appended when no runs are labelled yet.
        public var runsMissingNote: String?
    }

    public var id: String
    public var title: String
    public var category: String
    public var kind: Kind
    public var params: Params
    public var minSamples: Int?
    public var minConfidence: Double?
    public var drillIds: [String]
    public var copy: Copy
}

// MARK: - Output

public enum ScoringDirection: String, Sendable, CaseIterable, Identifiable {
    case off = "OFF", straight = "STRAIGHT", leg = "LEG"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .off: "Off side"
        case .straight: "Straight"
        case .leg: "Leg side"
        }
    }

    /// Fits "Most of your shots went ___".
    public var phrase: String {
        switch self {
        case .off: "to the off side"
        case .straight: "straight"
        case .leg: "to the leg side"
        }
    }
}

public struct DirectionShare: Sendable, Equatable, Identifiable {
    public var id: String { direction.rawValue }
    public var direction: ScoringDirection
    public var count: Int
    /// 0...1 of the metric's sample.
    public var share: Double
    /// Whole-number percentage; the three always add up to 100.
    public var percent: Int
    /// Runs from user-labelled balls only. `nil` when none of this bucket's balls are labelled.
    public var labelledRuns: Int?
}

public enum SkillMetricValue: Sendable, Equatable {
    /// 0–100.
    case score(Int)
    case distribution([DirectionShare])
}

public enum ScoreBand: String, Sendable, Equatable {
    case strong, steady, focus
}

public struct LabelledRuns: Sendable, Equatable {
    /// Balls in the sample whose runs the user labelled.
    public var balls: Int
    public var runs: Int
}

public struct SkillMetricResult: Sendable, Equatable, Identifiable {
    public var id: String { metricId }
    public var metricId: String
    public var title: String
    public var category: String
    public var value: SkillMetricValue
    /// `nil` for distributions.
    public var band: ScoreBand?
    public var sampleSize: Int
    public var meanConfidence: Double
    public var confidence: ConfidenceLevel
    public var howCalculated: String
    public var observation: String
    /// Every delivery the number is based on.
    public var sampleDeliveryIds: [String]
    /// What "Watch the N balls" plays: the balls that fell short, or the whole sample when
    /// none did (and always for distributions).
    public var evidenceDeliveryIds: [String]
    public var evidenceTitle: String
    /// Balls that could have counted but lacked a confident measurement.
    public var excludedCount: Int
    public var labelledRuns: LabelledRuns?
    public var drillIds: [String]
}

public enum SkillMetricOutcome: Sendable, Equatable {
    case measured(SkillMetricResult)
    /// Some balls were measurable but not enough to say anything. `missing` names what the
    /// other balls lacked (may be empty when the session simply had too few relevant balls).
    case insufficientSample(metricId: String, have: Int, need: Int, missing: Set<AnalysisRequirement>)
    case notMeasurable(metricId: String, missing: Set<AnalysisRequirement>)
    case insufficientSession(have: Int, need: Int)

    public var metricId: String? {
        switch self {
        case .measured(let r): r.metricId
        case .insufficientSample(let id, _, _, _), .notMeasurable(let id, _): id
        case .insufficientSession: nil
        }
    }
}

// MARK: - Evaluator

public struct SkillMetricEvaluator: Sendable {
    public let config: MetricsConfig
    public let zones: ZoneClassifier

    public init(config: MetricsConfig, zones: ZoneClassifier) {
        self.config = config
        self.zones = zones
    }

    /// One outcome per known metric, in config order — or a single `.insufficientSession`.
    /// Rejected deliveries ("not a delivery") never count.
    public func evaluate(_ result: AnalysisResult) -> [SkillMetricOutcome] {
        let usable = result.deliveries.filter { $0.reviewState != .rejected }
        guard usable.count >= config.sessionMinimumDeliveries else {
            return [.insufficientSession(have: usable.count, need: config.sessionMinimumDeliveries)]
        }
        return config.metrics.compactMap { evaluate($0, deliveries: usable, in: result) }
    }

    /// Measured metrics only.
    public func measured(_ result: AnalysisResult) -> [SkillMetricResult] {
        evaluate(result).compactMap { if case .measured(let r) = $0 { r } else { nil } }
    }

    // MARK: Per metric

    private enum Decision { case leave, play }

    private struct Sample {
        var id: String
        var success: Bool
        var confidence: Double
        var direction: ScoringDirection?
        var decision: Decision?
        var labelledRuns: Int?
    }

    private enum Classification {
        case outOfScope
        case missing(Set<AnalysisRequirement>)
        case counted(Sample)
    }

    func evaluate(_ def: MetricDefinition, deliveries: [Delivery], in result: AnalysisResult) -> SkillMetricOutcome? {
        guard def.kind != .unknown else { return nil }
        let minC = def.minConfidence ?? config.defaultMinConfidence
        let minN = def.minSamples ?? config.defaultMinSamples

        var samples: [Sample] = []
        var missing = Set<AnalysisRequirement>()
        var excluded = 0
        for d in deliveries {
            switch classify(d, bowler: result.bowler(for: d), def: def, minC: minC) {
            case .outOfScope: continue
            case .missing(let m): missing.formUnion(m); excluded += 1
            case .counted(let s): samples.append(s)
            }
        }

        let n = samples.count
        if n == 0 && !missing.isEmpty { return .notMeasurable(metricId: def.id, missing: missing) }
        guard n >= minN else { return .insufficientSample(metricId: def.id, have: n, need: minN, missing: missing) }

        let hits = samples.filter(\.success)
        let meanConfidence = samples.map(\.confidence).reduce(0, +) / Double(n)
        var values: [String: String] = [
            "n": "\(n)", "hits": "\(hits.count)", "misses": "\(n - hits.count)",
            "excluded": "\(excluded)", "minConfidence": Self.percent(minC),
        ]

        let value: SkillMetricValue
        let band: ScoreBand?
        let observationKey: String
        var evidence = samples.filter { !$0.success }.map(\.id)
        var evidenceTitle = def.copy.evidence

        if def.kind == .directionDistribution {
            let buckets = Self.distribution(samples)
            value = .distribution(buckets)
            band = nil
            for b in buckets {
                let key = b.direction.rawValue.lowercased()
                values[key] = "\(b.percent)"
                values["\(key)N"] = "\(b.count)"
            }
            let top = buckets.max { $0.count < $1.count }!
            values["topZone"] = top.direction.phrase
            values["topShare"] = "\(top.percent)"
            values["straightDeg"] = Self.number(def.params.straightHalfWidthDeg ?? 0)
            observationKey = top.share >= (def.params.concentratedShare ?? 0.6) ? "concentrated" : "balanced"
            evidence = samples.map(\.id)
        } else {
            let score = Int((Double(hits.count) / Double(n) * 100).rounded())
            value = .score(score)
            let b: ScoreBand = score >= config.scoreBands.strong ? .strong : (score >= config.scoreBands.steady ? .steady : .focus)
            band = b
            observationKey = b.rawValue
            values["score"] = "\(score)"
            if evidence.isEmpty {
                evidence = samples.map(\.id)
                evidenceTitle = "All \(n) balls counted"
            }
        }

        if let threshold = def.params.threshold { values["threshold"] = String(format: "%.2f", threshold) }
        if def.kind == .shotSelection { addShotSelectionValues(samples, copy: def.copy, into: &values) }

        var labelled: LabelledRuns?
        var runsSuffix = ""
        if def.params.includeLabelledRuns == true {
            let withRuns = samples.compactMap(\.labelledRuns)
            values["runsBalls"] = "\(withRuns.count)"
            values["runs"] = "\(withRuns.reduce(0, +))"
            if withRuns.isEmpty {
                runsSuffix = def.copy.runsMissingNote ?? ""
            } else {
                labelled = LabelledRuns(balls: withRuns.count, runs: withRuns.reduce(0, +))
                runsSuffix = def.copy.runsNote ?? ""
            }
        }

        var how = Self.fill(def.copy.howCalculated, values)
        if excluded > 0 { how += Self.fill(config.excludedNote, values) }
        let observation = Self.fill((def.copy.observation[observationKey] ?? "") + runsSuffix, values)

        return .measured(SkillMetricResult(
            metricId: def.id, title: def.title, category: def.category, value: value, band: band,
            sampleSize: n, meanConfidence: meanConfidence,
            confidence: .from(sampleSize: n, meanConfidence: meanConfidence),
            howCalculated: how, observation: observation,
            sampleDeliveryIds: samples.map(\.id), evidenceDeliveryIds: evidence, evidenceTitle: evidenceTitle,
            excludedCount: excluded, labelledRuns: labelled, drillIds: def.drillIds))
    }

    private func addShotSelectionValues(_ samples: [Sample], copy: MetricDefinition.Copy, into values: inout [String: String]) {
        let leaveBalls = samples.filter { $0.decision == .leave }
        let playBalls = samples.filter { $0.decision == .play }
        values["leaveN"] = "\(leaveBalls.count)"
        values["leaves"] = "\(leaveBalls.filter(\.success).count)"
        values["playN"] = "\(playBalls.count)"
        values["plays"] = "\(playBalls.filter(\.success).count)"
        // Only mention a group that actually had balls in it.
        var parts: [String] = []
        if !leaveBalls.isEmpty, let p = copy.parts?["leave"] { parts.append(Self.fill(p, values)) }
        if !playBalls.isEmpty, let p = copy.parts?["play"] { parts.append(Self.fill(p, values)) }
        values["breakdown"] = parts.joined(separator: "; ")
    }

    // MARK: Classification

    private func usable<V>(_ m: Measured<V>?, _ minC: Double) -> Measured<V>? {
        guard let m, m.confidence >= minC else { return nil }
        return m
    }

    private func classify(_ d: Delivery, bowler: Bowler?, def: MetricDefinition, minC: Double) -> Classification {
        let p = def.params
        var missing = Set<AnalysisRequirement>()
        var confidence = 1.0

        func zone() -> DeliveryZones? {
            guard let z = zones.zones(of: d, bowler: bowler), z.confidence >= minC else {
                missing.insert(.pitchLocation); return nil
            }
            confidence = min(confidence, z.confidence)
            return z
        }
        func intent() -> ShotIntent? {
            guard let shot = usable(d.shot?.type, minC), let intent = shot.value.intent else {
                missing.insert(.shotType); return nil
            }
            confidence = min(confidence, shot.confidence)
            return intent
        }
        func value<V: ContractEnum>(_ m: Measured<V>?, _ req: AnalysisRequirement) -> V? {
            guard let m = usable(m, minC), m.value != .unknown else { missing.insert(req); return nil }
            confidence = min(confidence, m.confidence)
            return m.value
        }
        func labelledRuns() -> Int? {
            guard p.includeLabelledRuns == true, let runs = d.outcome?.runs, runs.source == .userLabeled else { return nil }
            return runs.value
        }

        switch def.kind {
        case .lengthMatchedMovement:
            let z = zone()
            let rule = z.flatMap { z in p.lengthMovements?.first { $0.lengths.contains(z.length) } }
            if z != nil && rule == nil { return .outOfScope }
            let movement = value(d.movement?.initial, .initialMovement)
            guard missing.isEmpty, let rule, let movement else { return .missing(missing) }
            return .counted(Sample(id: d.id, success: rule.movements.contains(movement), confidence: confidence))

        case .shareAtOrAbove:
            let (measured, req): (Measured<Double>?, AnalysisRequirement) = switch p.measure {
            case .headStability: (d.movement?.headStability, .headStability)
            case .balance: (d.movement?.balanceAtContact, .balance)
            default: (nil, .balance)
            }
            guard p.measure != .unknown, let threshold = p.threshold else { return .outOfScope }
            guard let m = usable(measured, minC) else { return .missing([req]) }
            return .counted(Sample(id: d.id, success: m.value >= threshold, confidence: m.confidence))

        case .contactSuccess:
            let i = intent()
            if let i, let allowed = p.intents, !allowed.contains(i) { return .outOfScope }
            let quality = value(d.contact?.quality, .contactQuality)
            let timing: ContactTiming? = p.successTimings == nil ? nil : value(d.contact?.timing, .contactTiming)
            guard missing.isEmpty, let quality else { return .missing(missing) }
            let ok = (p.successQualities ?? []).contains(quality) && (p.successTimings.map { t in timing.map(t.contains) ?? false } ?? true)
            return .counted(Sample(id: d.id, success: ok, confidence: confidence, labelledRuns: labelledRuns()))

        case .shotSelection:
            let z = zone()
            var decision: Decision?
            if let z {
                if p.leaveScope?.contains(z) == true { decision = .leave }
                else if p.playScope?.contains(z) == true { decision = .play }
                else { return .outOfScope }
            }
            let i = intent()
            guard missing.isEmpty, let decision, let i else { return .missing(missing) }
            let ok = decision == .leave ? i == .leave : i != .leave
            return .counted(Sample(id: d.id, success: ok, confidence: confidence, decision: decision))

        case .directionDistribution:
            let i = intent()
            if let i, let allowed = p.intents, !allowed.contains(i) { return .outOfScope }
            let direction = usable(d.shot?.directionDeg, minC)
            if direction == nil { missing.insert(.shotDirection) }
            guard missing.isEmpty, let direction else { return .missing(missing) }
            confidence = min(confidence, direction.confidence)
            let half = p.straightHalfWidthDeg ?? 20
            let bucket: ScoringDirection = abs(direction.value) <= half ? .straight : (direction.value > 0 ? .off : .leg)
            return .counted(Sample(id: d.id, success: true, confidence: confidence, direction: bucket,
                                   labelledRuns: labelledRuns()))

        case .unknown:
            return .outOfScope
        }
    }

    // MARK: Helpers

    private static func distribution(_ samples: [Sample]) -> [DirectionShare] {
        let n = samples.count
        let counts = ScoringDirection.allCases.map { dir in samples.filter { $0.direction == dir } }
        // Largest-remainder rounding so the three percentages add up to exactly 100.
        let exact = counts.map { Double($0.count) / Double(max(n, 1)) * 100 }
        var percents = exact.map { Int($0.rounded(.down)) }
        let order = exact.indices.sorted { exact[$0] - Double(percents[$0]) > exact[$1] - Double(percents[$1]) }
        for i in order.prefix(max(0, 100 - percents.reduce(0, +))) where n > 0 { percents[i] += 1 }
        return ScoringDirection.allCases.enumerated().map { i, dir in
            let runs = counts[i].compactMap(\.labelledRuns)
            return DirectionShare(direction: dir, count: counts[i].count,
                                  share: Double(counts[i].count) / Double(max(n, 1)), percent: percents[i],
                                  labelledRuns: runs.isEmpty ? nil : runs.reduce(0, +))
        }
    }

    static func fill(_ template: String, _ values: [String: String]) -> String {
        values.reduce(template) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }

    static func percent(_ v: Double) -> String { String(Int((v * 100).rounded())) }

    static func number(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}
