import Foundation
import CRContract
import CRDomain

/// The length of one delivery: where it bounced, how sure we are, and the zone it falls in.
public struct LengthReading: Sendable, Equatable {
    /// Distance of the bounce from the batter's stumps, metres.
    public var metres: Double
    /// One standard deviation of `metres`, from the calibration, the bounce pixel and frame, and the model.
    public var sigma: Double
    /// The chance the ball is really in `zone` (from `sigma`), capped until validated. 0...1.
    public var confidence: Double
    public var zone: LengthZone?
}

/// Why a tracked delivery has no length.
public enum LengthGap: Sendable, Equatable {
    case bounceNotFound
    case ballOutOfFrame
    /// The calibration was too uncertain where this ball bounced (confidence under the floor).
    case tooUncertain(sigma: Double)
}

/// One delivery found by the ball tracker.
public struct BallDelivery: Sendable, Equatable {
    public var ball: TrackedBall
    public var length: LengthReading?
    public var gap: LengthGap?
    /// How sure we are this is a bowled ball (track length), capped like everything else.
    public var trackConfidence: Double
    /// Release speed with its 95 % range (`BallSpeed`), or nil with `speedGap` saying why.
    public var speed: SpeedReading? = nil
    public var speedGap: SpeedGap? = nil
}

/// The ball side of an on-device analysis: either why it didn't run, or what it found.
public struct BallSession: Sendable {
    public enum Skipped: Error, Sendable, Equatable {
        /// Ball tracking needs the camera behind the bowler (side-on and behind-the-batter come later).
        case notBehindBowler
        case lowFPS(Double)
        /// No `TAP_STUMPS_BOTH_ENDS` calibration.
        case noCalibration
        /// The taps didn't fit a camera behind the bowler (points missing, wrong order, or the phone moved).
        case calibrationFailed
        /// Filmed in a wide (fisheye) view with no validated lens profile: never measure length
        /// through an uncorrected wide lens (docs/CAMERA_LINK.md §9).
        case lensNotCorrected
    }

    public var skipped: Skipped?
    public var calibration: PitchCalibration?
    public var deliveries: [BallDelivery] = []
    /// Motion candidates the tracker looked at (each one is a possible delivery).
    public var candidatesChecked = 0

    public init(skipped: Skipped? = nil, calibration: PitchCalibration? = nil, deliveries: [BallDelivery] = [], candidatesChecked: Int = 0) {
        self.skipped = skipped
        self.calibration = calibration
        self.deliveries = deliveries
        self.candidatesChecked = candidatesChecked
    }
}

/// Runs the ball tracker on a video after recording (decision D7: not live) and measures length.
public enum BallAnalysis {
    /// Whether ball tracking should run for this video, and with what calibration.
    public static func gate(context: AnalysisContext, fps: Double, width: Int, height: Int,
                            thresholds t: BallThresholds = .standard) -> Result<PitchCalibration, BallSession.Skipped> {
        guard context.cameraPosition == .behindBowler else { return .failure(.notBehindBowler) }
        guard fps >= t.minFPS else { return .failure(.lowFPS(fps)) }
        guard context.capture?.lensMode != .wide else { return .failure(.lensNotCorrected) }
        guard let cal = context.calibration, cal.method == .tapStumpsBothEnds else { return .failure(.noCalibration) }
        guard let taps = PitchTaps.from(cal, battingHand: context.battingHand, width: width, height: height),
              let fitted = try? PitchCalibration.fit(taps, width: width, height: height) else {
            return .failure(.calibrationFailed)
        }
        return .success(fitted)
    }

    /// The whole pass: scan for deliveries, track each one, find its bounce, measure its length.
    public static func run(url: URL, context: AnalysisContext, source: any BallFrameSource, zones: ZoneClassifier?,
                           thresholds t: BallThresholds = .standard,
                           progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> BallSession {
        let info = try await source.info(of: url)
        let fps = context.video?.fps ?? info.fps
        let calibration: PitchCalibration
        switch gate(context: context, fps: fps, width: info.width, height: info.height, thresholds: t) {
        case .failure(let why): return BallSession(skipped: why)
        case .success(let c): calibration = c
        }

        // 1. Candidates from motion (about two thirds of the time: the whole clip is decoded once, small).
        var scan = BallDeliveryScan(thresholds: t)
        try await source.scanFrames(in: url, every: t.scanEvery, width: t.scanWidth, progress: { progress($0 * 0.6) }) {
            scan.add($0)
        }
        let candidates = scan.candidates()

        // 2. Track the ball in each candidate's window, inside the region the flight can occupy.
        let region = calibration.flightRegion()
        var found: [BallDelivery] = []
        for (i, c) in candidates.enumerated() {
            for window in trackWindows(c) {
                try Task.checkCancellation()
                progress(0.6 + 0.4 * Double(i) / Double(max(candidates.count, 1)))
                guard let tracked = try await track(url: url, window: window, region: region,
                                                    calibration: calibration, fps: fps, source: source, thresholds: t) else { continue }
                if found.contains(where: { abs($0.ball.release - tracked.release) < 0.5 }) { continue }
                found.append(measure(tracked, calibration: calibration, bowlerType: bowlerType(context), zones: zones,
                                     fps: fps, thresholds: t))
            }
        }
        progress(1)
        return BallSession(calibration: calibration, deliveries: found.sorted { $0.ball.release < $1.ball.release },
                           candidatesChecked: candidates.count)
    }

    /// The windows the tracker searches for one candidate: the prototype's 2 s window, or for a
    /// longer run of motion (several balls, or a bowler walking back) overlapping 2 s pieces, each
    /// holding at most one ball.
    static func trackWindows(_ c: BallDeliveryScan.Candidate) -> [Range<Double>] {
        let length = 2.0, step = 1.5
        guard c.trackEnd - c.trackStart > length + 0.5 else { return [c.trackStart..<c.trackEnd] }
        var out: [Range<Double>] = []
        var s = c.trackStart
        while s < c.trackEnd - 0.5 {
            out.append(s..<min(s + length, c.trackEnd))
            s += step
        }
        return out
    }


    static func bowlerType(_ context: AnalysisContext) -> BowlerType? {
        context.bowlers.count == 1 ? context.bowlers[0].type : nil
    }

    /// What the detection pass found in one window (for the engine, and for the validation report).
    struct Detection {
        var track: [BallTrackPoint]?
        var clutter: Double
        var rejection: String?
    }

    static func detect(url: URL, window: Range<Double>, region: PixelRect, calibration: PitchCalibration,
                       source: any BallFrameSource, thresholds t: BallThresholds) async throws -> Detection {
        let k = t.neighbourGap
        var ring: [BallFrame] = []
        var times: [Double] = []
        var dets: [[BallDetection]] = []
        try await source.frames(in: url, start: window.lowerBound, duration: window.upperBound - window.lowerBound, region: region) { frame in
            ring.append(frame)
            if ring.count > 2 * k + 1 { ring.removeFirst() }
            times.append(frame.time)
            dets.append([])
            if ring.count == 2 * k + 1 {
                dets[dets.count - 1 - k] = BallDetector.detect(prev: ring[0], cur: ring[k], next: ring[2 * k], thresholds: t)
            }
            return true
        }
        let clutter = Double(dets.map(\.count).reduce(0, +)) / Double(max(dets.count, 1))
        guard let track = BallTracker.ball(dets, times: times, thresholds: t) else {
            return Detection(track: nil, clutter: clutter, rejection: "no shrinking track")
        }
        return Detection(track: track, clutter: clutter, rejection: rejection(track, clutter: clutter, calibration: calibration, thresholds: t))
    }

    /// Detection pass over one window, then the extension pass and the bounce.
    static func track(url: URL, window: Range<Double>, region: PixelRect, calibration: PitchCalibration, fps: Double,
                      source: any BallFrameSource, thresholds t: BallThresholds) async throws -> TrackedBall? {
        let found = try await detect(url: url, window: window, region: region, calibration: calibration, source: source, thresholds: t)
        guard let track = found.track, found.rejection == nil else { return nil }
        let k = t.neighbourGap

        // With a clean view the strong detector can follow the ball through its bounce: then the
        // bounce is already in the track and the weak, predicted search isn't needed.
        if let i = BallExtender.bounceIndex(in: track, need: t.bounceRisingPoints) {
            return TrackedBall(points: Array(track[...i]), extendedCount: 0, bounce: track[i], noBounce: nil)
        }
        var extender = BallExtender(track: track, thresholds: t)
        let last = track[track.count - 1].time
        try await source.frames(in: url, start: last - Double(k + 1) / fps, duration: t.extensionHorizon, region: region) { frame in
            extender.feed(frame)
        }
        return extender.result(track: track)
    }

    /// Extra checks that a track is a bowled ball, added because the prototype confirmed its
    /// candidates by eye (6 of its 13 motion candidates had a "ball" track that wasn't one):
    /// - it starts near the lens (the prototype's "near" size: its first 8 points 9 px or more across);
    /// - it heads towards the batter's stumps in the picture (within 30°);
    /// - the scene is quiet: on the founder's clip real deliveries had 1.5–4.3 blobs a frame, the
    ///   rejected candidates (people walking past, throws in the outfield) 11–19.
    /// Tuned on one clip: the validation day must check them. Missing a ball ("not measurable")
    /// is preferred to inventing one.
    static func confirm(_ track: [BallTrackPoint], clutter: Double, calibration: PitchCalibration, thresholds t: BallThresholds) -> Bool {
        rejection(track, clutter: clutter, calibration: calibration, thresholds: t) == nil
    }

    /// Why a track is not a bowled ball, or nil when it passes.
    static func rejection(_ track: [BallTrackPoint], clutter: Double, calibration: PitchCalibration, thresholds t: BallThresholds) -> String? {
        if clutter > maxClutterPerFrame { return String(format: "busy scene (%.1f blobs a frame)", clutter) }
        if track.count < t.minTrackLength { return "track too short" }
        let ds = track.compactMap(\.diameter)
        guard let firstDiam = ballMedian(Array(ds.prefix(8))), firstDiam >= t.nearDiameterPx else {
            return String(format: "starts too small (%.1f px)", ballMedian(Array(ds.prefix(8))) ?? 0)
        }
        let target = calibration.camera.project(Vec3(0, PitchDimensions.stumpsToStumpsM, 0)).point
        let a = track[0], b = track[track.count - 1]
        let move = (b.u - a.u, b.v - a.v), aim = (target.u - a.u, target.v - a.v)
        let nm = (move.0 * move.0 + move.1 * move.1).squareRoot(), na = (aim.0 * aim.0 + aim.1 * aim.1).squareRoot()
        guard nm > 0, na > 0 else { return "doesn't move" }
        let cosAngle = (move.0 * aim.0 + move.1 * aim.1) / (nm * na)
        return cosAngle >= cos(maxHeadingDegrees * .pi / 180) ? nil
            : String(format: "heads away from the stumps (%.0f°)", acos(max(-1, min(1, cosAngle))) * 180 / .pi)
    }

    static let maxClutterPerFrame = 8.0
    static let maxHeadingDegrees = 30.0

    /// Length and speed, each with its confidence, for a tracked ball. `fps` is the true capture
    /// rate (`input.fps`; `capture.recordedFps` once Camera Link's contract fields land).
    static func measure(_ ball: TrackedBall, calibration: PitchCalibration, bowlerType: BowlerType?, zones: ZoneClassifier?,
                        fps: Double = 240, thresholds t: BallThresholds) -> BallDelivery {
        var d = measureLength(ball, calibration: calibration, bowlerType: bowlerType, zones: zones, thresholds: t)
        switch BallSpeed.measure(ball, calibration: calibration, fps: fps, thresholds: t) {
        case .success(let s): d.speed = s
        case .failure(let gap): d.speedGap = gap
        }
        return d
    }

    static func measureLength(_ ball: TrackedBall, calibration: PitchCalibration, bowlerType: BowlerType?, zones: ZoneClassifier?,
                              thresholds t: BallThresholds) -> BallDelivery {
        let trackConfidence = PoseConfidence.round(min(BallThresholds.unvalidatedLengthCap, Double(ball.points.count) / 60))
        guard let b = ball.bounce else {
            return BallDelivery(ball: ball, length: nil, gap: ball.noBounce == .outOfFrame ? .ballOutOfFrame : .bounceNotFound,
                                trackConfidence: trackConfidence)
        }
        let p = ImagePoint(b.u, b.v)
        guard let l = calibration.lengthFromBatterStumps(bounce: p) else {
            return BallDelivery(ball: ball, length: nil, gap: .ballOutOfFrame, trackConfidence: trackConfidence)
        }
        let sigma = lengthSigma(ball: ball, bounce: b, length: l, calibration: calibration, thresholds: t)
        let zoneConfig = zones?.config(for: bowlerType)
        let reading = reading(metres: l, sigma: sigma, config: zoneConfig, thresholds: t)
        guard reading.confidence >= t.minReportConfidence else {
            return BallDelivery(ball: ball, length: nil, gap: .tooUncertain(sigma: sigma), trackConfidence: trackConfidence)
        }
        return BallDelivery(ball: ball, length: reading, gap: nil, trackConfidence: trackConfidence)
    }

    static func lengthSigma(ball: TrackedBall, bounce b: BallTrackPoint, length l: Double, calibration cal: PitchCalibration,
                            thresholds t: BallThresholds) -> Double {
        let s = t.bouncePixelSigma
        func len(_ u: Double, _ v: Double) -> Double? { cal.lengthFromBatterStumps(bounce: ImagePoint(u, v)) }
        let du = ((len(b.u + s, b.v) ?? l) - (len(b.u - s, b.v) ?? l)) / 2
        let dv = ((len(b.u, b.v + s) ?? l) - (len(b.u, b.v - s) ?? l)) / 2
        // The true bounce can fall anywhere between frames: half the last step, in metres.
        var timing = 0.0
        if let i = ball.points.firstIndex(where: { $0.time == b.time }), i > 0, let prev = len(ball.points[i - 1].u, ball.points[i - 1].v) {
            timing = abs(prev - l) / 2
        }
        let calib = cal.lengthSigmaFromCalibration(bounce: ImagePoint(b.u, b.v))
        let parts = [du, dv, timing, calib, t.lengthModelSigmaM]
        return parts.reduce(0) { $0 + $1 * $1 }.squareRoot()
    }

    /// Confidence = the smaller of how tight the length is and the chance it is in the zone shown
    /// (a ball near a zone edge is honestly uncertain about its zone), capped until validated.
    public static func reading(metres l: Double, sigma: Double, config: ZoneConfig?, thresholds t: BallThresholds = .standard) -> LengthReading {
        let span = t.floorConfidenceSigmaM - t.fullConfidenceSigmaM
        let tight = sigma <= t.fullConfidenceSigmaM ? 1 : 1 - (1 - t.minReportConfidence) * (sigma - t.fullConfidenceSigmaM) / span
        var zoneProbability = 1.0
        var zone: LengthZone?
        if let config, let band = config.length.first(where: { (($0.minM.map { l >= $0 }) ?? true) && (($0.maxM.map { l < $0 }) ?? true) }) {
            zone = band.zone
            let hi = band.maxM.map { normalCDF(($0 - l) / max(sigma, 1e-6)) } ?? 1
            let lo = band.minM.map { normalCDF(($0 - l) / max(sigma, 1e-6)) } ?? 0
            zoneProbability = hi - lo
        }
        let c = max(0, min(tight, zoneProbability, BallThresholds.unvalidatedLengthCap))
        return LengthReading(metres: (l * 100).rounded() / 100, sigma: (sigma * 100).rounded() / 100,
                             confidence: PoseConfidence.round(c), zone: zone)
    }
}
