import Foundation

/// Body landmarks the metrics use. Some are joints, some are built from several joints.
public enum BodyPoint: CaseIterable, Sendable, Hashable {
    /// Nose, or the average of the eyes and ears that were found.
    case head
    /// Neck, or the middle of both shoulders.
    case neck
    /// Hip centre (`root`), or the middle of both hips.
    case hips
    case leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle, leftWrist, rightWrist
}

/// The batter's smoothed landmark time series, found by following one person through a `PoseSequence`.
///
/// All points are isotropic image units: normalised `y` (down), normalised `x` times the aspect ratio.
public struct PoseSeries: Sendable {
    public var times: [Double]
    /// Per landmark, one entry per frame; `nil` where it wasn't found (after short gaps are filled).
    public var points: [BodyPoint: [PoseVector?]]
    /// Per landmark, the detector's confidence per frame (0 where missing).
    public var confidence: [BodyPoint: [Double]]
    /// Median hip → knee → ankle length. `nil` when the legs were never seen clearly.
    public var legLength: Double?
    /// Median neck → hip-centre length.
    public var torsoLength: Double?
    /// Share of frames in which the batter was found.
    public var presence: Double
    /// Share of frames with the batter where someone else of similar size was also in frame.
    public var otherPersonShare: Double
    /// Aspect ratio used to scale `x` (so normalised `x` = point.x / aspect).
    public var aspect: Double
    public var sampleRate: Double

    public var count: Int { times.count }

    public func point(_ p: BodyPoint, _ i: Int) -> PoseVector? {
        guard let s = points[p], s.indices.contains(i) else { return nil }
        return s[i]
    }

    public func conf(_ p: BodyPoint, _ i: Int) -> Double {
        guard let s = confidence[p], s.indices.contains(i) else { return 0 }
        return s[i]
    }

    /// Indices whose time lies in `range`.
    public func indices(in range: ClosedRange<Double>) -> [Int] {
        guard let lo = times.firstIndex(where: { $0 >= range.lowerBound }) else { return [] }
        var out: [Int] = []
        var i = lo
        while i < times.count, times[i] <= range.upperBound { out.append(i); i += 1 }
        return out
    }

    /// Index of the sample closest to `time`.
    public func index(nearest time: Double) -> Int? {
        guard !times.isEmpty else { return nil }
        var best = 0
        for i in times.indices where abs(times[i] - time) < abs(times[best] - time) { best = i }
        return best
    }
}

public enum PoseSeriesBuilder {
    /// Follows the batter through `sequence` and returns their smoothed landmarks.
    ///
    /// Batter selection: first the largest confident person in each frame; the batter's usual
    /// position is the median of those picks; then, in every frame, the person nearest that
    /// position (within `trackGate`). A bowler running past or a keeper further back is ignored.
    public static func build(_ sequence: PoseSequence, thresholds t: PoseThresholds = .standard) -> PoseSeries {
        let aspect = sequence.aspect
        let frames = sequence.frames
        let (picked, withBatter, crowded) = follow(sequence, thresholds: t)

        var raw: [BodyPoint: [PoseVector?]] = [:]
        var conf: [BodyPoint: [Double]] = [:]
        for p in BodyPoint.allCases {
            let values = picked.map { person in person.flatMap { landmark(p, of: $0, aspect, t) } }
            raw[p] = values.map { $0?.0 }
            conf[p] = values.map { $0?.1 ?? 0 }
        }

        var smooth: [BodyPoint: [PoseVector?]] = [:]
        for (p, s) in raw { smooth[p] = PoseSignal.smooth(PoseSignal.fillGaps(s, maxGap: t.maxInterpolationGap)) }

        let n = frames.count
        return PoseSeries(
            times: frames.map(\.time),
            points: smooth,
            confidence: conf,
            legLength: legLength(raw, n),
            torsoLength: median((0..<n).compactMap { i in
                guard let a = raw[.neck]?[i], let b = raw[.hips]?[i] else { return nil }
                return (a - b).length
            }),
            presence: n == 0 ? 0 : Double(withBatter) / Double(n),
            otherPersonShare: withBatter == 0 ? 0 : Double(crowded) / Double(withBatter),
            aspect: aspect,
            sampleRate: sequence.sampleRate)
    }

    /// The person followed as the batter in each frame (`nil` where nobody was close enough to
    /// their usual spot), plus how many frames had the batter and how many of those someone else
    /// of similar size. Public so the A/B harness counts exactly what the engine uses.
    public static func follow(_ sequence: PoseSequence, thresholds t: PoseThresholds = .standard)
        -> (picked: [PosePerson?], withBatter: Int, crowded: Int) {
        let aspect = sequence.aspect
        let frames = sequence.frames

        // Pass 1: largest person per frame, to find where the batter usually stands.
        let largest: [PosePerson?] = frames.map { f in
            f.people.max { size($0, aspect, t) < size($1, aspect, t) }.flatMap { size($0, aspect, t) > 0 ? $0 : nil }
        }
        let anchors = largest.compactMap { $0.flatMap { centre($0, aspect, t) } }
        let anchor = PoseVector(x: median(anchors.map(\.x)) ?? 0, y: median(anchors.map(\.y)) ?? 0)

        // Pass 2: the person nearest the anchor in each frame.
        var picked: [PosePerson?] = []
        var withBatter = 0, crowded = 0
        for f in frames {
            let candidates = f.people.compactMap { p -> (PosePerson, Double, Double)? in
                guard let c = centre(p, aspect, t) else { return nil }
                return (p, (c - anchor).length, size(p, aspect, t))
            }
            let batter = candidates.filter { $0.1 <= t.trackGate }.min { $0.1 < $1.1 }
            picked.append(batter?.0)
            if let batter {
                withBatter += 1
                // Someone else at least 60% of the batter's size also in frame.
                if candidates.contains(where: { $0.0 != batter.0 && $0.2 >= 0.6 * batter.2 }) { crowded += 1 }
            }
        }
        return (picked, withBatter, crowded)
    }

    // MARK: Helpers

    static func vector(_ k: PoseKeypoint, _ aspect: Double) -> PoseVector { PoseVector(x: k.x * aspect, y: k.y) }

    static func joint(_ j: PoseJoint, _ p: PosePerson, _ aspect: Double, _ t: PoseThresholds) -> (PoseVector, Double)? {
        guard let k = p.joints[j], k.confidence >= t.minJointConfidence else { return nil }
        return (vector(k, aspect), k.confidence)
    }

    static func average(_ joints: [PoseJoint], _ p: PosePerson, _ aspect: Double, _ t: PoseThresholds,
                        requireAll: Bool) -> (PoseVector, Double)? {
        let found = joints.compactMap { joint($0, p, aspect, t) }
        guard !found.isEmpty, !requireAll || found.count == joints.count, let m = PoseVector.mean(found.map(\.0)) else { return nil }
        return (m, found.map(\.1).reduce(0, +) / Double(found.count))
    }

    static func landmark(_ b: BodyPoint, of p: PosePerson, _ aspect: Double, _ t: PoseThresholds) -> (PoseVector, Double)? {
        switch b {
        case .head: joint(.nose, p, aspect, t) ?? average([.leftEye, .rightEye, .leftEar, .rightEar], p, aspect, t, requireAll: false)
        case .neck: joint(.neck, p, aspect, t) ?? average([.leftShoulder, .rightShoulder], p, aspect, t, requireAll: true)
        case .hips: joint(.root, p, aspect, t) ?? average([.leftHip, .rightHip], p, aspect, t, requireAll: true)
        case .leftHip: joint(.leftHip, p, aspect, t)
        case .rightHip: joint(.rightHip, p, aspect, t)
        case .leftKnee: joint(.leftKnee, p, aspect, t)
        case .rightKnee: joint(.rightKnee, p, aspect, t)
        case .leftAnkle: joint(.leftAnkle, p, aspect, t)
        case .rightAnkle: joint(.rightAnkle, p, aspect, t)
        case .leftWrist: joint(.leftWrist, p, aspect, t)
        case .rightWrist: joint(.rightWrist, p, aspect, t)
        }
    }

    /// Joints at or above the confidence floor, in a fixed order so sums are reproducible.
    static func confidentJoints(_ p: PosePerson, _ t: PoseThresholds) -> [PoseKeypoint] {
        PoseJoint.allCases.compactMap { p.joints[$0] }.filter { $0.confidence >= t.minJointConfidence }
    }

    /// Confident joints' bounding-box height times their mean confidence. 0 = too few joints.
    static func size(_ p: PosePerson, _ aspect: Double, _ t: PoseThresholds) -> Double {
        let ks = confidentJoints(p, t)
        guard ks.count >= 4, let lo = ks.map(\.y).min(), let hi = ks.map(\.y).max() else { return 0 }
        return (hi - lo) * ks.map(\.confidence).reduce(0, +) / Double(ks.count)
    }

    static func centre(_ p: PosePerson, _ aspect: Double, _ t: PoseThresholds) -> PoseVector? {
        let ks = confidentJoints(p, t)
        guard ks.count >= 4 else { return nil }
        return PoseVector.mean(ks.map { vector($0, aspect) })
    }

    static func legLength(_ raw: [BodyPoint: [PoseVector?]], _ n: Int) -> Double? {
        let sides: [(BodyPoint, BodyPoint, BodyPoint)] = [(.leftHip, .leftKnee, .leftAnkle), (.rightHip, .rightKnee, .rightAnkle)]
        var lengths: [Double] = []
        for i in 0..<n {
            for (h, k, a) in sides {
                guard let hp = raw[h]?[i], let kp = raw[k]?[i], let ap = raw[a]?[i] else { continue }
                lengths.append((hp - kp).length + (kp - ap).length)
            }
        }
        return median(lengths)
    }
}

/// Small signal helpers, public so tests can pin them down.
public enum PoseSignal {
    /// Linearly fills runs of up to `maxGap` missing values that have a known value on both sides.
    public static func fillGaps(_ s: [PoseVector?], maxGap: Int) -> [PoseVector?] {
        var out = s
        var i = 0
        while i < s.count {
            guard s[i] == nil else { i += 1; continue }
            var j = i
            while j < s.count, s[j] == nil { j += 1 }
            if i > 0, j < s.count, j - i <= maxGap, let a = s[i - 1], let b = s[j] {
                for k in i..<j {
                    let f = Double(k - i + 1) / Double(j - i + 1)
                    out[k] = a + (b - a) * f
                }
            }
            i = j
        }
        return out
    }

    /// Median of 3 (removes single-frame jumps), then a 3-point moving average (removes jitter).
    /// Missing values stay missing and are never used by their neighbours.
    public static func smooth(_ s: [PoseVector?]) -> [PoseVector?] {
        func window(_ src: [PoseVector?], _ i: Int) -> [PoseVector] {
            (max(0, i - 1)...min(src.count - 1, i + 1)).compactMap { src[$0] }
        }
        guard s.count > 2 else { return s }
        let med: [PoseVector?] = s.indices.map { i in
            guard s[i] != nil else { return nil }
            let w = window(s, i)
            guard w.count == 3 else { return s[i] }
            return PoseVector(x: w.map(\.x).sorted()[1], y: w.map(\.y).sorted()[1])
        }
        return med.indices.map { i in med[i] == nil ? nil : PoseVector.mean(window(med, i)) }
    }
}

func median(_ values: [Double]) -> Double? {
    guard !values.isEmpty else { return nil }
    let s = values.sorted()
    let m = s.count / 2
    return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
}

func clamp(_ v: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double { min(hi, max(lo, v)) }
