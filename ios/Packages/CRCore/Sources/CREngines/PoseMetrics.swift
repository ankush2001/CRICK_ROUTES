import Foundation
import CRContract

/// Which way the bowler is in the picture, along the image's x axis.
public struct BowlerDirection: Sendable, Equatable {
    /// +1 = the bowler is towards image-right, -1 = image-left.
    public var sign: Double
    /// 1 when it follows from the camera position the user gave; lower when guessed from the head's turn.
    public var certainty: Double

    public init(sign: Double, certainty: Double) {
        self.sign = sign
        self.certainty = certainty
    }
}

/// One metric value before it becomes a contract `Measured`.
public struct PoseReading<Value: Sendable & Equatable>: Sendable, Equatable {
    public var value: Value
    public var confidence: Double
}

/// Per-delivery pose measurements. `nil` = not measurable for this delivery.
public struct PoseDeliveryMetrics: Sendable, Equatable {
    public var firstMovement: PoseReading<InitialMovement>?
    public var strideLegLengths: PoseReading<Double>?
    public var strideMetres: PoseReading<Double>?
    public var headStability: PoseReading<Double>?
    public var balance: PoseReading<Double>?
}

public enum PoseMetrics {
    // MARK: Direction to the bowler

    /// From the camera position: filmed side-on from the off side, a right-hander's front
    /// shoulder (and the bowler) is on image-right; from the leg side it's image-left; a
    /// left-hander mirrors both. From behind the batter or bowler the pitch runs *into* the
    /// picture, so forward and back can't be told apart in 2-D and this returns `nil`.
    /// With no camera position, the direction is guessed from which way the head is turned in
    /// the stances (nose ahead of the ears, towards the bowler), with lower certainty.
    public static func bowlerDirection(camera: CameraPosition, hand: BattingHand, series: PoseSeries,
                                       stances: [ClosedRange<Double>], thresholds t: PoseThresholds = .standard) -> BowlerDirection? {
        let handSign: Double? = switch hand {
        case .right: 1
        case .left: -1
        default: nil
        }
        switch camera {
        case .sideOnOff: if let handSign { return BowlerDirection(sign: handSign, certainty: 1) }
        case .sideOnLeg: if let handSign { return BowlerDirection(sign: -handSign, certainty: 1) }
        case .behindBowler, .behindBatter: return nil
        default: break
        }
        return inferredDirection(series: series, stances: stances, thresholds: t)
    }

    /// The nose sits ahead of the ears in the direction the batter looks (at the bowler).
    /// Needs a consistent answer in at least 70% of stance frames, or it gives up.
    static func inferredDirection(series s: PoseSeries, stances: [ClosedRange<Double>], thresholds t: PoseThresholds) -> BowlerDirection? {
        guard let torso = s.torsoLength, torso > 0 else { return nil }
        // The raw joints aren't in the series, so use head (nose-first) vs neck: in a side-on
        // stance the head leans towards the bowler relative to the neck.
        var votes: [Double] = []
        for r in stances {
            for i in s.indices(in: r) {
                guard let head = s.point(.head, i), let neck = s.point(.neck, i) else { continue }
                let dx = (head.x - neck.x) / torso
                if abs(dx) >= 0.08 { votes.append(dx > 0 ? 1 : -1) }
            }
        }
        guard votes.count >= 5 else { return nil }
        let right = Double(votes.filter { $0 > 0 }.count) / Double(votes.count)
        let agreement = max(right, 1 - right)
        guard agreement >= 0.7 else { return nil }
        return BowlerDirection(sign: right >= 0.5 ? 1 : -1, certainty: t.inferredDirectionFactor * agreement)
    }

    // MARK: Per delivery

    /// Everything pose can say about one delivery.
    public static func measure(_ w: PoseDeliveryWindow, series s: PoseSeries, direction: BowlerDirection?,
                               captureFactor: Double, calibration: Calibration?,
                               thresholds t: PoseThresholds = .standard) -> PoseDeliveryMetrics {
        var m = PoseDeliveryMetrics()
        if let direction {
            let (move, stride, strideM) = footwork(w, s, direction, captureFactor, calibration, t)
            m.firstMovement = move
            m.strideLegLengths = stride
            m.strideMetres = strideM
        }
        m.headStability = headStability(w, s, captureFactor, t)
        m.balance = balance(w, s, captureFactor, t)
        return m
    }

    /// First movement and front-foot stride.
    ///
    /// Reference = where each foot was over the last `stanceReferenceSeconds` of the stance.
    /// Then, frame by frame from the onset to just after the shot moment, the displacement of
    /// each foot along the pitch (towards the bowler = positive, in leg lengths):
    /// - **FORWARD**: the front foot is first to go `moveLegLengths` or more towards the bowler;
    /// - **BACK**: first, either foot goes that far away from the bowler;
    /// - **NONE**: neither foot moves more than `stillFeetLegLengths`;
    /// - otherwise (small, unclear movement) not measurable.
    /// Stride (forward only) = the front foot's largest displacement towards the bowler.
    static func footwork(_ w: PoseDeliveryWindow, _ s: PoseSeries, _ dir: BowlerDirection, _ captureFactor: Double,
                         _ cal: Calibration?, _ t: PoseThresholds)
        -> (PoseReading<InitialMovement>?, PoseReading<Double>?, PoseReading<Double>?) {
        guard let leg = s.legLength, leg > 0 else { return (nil, nil, nil) }
        let ref = s.indices(in: max(w.stanceStart, w.onset - t.stanceReferenceSeconds)...w.onset)
        guard let l0 = PoseVector.mean(ref.compactMap { s.point(.leftAnkle, $0) }),
              let r0 = PoseVector.mean(ref.compactMap { s.point(.rightAnkle, $0) }) else { return (nil, nil, nil) }
        // The front foot is the one nearer the bowler in the stance.
        let leftIsFront = dir.sign * l0.x >= dir.sign * r0.x
        let (frontP, backP) = leftIsFront ? (BodyPoint.leftAnkle, BodyPoint.rightAnkle) : (.rightAnkle, .leftAnkle)
        let (front0, back0) = leftIsFront ? (l0, r0) : (r0, l0)

        let window = s.indices(in: w.onset...min(w.responseEnd, max(w.shotMoment + 0.2, w.onset + 0.5))).filter { s.times[$0] > w.onset }
        let seen = window.filter { s.point(frontP, $0) != nil && s.point(backP, $0) != nil }
        guard seen.count >= t.minFramesPerWindow else { return (nil, nil, nil) }

        var forwardAt: Int?, backAt: Int?
        var maxFront = 0.0, maxAbs = 0.0
        for i in seen {
            let f = dir.sign * (s.point(frontP, i)!.x - front0.x) / leg
            let b = dir.sign * (s.point(backP, i)!.x - back0.x) / leg
            maxFront = max(maxFront, f)
            maxAbs = max(maxAbs, abs(f), abs(b))
            if forwardAt == nil, f >= t.moveLegLengths { forwardAt = i }
            if backAt == nil, b <= -t.moveLegLengths || f <= -t.moveLegLengths { backAt = i }
        }

        let jointQ = PoseConfidence.jointQuality(seen.map { (s.conf(frontP, $0) + s.conf(backP, $0)) / 2 }.reduce(0, +) / Double(seen.count))
        let coverage = Double(seen.count) / Double(max(window.count, 1))
        let frames = clamp(Double(seen.count) / 6)
        let base = jointQ * coverage * frames * dir.certainty * captureFactor

        let movement: InitialMovement
        var margin: Double
        switch (forwardAt, backAt) {
        case let (f?, b?):
            movement = f <= b ? .forward : .back
            margin = f == b ? 0.5 : 0.8     // both feet moved: the order is less certain
        case (_?, nil): movement = .forward; margin = clamp(maxFront / (2 * t.moveLegLengths), 0.5, 1)
        case (nil, _?): movement = .back; margin = clamp(maxAbs / (2 * t.moveLegLengths), 0.5, 1)
        case (nil, nil):
            guard maxAbs <= t.stillFeetLegLengths else { return (nil, nil, nil) }
            movement = .none
            margin = clamp(1 - maxAbs / t.stillFeetLegLengths, 0.5, 1)
        }
        let moveConf = cap(base * margin, t)
        guard moveConf >= t.minReportConfidence else { return (nil, nil, nil) }
        let move = PoseReading(value: movement, confidence: moveConf)
        guard movement == .forward else { return (move, nil, nil) }

        let stride = PoseReading(value: (maxFront * 100).rounded() / 100, confidence: cap(base * 0.9, t))
        var metres: PoseReading<Double>?
        if let cal, let peak = seen.max(by: { s.point(frontP, $0)!.x * dir.sign < s.point(frontP, $1)!.x * dir.sign }),
           let a = pitchPoint(front0, cal, s.aspect), let b = pitchPoint(s.point(frontP, peak)!, cal, s.aspect) {
            let d = ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
            // Ankles sit a little above the ground plane the calibration maps: a small error.
            if d.isFinite, d < 2.5 { metres = PoseReading(value: (d * 100).rounded() / 100, confidence: cap(base * 0.75, t)) }
        }
        return (move, stride.confidence >= t.minReportConfidence ? stride : nil,
                metres.flatMap { $0.confidence >= t.minReportConfidence ? $0 : nil })
    }

    /// Head stability, 0...1: how far the head moved **relative to the hips** from the first
    /// movement to the shot moment, in torso lengths. 0 movement = 1; `headLimitTorsoLengths`
    /// or more = 0. Measuring against the hips means stepping into the shot doesn't count as
    /// head movement; the head swaying, dipping or falling away from the body does.
    static func headStability(_ w: PoseDeliveryWindow, _ s: PoseSeries, _ captureFactor: Double, _ t: PoseThresholds) -> PoseReading<Double>? {
        guard let torso = s.torsoLength, torso > 0 else { return nil }
        let end = max(w.shotMoment, w.onset + 0.5)
        let window = s.indices(in: w.onset...end)
        let rel: [(Int, PoseVector)] = window.compactMap { i in
            guard let h = s.point(.head, i), let p = s.point(.hips, i) else { return nil }
            return (i, h - p)
        }
        guard rel.count >= t.minFramesPerWindow, let first = rel.first?.1 else { return nil }
        let moved = rel.map { ($0.1 - first).length }.max() ?? 0
        let value = clamp(1 - moved / torso / t.headLimitTorsoLengths)

        let jointQ = PoseConfidence.jointQuality(rel.map { (s.conf(.head, $0.0) + s.conf(.hips, $0.0)) / 2 }.reduce(0, +) / Double(rel.count))
        let coverage = Double(rel.count) / Double(max(window.count, 1))
        let conf = cap(jointQ * coverage * clamp(Double(rel.count) / 6) * captureFactor, t)
        guard conf >= t.minReportConfidence else { return nil }
        return PoseReading(value: (value * 100).rounded() / 100, confidence: conf)
    }

    /// Balance, 0...1, over `balanceWindowSeconds` from the shot moment: how far the upper body's
    /// centre (between neck and hips) is outside the feet along the image's x axis, in leg
    /// lengths. Over the feet = 1; `balanceLimitLegLengths` or more outside = 0. Averaged over the
    /// window. The contract calls it `balanceAtContact`; without ball tracking the fastest-hands
    /// moment stands in for contact.
    static func balance(_ w: PoseDeliveryWindow, _ s: PoseSeries, _ captureFactor: Double, _ t: PoseThresholds) -> PoseReading<Double>? {
        guard let leg = s.legLength, leg > 0 else { return nil }
        let window = s.indices(in: w.shotMoment...(w.shotMoment + t.balanceWindowSeconds))
        let scores: [(Int, Double)] = window.compactMap { i in
            guard let n = s.point(.neck, i), let h = s.point(.hips, i),
                  let l = s.point(.leftAnkle, i), let r = s.point(.rightAnkle, i) else { return nil }
            let centre = (n.x + h.x) / 2
            let outside = max(0, min(l.x, r.x) - centre, centre - max(l.x, r.x)) / leg
            return (i, clamp(1 - outside / t.balanceLimitLegLengths))
        }
        // The window is short, so fewer frames are needed than for the others.
        let needed = max(2, min(t.minFramesPerWindow, window.count))
        guard scores.count >= needed, !scores.isEmpty else { return nil }
        let value = scores.map(\.1).reduce(0, +) / Double(scores.count)
        let parts: [BodyPoint] = [.neck, .hips, .leftAnkle, .rightAnkle]
        let jointQ = PoseConfidence.jointQuality(scores.map { i in parts.map { s.conf($0, i.0) }.reduce(0, +) / 4 }.reduce(0, +) / Double(scores.count))
        let coverage = Double(scores.count) / Double(max(window.count, 1))
        let conf = cap(jointQ * coverage * clamp(Double(scores.count) / 4) * captureFactor, t)
        guard conf >= t.minReportConfidence else { return nil }
        return PoseReading(value: (value * 100).rounded() / 100, confidence: conf)
    }

    // MARK: Helpers

    static func cap(_ c: Double, _ t: PoseThresholds) -> Double { PoseConfidence.round(min(c, t.unvalidatedConfidenceCap)) }

    /// Maps an isotropic image point to pitch metres with the calibration's homography, which
    /// takes normalised (0...1) image coordinates.
    static func pitchPoint(_ p: PoseVector, _ cal: Calibration, _ aspect: Double) -> (x: Double, y: Double)? {
        let h = cal.homography
        guard h.count == 9, aspect > 0 else { return nil }
        let u = p.x / aspect, v = p.y
        let w = h[6] * u + h[7] * v + h[8]
        guard abs(w) > 1e-9 else { return nil }
        return ((h[0] * u + h[1] * v + h[2]) / w, (h[3] * u + h[4] * v + h[5]) / w)
    }
}
