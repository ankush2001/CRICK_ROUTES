import Foundation
import CRContract
import CRDomain

/// Combines the pose analysis and the ball analysis of one video into one contract result.
///
/// Pose deliveries (found from the batter's body) and ball deliveries (found from the ball's
/// flight) are matched by time: a ball released inside a pose delivery's window belongs to it.
/// Balls with no matching pose delivery become deliveries of their own (from behind the bowler
/// the batter is often too small for pose). Length and, since 0.3.0, speed (beta, with a 95 %
/// range, docs/SPEED.md) come from the ball; line stays "not measurable" (docs/BALL_TRACKING.md §6).
public enum OnDeviceAnalysis {
    /// Kept as the pose engine's id: the app labels results with this id "On-device (beta)".
    public static let engineID = PoseAnalysis.engineID
    public static let engineVersion = "0.3.0"

    /// `BALL_SPEED` only when at least one speed was really measured.
    public static func engineInfo(ballRan: Bool, speedMeasured: Bool = false) -> EngineInfo {
        EngineInfo(id: engineID, version: engineVersion, isSimulated: false,
                   capabilities: PoseAnalysis.capabilities + (ballRan ? [.pitchLocation] : []) + (speedMeasured ? [.ballSpeed] : []))
    }

    public static func combine(pose: AnalysisResult, ball: BallSession, context: AnalysisContext,
                               thresholds t: BallThresholds = .standard) -> AnalysisResult {
        var result = pose
        result.analysisVersion = AnalysisResult.currentVersion
        if let why = ball.skipped {
            result.engine = engineInfo(ballRan: false)
            if let w = skippedWarning(why, t) { result.warnings.append(w) }
            return result
        }
        result.engine = engineInfo(ballRan: true)
        let poseFailed = pose.status == .failed
        // The pose result's "ball not measured" warning stays; once a length is measured it is
        // narrowed to line and speed below (`ballWarnings`).
        var warnings = pose.warnings.filter { $0.code != .insufficientDeliveries }
        if ball.deliveries.isEmpty {
            warnings.append(AnalysisWarning(
                code: .ballNotDetected,
                message: "No bowled ball was found in this video, so length was not measured. Keep the phone still behind the bowler with the whole pitch in view.",
                affects: [.pitchLocation, .ballSpeed]))
            if poseFailed { result.warnings = warnings; return result }
        }

        // Merge by time.
        let poseDeliveries = poseFailed ? [] : pose.deliveries
        var items: [(delivery: Delivery, poseId: String?)] = poseDeliveries.map { ($0, $0.id) }
        var unmatched: [BallDelivery] = []
        var usedPose = Set<Int>()
        let onlyBowler = context.bowlers.count == 1 ? context.bowlers[0].id : nil
        for b in ball.deliveries {
            if let i = items.indices.first(where: { !usedPose.contains($0) && items[$0].poseId != nil
                && items[$0].delivery.timing.start <= b.ball.release && b.ball.release <= items[$0].delivery.timing.end }) {
                usedPose.insert(i)
                var d = items[i].delivery
                attach(b, to: &d)
                items[i].delivery = d
            } else {
                unmatched.append(b)
            }
        }
        let duration = pose.input.durationSeconds
        for b in unmatched {
            var d = Delivery(id: "tmp", index: 0, bowlerId: onlyBowler,
                             timing: Delivery.Timing(start: max(0, b.ball.release - 1.0), end: min(duration > 0 ? duration : .infinity, b.ball.lastSeen + 0.6)),
                             overallConfidence: b.trackConfidence)
            attach(b, to: &d)
            items.append((d, nil))
        }
        items.sort { $0.delivery.timing.start < $1.delivery.timing.start }
        // Ball-only windows never overlap their neighbours.
        var merged: [(delivery: Delivery, poseId: String?)] = []
        // A delivery whose ball bounces after the next delivery starts (a pose window stretched by
        // `attach`, or a ball-only window) first pushes back the start of a following pose delivery with no ball (from behind the bowler those are often run-ups),
        // as long as that one keeps a window. One that lies wholly inside the ball's flight can't be
        // a delivery of its own (one ball at a time) and is dropped. Anything else is clamped below
        // and the ball loses its bounce.
        var k = 0
        while k + 1 < items.count {
            let a = items[k].delivery.timing, next = items[k + 1]
            // A ball-only window needs to reach its bounce; a pose window was already stretched to it.
            let need = items[k].poseId == nil ? (a.bounce.map { PoseAnalysis.round3($0 + 0.05) } ?? a.end) : a.end
            if next.poseId != nil, next.delivery.timing.release == nil, a.release != nil, need > next.delivery.timing.start {
                if need < next.delivery.timing.end {
                    items[k + 1].delivery.timing.start = need
                } else {
                    items.remove(at: k + 1)
                    continue
                }
            }
            k += 1
        }
        for (i, item) in items.enumerated() {
            var d = item.delivery
            if item.poseId == nil {
                if let prev = merged.last { d.timing.start = max(d.timing.start, prev.delivery.timing.end) }
                if i + 1 < items.count { d.timing.end = min(d.timing.end, items[i + 1].delivery.timing.start) }
                if let r = d.timing.release, r < d.timing.start || r > d.timing.end { continue }
                if let bnc = d.timing.bounce, bnc > d.timing.end { d.timing.bounce = nil }
            } else if i + 1 < items.count, d.timing.end > items[i + 1].delivery.timing.start {
                // A pose delivery stretched to its ball's bounce (`attach`) must not overlap the next one.
                d.timing.end = max(d.timing.start, items[i + 1].delivery.timing.start)
            }
            // A bounce outside the window is dropped, and with it everything measured from it.
            if let bnc = d.timing.bounce, bnc > d.timing.end { d.timing.bounce = nil }
            if d.timing.bounce == nil, var b = d.ball, b.lengthM != nil || b.speedKph != nil {
                b.lengthM = nil; b.speedKph = nil; b.speedRangeKph = nil; b.speedMethod = nil
                d.ball = b.pitch == nil ? nil : b
            }
            merged.append((d, item.poseId))
        }
        var idMap: [String: String] = [:]
        result.deliveries = merged.enumerated().map { i, item in
            var d = item.delivery
            d.index = i + 1
            d.id = String(format: "d%03d", i + 1)
            d.timing.start = PoseAnalysis.round3(d.timing.start)
            d.timing.end = PoseAnalysis.round3(d.timing.end)
            if let p = item.poseId { idMap[p] = d.id }
            return d
        }

        // Ball warnings, naming the balls (by their new number).
        func numbers(_ pick: (BallDelivery) -> Bool) -> [Int] {
            ball.deliveries.filter(pick).compactMap { b in
                result.deliveries.first { $0.timing.release.map { abs($0 - PoseAnalysis.round3(b.ball.release)) < 1e-6 } ?? false }?.index
            }
        }
        let noBounce = numbers { $0.gap == .bounceNotFound }
        if !noBounce.isEmpty {
            warnings.append(AnalysisWarning(code: .bounceNotFound,
                message: "\(ballList(noBounce)): no bounce was seen (a full ball, or the bounce hidden by the batter), so length is not measurable.",
                affects: [.pitchLocation]))
        }
        let outOfFrame = numbers { $0.gap == .ballOutOfFrame }
        if !outOfFrame.isEmpty {
            warnings.append(AnalysisWarning(code: .ballOutOfFrame,
                message: "\(ballList(outOfFrame)): the ball left the picture before it bounced, so length is not measurable. Keep the whole pitch in view.",
                affects: [.pitchLocation]))
        }
        let uncertain = numbers { if case .tooUncertain = $0.gap { true } else { false } }
        if !uncertain.isEmpty {
            warnings.append(AnalysisWarning(code: .stumpsNotVisible,
                message: "\(ballList(uncertain)): the pitch calibration was too uncertain where the ball bounced, so length is not shown. A higher phone and clear taps on both sets of stumps help.",
                affects: [.pitchLocation]))
        }
        // Speed: one warning per reason, naming the tracked balls that have no speed.
        var speedGaps: [(reason: SpeedGapReason, balls: [Int])] = []
        func addGap(_ reason: SpeedGapReason, _ n: Int) {
            if let i = speedGaps.firstIndex(where: { $0.reason == reason }) { speedGaps[i].balls.append(n) } else { speedGaps.append((reason, [n])) }
        }
        for d in result.deliveries where d.timing.release != nil && d.ball?.speedKph == nil {
            let b = ball.deliveries.first { abs(PoseAnalysis.round3($0.ball.release) - (d.timing.release ?? -1)) < 1e-6 }
            // A speed dropped with its bounce (outside the delivery's window) has no gap of its own.
            addGap(b?.speed == nil ? speedReason(b?.speedGap) : .notMeasured, d.index)
        }
        // Live mode's calibration segments: a stretch after the phone moved (and before a
        // recalibration), or whose taps didn't fit, measured nothing. Say so, naming its balls.
        for s in ball.uncalibrated {
            // Deliveries pose found there (no ball could be tracked without a calibration).
            let inside = result.deliveries.filter { $0.timing.release == nil && $0.ball == nil && s.range.contains($0.timing.start) }.map(\.index)
            let moved = s.reason != .calibrationFailed
            let when = "between \(clock(s.range.lowerBound)) and \(s.range.upperBound.isFinite ? clock(s.range.upperBound) : "the end")"
            let why = moved ? "the phone had moved and wasn't recalibrated" : "the taps for that stretch didn't fit the pitch"
            warnings.append(AnalysisWarning(code: .cameraMoving,
                message: inside.isEmpty
                    ? "\(when.prefix(1).uppercased() + when.dropFirst()) \(why), so no ball there was measured. Recalibrate after the phone moves."
                    : "\(ballList(inside)): \(why) (\(when)), so length and speed weren't measured. Recalibrate after the phone moves.",
                affects: [.pitchLocation, .ballSpeed]))
            inside.forEach { addGap(moved ? .phoneMoved : .calibrationFailed, $0) }
        }
        for g in speedGaps {
            warnings.append(AnalysisWarning(code: .speedNotMeasurable,
                message: "\(ballList(g.balls.sorted())): \(g.reason.warningText).", affects: [.ballSpeed]))
        }
        let speedMeasured = result.deliveries.contains { $0.ball?.speedKph != nil }
        result.engine = engineInfo(ballRan: true, speedMeasured: speedMeasured)

        if result.deliveries.isEmpty {
            result.warnings = warnings
            return result
        }
        result.failure = nil
        result.overallConfidence = PoseConfidence.round(result.deliveries.map(\.overallConfidence).reduce(0, +) / Double(result.deliveries.count))
        let poseMetrics = (pose.metrics ?? []).map { m -> EngineMetric in
            var m = m
            m.evidenceDeliveryIds = m.evidenceDeliveryIds.compactMap { idMap[$0] }
            return m
        }
        let all = poseMetrics + ballMetrics(result.deliveries)
        result.metrics = all.isEmpty ? nil : all
        let n = result.deliveries.count
        if n < PoseAnalysis.sessionMinimumDeliveries {
            warnings.append(AnalysisWarning(
                code: .insufficientDeliveries,
                message: "Only \(n) \(n == 1 ? "delivery was" : "deliveries were") found. Patterns need at least \(PoseAnalysis.sessionMinimumDeliveries): record a longer session.",
                affects: []))
        }
        result.warnings = ballWarnings(warnings, lengthMeasured: result.deliveries.contains { $0.ball?.lengthM != nil },
                                       speedMeasured: speedMeasured)
        if n < PoseAnalysis.sessionMinimumDeliveries {
            result.status = .insufficientData
        } else if result.overallConfidence < 0.45 {
            result.status = .lowConfidence
        } else {
            result.status = .partiallyAnalyzed   // line, speed, contact and shots are not measured
        }
        return result
    }

    /// Said instead of the pose engine's "…its line and length, and its speed are not measurable
    /// yet" once the ball pass has measured a length: only line and speed are still unmeasured.
    public static let lineAndSpeedNotMeasured = "On-device analysis (beta) measures your body and how far down the pitch each ball bounced (its length). Line and speed are not measurable yet."
    /// Speeds measured but no length (every bounce too uncertain to place on the pitch).
    public static let lineAndLengthNotMeasured = "On-device analysis (beta) measures your body and, as an estimate with a range, how fast each ball was bowled. Line is not measurable yet, and length couldn't be measured on these balls."
    /// Said once speeds are measured too: only line is still unmeasured.
    public static let lineNotMeasured = "On-device analysis (beta) measures your body, how far down the pitch each ball bounced (its length) and, as an estimate with a range, how fast it was bowled. Line is not measurable yet."

    /// The pose result's warning says nothing about the ball is measurable. With a length
    /// measured that contradicts the length strip, so it says line and speed only; with no length
    /// measured, the full wording stays.
    static func ballWarnings(_ warnings: [AnalysisWarning], lengthMeasured: Bool, speedMeasured: Bool = false) -> [AnalysisWarning] {
        guard lengthMeasured || speedMeasured else { return warnings }
        return warnings.map { w in
            guard w.code == .ballNotDetected else { return w }
            if speedMeasured { return AnalysisWarning(code: .ballNotDetected, message: lengthMeasured ? lineNotMeasured : lineAndLengthNotMeasured, affects: [.pitchLocation]) }
            return AnalysisWarning(code: .ballNotDetected, message: lineAndSpeedNotMeasured, affects: [.pitchLocation, .ballSpeed])
        }
    }

    /// The words for a ball's missing speed.
    static func speedReason(_ gap: SpeedGap?) -> SpeedGapReason {
        switch gap {
        case .bounceNotFound: .bounceNotFound
        case .ballOutOfFrame: .ballOutOfFrame
        case .tooFewFrames: .tooFewFrames
        case .fitFailed, .implausible: .fitFailed
        case .rangeTooWide: .rangeTooWide
        case nil: .notMeasured
        }
    }

    static func attach(_ b: BallDelivery, to d: inout Delivery) {
        let release = PoseAnalysis.round3(b.ball.release)
        d.timing.release = release
        if let bounce = b.ball.bounce?.time {
            // A pose window can end before its ball bounces (the batter is still again): stretch it
            // to the bounce, so a length or speed never comes without its bounce time (the merge
            // then keeps windows from overlapping). ML.md §5 found this on the founder's d4.
            if bounce > d.timing.end, b.length != nil || b.speed != nil { d.timing.end = PoseAnalysis.round3(bounce + 0.05) }
            if bounce <= d.timing.end { d.timing.bounce = PoseAnalysis.round3(bounce) }
        }
        var confidences = [d.overallConfidence]
        var ball = Delivery.Ball()
        if let l = b.length {
            ball.lengthM = Measured(l.metres, confidence: l.confidence, source: .estimated)
            confidences.append(l.confidence)
        }
        if let s = b.speed {
            ball.speedKph = Measured(s.kph, confidence: s.confidence, source: .estimated)
            ball.speedRangeKph = [s.lowKph, s.highKph]
            ball.speedMethod = .bounceFit
            confidences.append(s.confidence)
        }
        if ball.lengthM != nil || ball.speedKph != nil { d.ball = ball }
        d.overallConfidence = PoseConfidence.round(confidences.reduce(0, +) / Double(confidences.count))
    }

    /// Session summaries with their sample sizes: the median length over measured balls, and the
    /// share of tracked balls whose length could be measured.
    static func ballMetrics(_ deliveries: [Delivery]) -> [EngineMetric] {
        let tracked = deliveries.filter { $0.timing.release != nil }
        guard !tracked.isEmpty else { return [] }
        let speeds = tracked.compactMap { d in d.ball?.speedKph.map { (d.id, $0) } }
        var speedMetrics: [EngineMetric] = []
        if let median = ballMedian(speeds.map(\.1.value)) {
            speedMetrics.append(EngineMetric(
                id: "ball_speed_kph_median", value: (median * 10).rounded() / 10, unit: "km/h", sampleSize: speeds.count,
                confidence: PoseConfidence.round(speeds.map(\.1.confidence).reduce(0, +) / Double(speeds.count)),
                evidenceDeliveryIds: speeds.map(\.0)))
            speedMetrics.append(EngineMetric(
                id: "ball_speed_measured_share", value: (Double(speeds.count) / Double(tracked.count) * 100).rounded() / 100,
                unit: "share", sampleSize: tracked.count,
                confidence: PoseConfidence.round(tracked.map(\.overallConfidence).reduce(0, +) / Double(tracked.count)),
                evidenceDeliveryIds: tracked.map(\.id)))
        }
        let measured = tracked.compactMap { d in d.ball?.lengthM.map { (d.id, $0) } }
        var out: [EngineMetric] = []
        if let median = ballMedian(measured.map(\.1.value)) {
            out.append(EngineMetric(
                id: "ball_length_m_median", value: (median * 100).rounded() / 100, unit: "m", sampleSize: measured.count,
                confidence: PoseConfidence.round(measured.map(\.1.confidence).reduce(0, +) / Double(measured.count)),
                evidenceDeliveryIds: measured.map(\.0)))
        }
        out.append(EngineMetric(
            id: "ball_length_measured_share", value: (Double(measured.count) / Double(tracked.count) * 100).rounded() / 100,
            unit: "share", sampleSize: tracked.count,
            confidence: PoseConfidence.round(tracked.map(\.overallConfidence).reduce(0, +) / Double(tracked.count)),
            evidenceDeliveryIds: tracked.map(\.id)))
        return out + speedMetrics
    }

    /// "1:05" for 65 s into the video.
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    static func ballList(_ n: [Int]) -> String {
        n.count == 1 ? "Ball \(n[0])" : "Balls " + n.dropLast().map(String.init).joined(separator: ", ") + " and \(n.last!)"
    }

    static func skippedWarning(_ why: BallSession.Skipped, _ t: BallThresholds) -> AnalysisWarning? {
        switch why {
        case .notBehindBowler:
            return nil   // the pose result already says where the ball pitched isn't measured
        case .lowFPS(let fps):
            return AnalysisWarning(code: .lowFPS,
                message: "The pitch map and speed need \(Int(t.minFPS)) frames a second or more (240 is best); this video is \(Int(fps.rounded())).",
                affects: [.pitchLocation, .ballSpeed])
        case .noCalibration:
            return AnalysisWarning(code: .noCalibration,
                message: "To measure where each ball pitched and how fast it was, tap the stumps and crease ends at both ends before recording.",
                affects: [.pitchLocation, .ballSpeed])
        case .calibrationFailed:
            return AnalysisWarning(code: .stumpsNotVisible,
                message: "The taps at the two ends didn't fit the pitch, so length and speed weren't measured. Make sure both sets of stumps are in view and tap them again without moving the phone.",
                affects: [.pitchLocation, .ballSpeed])
        case .lensNotCorrected:
            return AnalysisWarning(code: .lensNotCorrected,
                message: "This was filmed with a wide (fisheye) view, which bends the pitch, and we don't have a checked lens profile for it yet, so length and speed are not measurable. Film in the camera's Standard (Dewarp) view next time.",
                affects: [.pitchLocation, .ballSpeed])
        }
    }
}

/// The on-device engine: Apple Vision body pose plus, for clips filmed from behind the bowler
/// with a both-ends calibration, the classical ball tracker for length. Runs after recording
/// (decision D7), on the phone. `isSimulated` is false; every value is `ESTIMATED` until validated.
public actor OnDeviceAnalyticsEngine: AnalyticsEngine {
    public nonisolated let descriptor = EngineDescriptor(
        id: OnDeviceAnalysis.engineID, version: OnDeviceAnalysis.engineVersion, isSimulated: false,
        capabilities: Set(PoseAnalysis.capabilities + [.pitchLocation]))

    private struct Job {
        var url: URL
        var context: AnalysisContext
        var status: AnalysisStatus = .uploaded
        var result: AnalysisResult?
        var submittedAt: Date
    }

    private let poseSource: any PoseSource
    private let ballSource: any BallFrameSource
    private let zones: ZoneClassifier?
    private let sampleRate: Double
    private let poseThresholds: PoseThresholds
    private let ballThresholds: BallThresholds
    private let now: @Sendable () -> Date
    private var jobs: [AnalysisJobID: Job] = [:]

    public init(poseSource: any PoseSource, ballSource: any BallFrameSource, zones: ZoneClassifier? = nil,
                sampleRate: Double = 15, poseThresholds: PoseThresholds = .standard, ballThresholds: BallThresholds = .standard,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.poseSource = poseSource
        self.ballSource = ballSource
        self.zones = zones
        self.sampleRate = sampleRate
        self.poseThresholds = poseThresholds
        self.ballThresholds = ballThresholds
        self.now = now
    }

    public func submit(videoURL: URL, context: AnalysisContext) async throws -> AnalysisJobID {
        let id = AnalysisJobID(rawValue: "ondevice_\(context.sessionId)_\(jobs.count + 1)")
        jobs[id] = Job(url: videoURL, context: context, submittedAt: now())
        return id
    }

    public nonisolated func progress(of job: AnalysisJobID) -> AsyncThrowingStream<AnalysisProgress, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { await self.run(job, continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func result(of job: AnalysisJobID) async throws -> AnalysisResult {
        guard let state = jobs[job] else { throw PoseEngineError.unknownJob }
        guard AnalysisLifecycle.terminal.contains(state.status), let result = state.result else { throw PoseEngineError.notReady }
        return result
    }

    public func cancel(_ job: AnalysisJobID) async {}

    private func run(_ id: AnalysisJobID, _ out: AsyncThrowingStream<AnalysisProgress, Error>.Continuation) async {
        do {
            guard let job = jobs[id] else { throw PoseEngineError.unknownJob }
            try advance(id, to: .queued)
            out.yield(AnalysisProgress(status: .queued, fraction: 0))
            try advance(id, to: .processing)
            out.yield(AnalysisProgress(status: .processing, stage: .preparingVideo, fraction: 0))
            // Conformed slow motion (Camera Link): analyse in real time, report in file seconds.
            let factor = job.context.slowMotionFactor
            let ctx = job.context.inRealTime()
            let poseSource: any PoseSource = factor > 1 ? SlowMotionPoseSource(base: self.poseSource, factor: factor) : self.poseSource
            let ballSource: any BallFrameSource = factor > 1 ? SlowMotionBallFrameSource(base: self.ballSource, factor: factor) : self.ballSource
            let ballMayRun = ctx.cameraPosition == .behindBowler
                && (ctx.calibration?.method == .tapStumpsBothEnds
                    || ctx.calibrationSegments.contains { $0.calibration?.method == .tapStumpsBothEnds })
            let poseShare = ballMayRun ? 0.45 : 0.85

            let pose: AnalysisResult
            var poseFrames: [PoseFrame] = []
            do {
                let seq = try await poseSource.poses(in: job.url, sampleRate: sampleRate) { f in
                    out.yield(AnalysisProgress(status: .processing, stage: .preparingVideo, fraction: f * poseShare))
                }
                poseFrames = seq.frames
                pose = PoseAnalysis.result(for: seq, context: ctx, createdAt: job.submittedAt, thresholds: poseThresholds)
            } catch let error as PoseSourceError {
                pose = PoseAnalyticsEngine.failed(context: ctx, createdAt: job.submittedAt, error)
            }
            try Task.checkCancellation()
            try advance(id, to: .processing)
            out.yield(AnalysisProgress(status: .processing, stage: .detectingDeliveries, fraction: poseShare + 0.02))

            let ball: BallSession
            do {
                ball = try await BallAnalysis.run(url: job.url, context: ctx, source: ballSource, zones: zones,
                                                  thresholds: ballThresholds) { f in
                    out.yield(AnalysisProgress(status: .processing, stage: .detectingDeliveries, fraction: poseShare + 0.02 + f * (0.93 - poseShare)))
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                ball = BallSession()   // unreadable for the ball pass: reported as "no ball found"
            }
            try advance(id, to: .processing)
            out.yield(AnalysisProgress(status: .processing, stage: .generatingInsights, fraction: 0.96))
            var combined = OnDeviceAnalysis.combine(pose: pose, ball: ball, context: ctx, thresholds: ballThresholds)
            // Ball-only deliveries (no body measurements) learn why from the striker crop's frames.
            StrikerGaps.annotate(&combined, frames: poseFrames, preRoll: poseThresholds.preRollSeconds)
            var result = combined.timingsInFileSeconds(factor: factor)
            result.input.capture = job.context.capture
            jobs[id]?.result = result
            try advance(id, to: result.status)
            out.yield(AnalysisProgress(status: result.status, fraction: 1))
            out.finish()
        } catch {
            out.finish(throwing: error)
        }
    }

    private func advance(_ id: AnalysisJobID, to next: AnalysisStatus) throws {
        guard let current = jobs[id]?.status else { throw PoseEngineError.unknownJob }
        jobs[id]?.status = try AnalysisLifecycle.transition(from: current, to: next)
    }
}
