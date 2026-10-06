import Foundation
import CRContract

/// Why a ball has no speed (contract 1.3 `SPEED_NOT_MEASURABLE`, docs/SPEED.md). The engine
/// writes `warningText` after the ball numbers ("Balls 4 and 7: no bounce was seen, …"), and the
/// app reads the reason back from it, so the words live here, shared by both.
public enum SpeedGapReason: String, Sendable, CaseIterable, Equatable {
    /// Tracked, but no bounce: nothing anchors the distance.
    case bounceNotFound
    /// The ball left the picture before it bounced.
    case ballOutOfFrame
    /// Too few frames between the hand and the bounce.
    case tooFewFrames
    /// The flight fit failed or found something a ball doesn't do.
    case fitFailed
    /// The 95 % range was too wide to be useful (usually the calibration).
    case rangeTooWide
    /// Whole video: no both-ends calibration.
    case noCalibration
    /// Whole video: the taps didn't fit the pitch.
    case calibrationFailed
    /// Whole video: under 120 fps.
    case lowFPS
    /// No ball was tracked for this delivery (or in the whole video).
    case ballNotFound
    /// Live mode: the phone had moved and wasn't recalibrated when this ball was bowled (`CAMERA_MOVING`).
    case phoneMoved
    /// Tracked, but no reason was given.
    case notMeasured

    /// What the engine says after "Ball n: " (per-ball reasons only).
    public var warningText: String {
        switch self {
        case .bounceNotFound: "no bounce was seen, so speed is not measurable (the bounce fixes how far the ball travelled)"
        case .ballOutOfFrame: "the ball left the picture before it bounced, so speed is not measurable"
        case .tooFewFrames: "too few frames of the ball before it bounced, so speed is not measurable"
        case .fitFailed: "the ball's flight couldn't be fitted reliably, so speed is not measurable"
        case .rangeTooWide: "the speed's likely range was too wide to be useful, so it is not shown"
        case .noCalibration: "no calibration, so speed is not measurable"
        case .calibrationFailed: "the calibration didn't fit, so speed is not measurable"
        case .lowFPS: "the frame rate is too low, so speed is not measurable"
        case .ballNotFound: "no ball was found, so speed is not measurable"
        case .phoneMoved: "the phone had moved and wasn't recalibrated, so speed is not measurable"
        case .notMeasured: "speed is not measurable"
        }
    }

    /// The reason a `SPEED_NOT_MEASURABLE` message gives, if it is one of ours.
    public static func from(warning message: String) -> SpeedGapReason? {
        allCases.first { $0 != .notMeasured && message.contains($0.warningText) }
            ?? (message.contains(SpeedGapReason.notMeasured.warningText) ? .notMeasured : nil)
    }
}

/// The session's ball speeds for results from a real engine (contract 1.3): every measured ball
/// with its 95 % range, the median and the fastest with their sample sizes, and every ball with no
/// speed and why. Never a bare number: a speed without a range is left out.
public struct SpeedSummary: Sendable, Equatable {
    public struct Reading: Sendable, Equatable, Identifiable {
        public var id: String { deliveryId }
        public var deliveryId: String
        public var index: Int
        public var kph: Double
        public var lowKph: Double
        public var highKph: Double
        /// Never above `SpeedSummary.confidenceCap`.
        public var confidence: Double
        public var method: SpeedMethod?
    }

    public struct Unmeasured: Sendable, Equatable, Identifiable {
        public var id: String { deliveryId }
        public var deliveryId: String
        public var index: Int
        public var reason: SpeedGapReason
    }

    /// The median over measured balls, with a typical range (the median of each ball's range
    /// half-width: the balls share most of their error, the calibration, so it doesn't shrink with more balls).
    public struct Median: Sendable, Equatable {
        public var kph: Double
        public var lowKph: Double
        public var highKph: Double
        public var sampleSize: Int
        public var confidence: Double
        public var level: ConfidenceLevel
    }

    /// Measured balls, in delivery order.
    public var readings: [Reading]
    /// Balls with no speed and why, in delivery order. Empty when `sessionReason` explains them all.
    public var unmeasured: [Unmeasured]
    /// Why no ball in the video has a speed (the ball pass didn't run, or found nothing).
    public var sessionReason: SpeedGapReason?
    public var median: Median?
    /// The fastest measured ball (by its estimate), with its own range.
    public var fastest: Reading?
    /// Deliveries the summary covers.
    public var deliveryCount: Int

    /// Mirrors the engine's `BallThresholds.unvalidatedSpeedCap` (a test keeps them equal): inside
    /// "Medium", never "High", until a radar-gun session (docs/SPEED.md §7) says otherwise.
    public static let confidenceCap = 0.75

    public var measuredCount: Int { readings.count }

    public func reading(for deliveryId: String) -> Reading? { readings.first { $0.deliveryId == deliveryId } }

    public func reason(for deliveryId: String) -> SpeedGapReason? {
        if reading(for: deliveryId) != nil { return nil }
        return unmeasured.first { $0.deliveryId == deliveryId }?.reason ?? sessionReason
    }

    /// Unmeasured balls grouped by reason, in the order the reasons first appear.
    public var unmeasuredByReason: [(reason: SpeedGapReason, indices: [Int])] {
        var out: [(reason: SpeedGapReason, indices: [Int])] = []
        for u in unmeasured {
            if let i = out.firstIndex(where: { $0.reason == u.reason }) { out[i].indices.append(u.index) }
            else { out.append((u.reason, [u.index])) }
        }
        return out
    }

    /// The summary for a result, or nil when it doesn't apply: simulated data (its demo speeds
    /// have no range), or a real result with no ball pass asked for (side-on pose only) and no speed.
    public static func make(result: AnalysisResult) -> SpeedSummary? {
        guard !result.engine.isSimulated else { return nil }
        let deliveries = result.deliveries.filter { $0.reviewState != .rejected }.sorted { $0.index < $1.index }
        let anySpeed = deliveries.contains { $0.ball?.speedKph != nil && $0.ball?.speedRange != nil }
        guard anySpeed || result.input.cameraPosition == .behindBowler else { return nil }

        var named: [Int: SpeedGapReason] = [:]
        var whole: Set<SpeedGapReason> = []
        for w in result.warnings {
            let balls = LengthStrip.ballNumbers(in: w.message)
            switch w.code {
            case .speedNotMeasurable:
                let reason = SpeedGapReason.from(warning: w.message) ?? .notMeasured
                if balls.isEmpty { whole.insert(reason) } else { balls.forEach { named[$0] = named[$0] ?? reason } }
            case .noCalibration: whole.insert(.noCalibration)
            case .stumpsNotVisible where balls.isEmpty: whole.insert(.calibrationFailed)
            case .lowFPS: whole.insert(.lowFPS)
            case .ballNotDetected where !deliveries.contains(where: { $0.timing.release != nil }): whole.insert(.ballNotFound)
            default: break
            }
        }
        let sessionReason: SpeedGapReason? = anySpeed ? nil
            : [SpeedGapReason.noCalibration, .lowFPS, .calibrationFailed, .ballNotFound].first { whole.contains($0) }
                ?? (deliveries.contains { $0.timing.release != nil } ? nil : .ballNotFound)

        var readings: [Reading] = []
        var unmeasured: [Unmeasured] = []
        for d in deliveries {
            if let s = d.ball?.speedKph, let r = d.ball?.speedRange {
                readings.append(Reading(deliveryId: d.id, index: d.index, kph: s.value, lowKph: r.lowerBound, highKph: r.upperBound,
                                        confidence: min(s.confidence, confidenceCap), method: d.ball?.speedMethod))
            } else if sessionReason == nil {
                let reason = named[d.index] ?? (d.timing.release != nil ? .notMeasured : .ballNotFound)
                unmeasured.append(Unmeasured(deliveryId: d.id, index: d.index, reason: reason))
            }
        }

        var median: Median?
        if let m = LengthStrip.medianOf(readings.map(\.kph)), let half = LengthStrip.medianOf(readings.map { ($0.highKph - $0.lowKph) / 2 }) {
            let c = readings.map(\.confidence).reduce(0, +) / Double(readings.count)
            median = Median(kph: round1(m), lowKph: round1(m - half), highKph: round1(m + half), sampleSize: readings.count,
                            confidence: c, level: .from(sampleSize: readings.count, meanConfidence: c))
        }
        return SpeedSummary(readings: readings, unmeasured: unmeasured, sessionReason: sessionReason, median: median,
                            fastest: readings.max { $0.kph < $1.kph }, deliveryCount: deliveries.count)
    }

    static func round1(_ v: Double) -> Double { (v * 10).rounded() / 10 }

    // MARK: Words

    /// "≈ 112 km/h · 104–120": the estimate always with its range, whole km/h.
    public static func text(kph: Double, low: Double, high: Double) -> String {
        "≈ \(whole(kph)) km/h · \(whole(low))–\(whole(high))"
    }

    /// For VoiceOver: "About 112 kilometres per hour, likely between 104 and 120".
    public static func spoken(kph: Double, low: Double, high: Double) -> String {
        "About \(whole(kph)) kilometres per hour, likely between \(whole(low)) and \(whole(high))"
    }

    static func whole(_ v: Double) -> Int { Int(v.rounded()) }
}
