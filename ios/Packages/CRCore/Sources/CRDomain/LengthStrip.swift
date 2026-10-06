import Foundation
import CRContract

/// Why a ball has no length on the length strip (docs/HOW_TO_RECORD.md §9 reasons).
public enum LengthGapReason: String, Sendable, CaseIterable, Equatable {
    /// The ball was tracked but its landing wasn't seen (`BOUNCE_NOT_FOUND`).
    case bounceNotFound
    /// The ball left the picture before it bounced (`BALL_OUT_OF_FRAME`).
    case ballOutOfFrame
    /// The calibration was too uncertain where this ball bounced (`STUMPS_NOT_VISIBLE` naming the ball).
    case calibrationUncertain
    /// No both-ends calibration: the user skipped it (`NO_CALIBRATION`).
    case noCalibration
    /// The taps didn't fit the pitch (`STUMPS_NOT_VISIBLE` for the whole video).
    case calibrationFailed
    /// Under 120 fps (`LOW_FPS`).
    case lowFPS
    /// The tracker found no ball for this delivery (or in the whole video, `BALL_NOT_DETECTED`).
    case ballNotFound
    /// Live mode: the phone had moved and wasn't recalibrated (`CAMERA_MOVING` naming the ball).
    case phoneMoved
    /// Tracked, but no reason was given.
    case notMeasured
}

/// The length-only pitch map: where each ball pitched along the pitch, from the batter's stumps,
/// for results that measured length but not line (contract 1.2 `ball.lengthM`). It never has a
/// lateral position, so nothing built from it can draw a line.
public struct LengthStrip: Sendable, Equatable {
    public struct Marker: Sendable, Equatable, Identifiable {
        public var id: String { deliveryId }
        public var deliveryId: String
        public var index: Int
        public var metres: Double
        /// The engine's confidence, never above `LengthStrip.confidenceCap`.
        public var confidence: Double
        public var zone: LengthZone?
    }

    public struct ZoneCount: Sendable, Equatable, Identifiable {
        public var id: LengthZone { zone }
        public var zone: LengthZone
        public var minM: Double?
        public var maxM: Double?
        public var count: Int
        public var deliveryIds: [String]
    }

    public struct Unmeasured: Sendable, Equatable, Identifiable {
        public var id: String { deliveryId }
        public var deliveryId: String
        public var index: Int
        public var reason: LengthGapReason
    }

    public struct Median: Sendable, Equatable {
        public var metres: Double
        public var sampleSize: Int
        public var confidence: Double
        public var level: ConfidenceLevel
    }

    /// Measured balls, in delivery order.
    public var markers: [Marker]
    /// Measured balls per zone of `config`, in the config's order (zones with no balls included).
    public var zoneCounts: [ZoneCount]
    /// Balls with no length and why, in delivery order. Empty when `sessionReason` explains them all.
    public var unmeasured: [Unmeasured]
    /// Why no ball in the video could be measured (the ball pass didn't run, or found nothing).
    public var sessionReason: LengthGapReason?
    public var median: Median?
    /// Deliveries the strip covers (every usable delivery).
    public var deliveryCount: Int
    /// The zone bands the strip is drawn with.
    public var config: ZoneConfig

    /// No length confidence goes above this until the validation day (D5, docs/BALL_TRACKING.md §7):
    /// inside "Medium", never "High". Mirrors the engine's `BallThresholds.unvalidatedLengthCap`
    /// (a test keeps them equal) and also caps results saved before it.
    public static let confidenceCap = 0.75

    public var measuredCount: Int { markers.count }

    public func marker(for deliveryId: String) -> Marker? { markers.first { $0.deliveryId == deliveryId } }
    public func reason(for deliveryId: String) -> LengthGapReason? {
        if marker(for: deliveryId) != nil { return nil }
        return unmeasured.first { $0.deliveryId == deliveryId }?.reason ?? sessionReason
    }

    /// Unmeasured balls grouped by reason, in the order the reasons first appear.
    public var unmeasuredByReason: [(reason: LengthGapReason, indices: [Int])] {
        var out: [(reason: LengthGapReason, indices: [Int])] = []
        for u in unmeasured {
            if let i = out.firstIndex(where: { $0.reason == u.reason }) { out[i].indices.append(u.index) }
            else { out.append((u.reason, [u.index])) }
        }
        return out
    }

    /// Warning codes that only a ball pass reports.
    static let ballCodes: Set<WarningCode> = [.bounceNotFound, .ballOutOfFrame, .stumpsNotVisible, .noCalibration, .lowFPS]

    /// The strip for a result, or nil when it doesn't apply: the result has line (the full pitch
    /// map draws it), is simulated, or no ball pass was asked for (side-on pose only).
    public static func make(result: AnalysisResult, zones: ZoneClassifier) -> LengthStrip? {
        let deliveries = result.deliveries.filter { $0.reviewState != .rejected }.sorted { $0.index < $1.index }
        if deliveries.contains(where: { $0.ball?.pitch != nil }) { return nil }
        let anyLength = deliveries.contains { $0.ball?.lengthM != nil }
        let ballPassRan = !result.engine.isSimulated && result.engine.capabilities.contains(.pitchLocation)
        let ballPassSkipped = !result.engine.isSimulated && result.input.cameraPosition == .behindBowler
            && result.warnings.contains { ballCodes.contains($0.code) }
        guard anyLength || ballPassRan || ballPassSkipped else { return nil }

        let bowlers = Dictionary(result.context.bowlers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let allSpin = !result.context.bowlers.isEmpty && result.context.bowlers.allSatisfy { $0.type == .spin }
        let config = allSpin ? zones.spin : zones.pace

        // Per-ball reasons: the engine's warnings name the balls ("Ball 3: …", "Balls 2, 4 and 5: …").
        var named: [Int: LengthGapReason] = [:]
        var whole: Set<LengthGapReason> = []
        for w in result.warnings {
            let balls = ballNumbers(in: w.message)
            switch w.code {
            case .bounceNotFound: balls.forEach { named[$0] = named[$0] ?? .bounceNotFound }
            case .ballOutOfFrame: balls.forEach { named[$0] = named[$0] ?? .ballOutOfFrame }
            case .stumpsNotVisible:
                if balls.isEmpty { whole.insert(.calibrationFailed) }
                else { balls.forEach { named[$0] = named[$0] ?? .calibrationUncertain } }
            case .noCalibration: whole.insert(.noCalibration)
            case .cameraMoving: balls.forEach { named[$0] = named[$0] ?? .phoneMoved }
            case .lowFPS where !ballPassRan: whole.insert(.lowFPS)
            // "Ball not detected" explains the whole video only when no ball was tracked at all;
            // once balls were (a release time), their own warnings say why each wasn't measured.
            case .ballNotDetected where !deliveries.contains(where: { $0.timing.release != nil }):
                whole.insert(.ballNotFound)
            default: break
            }
        }
        // When the ball pass didn't run, give the reason it couldn't (the pose result's own "ball
        // not detected" is only the last resort). Once anything was measured, the pass ran.
        let sessionReason: LengthGapReason? = anyLength ? nil
            : [LengthGapReason.noCalibration, .lowFPS, .calibrationFailed, .ballNotFound].first { whole.contains($0) }

        var markers: [Marker] = []
        var unmeasured: [Unmeasured] = []
        for d in deliveries {
            if let l = d.ball?.lengthM {
                let cfg = zones.config(for: d.bowlerId.flatMap { bowlers[$0] }?.type)
                markers.append(Marker(deliveryId: d.id, index: d.index, metres: l.value,
                                      confidence: min(l.confidence, confidenceCap), zone: zone(of: l.value, in: cfg)))
            } else if sessionReason == nil {
                let reason = named[d.index] ?? (d.timing.release != nil ? .notMeasured : .ballNotFound)
                unmeasured.append(Unmeasured(deliveryId: d.id, index: d.index, reason: reason))
            }
        }

        let zoneCounts = config.length.map { band in
            let ids = markers.filter { $0.zone == band.zone }.map(\.deliveryId)
            return ZoneCount(zone: band.zone, minM: band.minM, maxM: band.maxM, count: ids.count, deliveryIds: ids)
        }

        var median: Median?
        if let m = result.metrics?.first(where: { $0.id == "ball_length_m_median" }), m.sampleSize > 0 {
            let c = min(m.confidence, confidenceCap)
            median = Median(metres: m.value, sampleSize: m.sampleSize, confidence: c,
                            level: .from(sampleSize: m.sampleSize, meanConfidence: c))
        } else if let value = medianOf(markers.map(\.metres)) {
            let c = markers.map(\.confidence).reduce(0, +) / Double(markers.count)
            median = Median(metres: (value * 100).rounded() / 100, sampleSize: markers.count, confidence: c,
                            level: .from(sampleSize: markers.count, meanConfidence: c))
        }

        return LengthStrip(markers: markers, zoneCounts: zoneCounts, unmeasured: unmeasured, sessionReason: sessionReason,
                           median: median, deliveryCount: deliveries.count, config: config)
    }

    static func zone(of metres: Double, in config: ZoneConfig) -> LengthZone? {
        config.length.first { $0.contains(metres) }?.zone
    }

    static func medianOf(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted(), n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    /// The ball numbers an engine warning names before its colon: "Ball 3: …" → [3];
    /// "Balls 2, 4 and 5: …" → [2, 4, 5]. Empty for warnings about the whole video.
    public static func ballNumbers(in message: String) -> [Int] {
        guard let colon = message.firstIndex(of: ":") else { return [] }
        let head = message[..<colon]
        guard head.hasPrefix("Ball ") || head.hasPrefix("Balls ") else { return [] }
        return head.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }
}
