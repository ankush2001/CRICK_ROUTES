import Foundation
import CRContract
import CRDomain

/// Turns a pose time series into a contract `AnalysisResult`. Pure and deterministic, so the
/// whole engine can be tested with synthetic keypoint sequences (no video, no Vision).
///
/// Only what body pose supports is filled in: delivery timing, first movement, stride, head
/// stability and balance, each with its own confidence. Everything about the ball (where it
/// pitched, line and length, speed), contact, shot type and outcome is left out, which the
/// app shows as "not measurable". Nothing is simulated.
public enum PoseAnalysis {
    public static let engineID = "ondevice-pose"
    public static let engineVersion = "0.1.0"
    public static let capabilities: [Capability] = [.deliverySegmentation, .pose]
    /// Deliveries needed before patterns are worth showing (same as the metrics config and the mock engine).
    public static let sessionMinimumDeliveries = 12

    public static var engineInfo: EngineInfo {
        EngineInfo(id: engineID, version: engineVersion, isSimulated: false, capabilities: capabilities)
    }

    public static func result(for sequence: PoseSequence, context: AnalysisContext, createdAt: Date,
                              thresholds t: PoseThresholds = .standard) -> AnalysisResult {
        let input = VideoInput(
            captureProfile: context.captureProfile, cameraPosition: context.cameraPosition,
            fps: context.video?.fps ?? sequence.videoFPS,
            width: context.video?.width ?? sequence.width, height: context.video?.height ?? sequence.height,
            durationSeconds: context.video?.durationSeconds ?? sequence.durationSeconds,
            battingHand: context.battingHand, calibration: context.calibration)
        var result = AnalysisResult(
            analysisVersion: AnalysisResult.currentVersion, engine: engineInfo, sessionId: context.sessionId,
            createdAt: createdAt, status: .failed, input: input,
            context: SessionContext(mode: context.mode, bowlers: context.bowlers),
            overallConfidence: 0, deliveries: [], metrics: nil, warnings: [])

        let series = PoseSeriesBuilder.build(sequence, thresholds: t)
        guard series.presence >= t.minBatterPresence, series.legLength != nil else {
            result.failure = AnalysisFailure(
                code: .noBatterDetected,
                message: "We couldn't find a batter's whole body in this video, so nothing was measured.",
                recovery: "Film side-on from a tripod with the batter's whole body, feet included, in frame, then try again.")
            return result
        }

        let windows = PoseSegmentation.deliveries(series, duration: input.durationSeconds, thresholds: t)
        guard !windows.isEmpty else {
            result.failure = AnalysisFailure(
                code: .noDeliveriesDetected,
                message: "We followed the batter but found no deliveries: no still stance followed by a shot.",
                recovery: "Keep the camera still and start recording before the bowler runs in. Very small movements (like some leaves) can't be picked up yet.")
            return result
        }

        let captureFactor: Double = switch context.captureProfile {
        case .handheld: t.handheldFactor
        case .broadcast: t.broadcastFactor
        default: 1
        }
        let direction = PoseMetrics.bowlerDirection(
            camera: context.cameraPosition, hand: context.battingHand, series: series,
            stances: windows.map { $0.stanceStart...$0.onset }, thresholds: t)
        let onlyBowler = context.bowlers.count == 1 ? context.bowlers.first?.id : nil

        var perDelivery: [(Delivery, PoseDeliveryMetrics)] = []
        for (i, w) in windows.enumerated() {
            let m = PoseMetrics.measure(w, series: series, direction: direction, captureFactor: captureFactor,
                                        calibration: context.calibration, thresholds: t)
            let movement = Delivery.Movement(
                initial: m.firstMovement.map { Measured($0.value, confidence: $0.confidence, source: .estimated) },
                frontFootStrideM: m.strideMetres.map { Measured($0.value, confidence: $0.confidence, source: .estimated) },
                frontFootStrideLegLengths: m.strideLegLengths.map { Measured($0.value, confidence: $0.confidence, source: .estimated) },
                headStability: m.headStability.map { Measured($0.value, confidence: $0.confidence, source: .estimated) },
                balanceAtContact: m.balance.map { Measured($0.value, confidence: $0.confidence, source: .estimated) })
            let confidences = [w.confidence] + [m.firstMovement?.confidence, m.headStability?.confidence, m.balance?.confidence].compactMap { $0 }
            perDelivery.append((Delivery(
                id: String(format: "d%03d", i + 1), index: i + 1, bowlerId: onlyBowler,
                timing: Delivery.Timing(start: round3(w.start), end: round3(w.end)),
                movement: movement.isEmpty ? nil : movement,
                overallConfidence: PoseConfidence.round(confidences.reduce(0, +) / Double(confidences.count))), m))
        }
        result.deliveries = perDelivery.map(\.0)
        result.failure = nil
        result.overallConfidence = PoseConfidence.round(result.deliveries.map(\.overallConfidence).reduce(0, +) / Double(result.deliveries.count))
        result.metrics = sessionMetrics(perDelivery)
        result.warnings = warnings(series: series, context: context, input: input, deliveries: result.deliveries.count)
        StrikerGaps.annotate(&result, frames: sequence.frames, preRoll: t.preRollSeconds)

        if result.deliveries.count < sessionMinimumDeliveries {
            result.status = .insufficientData
        } else if result.overallConfidence < 0.45 {
            result.status = .lowConfidence
        } else {
            // The ball isn't tracked, so some parts of the analysis are always missing.
            result.status = .partiallyAnalyzed
        }
        return result
    }

    // MARK: Session metrics

    /// Session summaries, each with its sample size (deliveries measured) and a confidence
    /// (the mean of those deliveries' confidences). A summary with no measured deliveries is left out.
    static func sessionMetrics(_ items: [(Delivery, PoseDeliveryMetrics)]) -> [EngineMetric]? {
        func metric(_ id: String, unit: String, _ pick: (PoseDeliveryMetrics) -> PoseReading<Double>?,
                    combine: ([Double]) -> Double) -> EngineMetric? {
            let got = items.compactMap { d, m in pick(m).map { (d.id, $0) } }
            guard !got.isEmpty else { return nil }
            return EngineMetric(
                id: id, value: (combine(got.map(\.1.value)) * 100).rounded() / 100, unit: unit, sampleSize: got.count,
                confidence: PoseConfidence.round(got.map(\.1.confidence).reduce(0, +) / Double(got.count)),
                evidenceDeliveryIds: got.map(\.0))
        }
        let forwardShare = metric("pose_forward_first_movement_share", unit: "share", {
            $0.firstMovement.map { PoseReading(value: $0.value == .forward ? 1 : 0, confidence: $0.confidence) }
        }, combine: { $0.reduce(0, +) / Double($0.count) })
        let out = [
            forwardShare,
            metric("pose_front_foot_stride_leg_lengths", unit: "leg lengths", \.strideLegLengths, combine: { median($0) ?? 0 }),
            metric("pose_head_stability", unit: "0-1", \.headStability, combine: { median($0) ?? 0 }),
            metric("pose_balance", unit: "0-1", \.balance, combine: { median($0) ?? 0 }),
        ].compactMap { $0 }
        return out.isEmpty ? nil : out
    }

    // MARK: Warnings

    static func warnings(series: PoseSeries, context: AnalysisContext, input: VideoInput,
                         deliveries: Int) -> [AnalysisWarning] {
        var w: [AnalysisWarning] = [
            AnalysisWarning(
                code: .ballNotDetected,
                message: "On-device analysis (beta) follows your body only. Where the ball pitched, its line and length, and its speed are not measurable yet.",
                affects: [.pitchLocation, .ballSpeed]),
        ]
        if deliveries < sessionMinimumDeliveries {
            w.append(AnalysisWarning(
                code: .insufficientDeliveries,
                message: "Only \(deliveries) \(deliveries == 1 ? "delivery was" : "deliveries were") found. Patterns need at least \(sessionMinimumDeliveries): record a longer session.",
                affects: []))
        }
        // No direction to the bowler (filmed from behind, or no camera side given) needs no
        // warning of its own: first movement shows as "not measured" with the metric's fix hint.
        if context.captureProfile == .handheld {
            w.append(AnalysisWarning(
                code: .cameraMoving,
                message: "A handheld camera moves with you, so body movement is less certain. A tripod helps.",
                affects: [.pose]))
        }
        if input.fps < 25 {
            w.append(AnalysisWarning(
                code: .lowFPS,
                message: "At \(Int(input.fps)) frames a second, quick movements are blurred and timed coarsely.",
                affects: [.pose, .deliverySegmentation]))
        }
        if series.otherPersonShare > 0.3 {
            w.append(AnalysisWarning(
                code: .multipleBatters,
                message: "Someone else was often in frame near the batter. We followed the person at the batter's usual spot; check the deliveries look right.",
                affects: [.pose, .deliverySegmentation]))
        }
        return w
    }

    static func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
}
