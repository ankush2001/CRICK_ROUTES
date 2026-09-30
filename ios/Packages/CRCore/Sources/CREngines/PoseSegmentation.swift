import Foundation

/// One delivery found from the batter's body alone: a still stance, then a burst of movement.
public struct PoseDeliveryWindow: Sendable, Equatable {
    /// When the batter settled into the stance this delivery was played from.
    public var stanceStart: Double
    /// The last still moment: the first movement starts straight after it.
    public var onset: Double
    /// The fastest hands in the response: our stand-in for the shot (the ball isn't tracked).
    public var shotMoment: Double
    /// When the batter slowed down again after the shot.
    public var responseEnd: Double
    /// Playback range for the delivery (`timing.start` / `timing.end`).
    public var start: Double
    public var end: Double
    /// How sure we are this was a delivery at all, 0...1.
    public var confidence: Double
}

public enum PoseSegmentation {
    /// Body activity per frame: the average speed of head, wrists and ankles, in leg lengths per
    /// second. `nil` where fewer than two of them were seen in this frame and the one before.
    public static func activity(_ s: PoseSeries) -> [Double?] {
        guard let leg = s.legLength, leg > 0 else { return Array(repeating: nil, count: s.count) }
        let parts: [BodyPoint] = [.head, .leftWrist, .rightWrist, .leftAnkle, .rightAnkle]
        let raw: [Double?] = s.times.indices.map { i in
            guard i > 0 else { return nil }
            let dt = s.times[i] - s.times[i - 1]
            guard dt > 0 else { return nil }
            let speeds = parts.compactMap { p -> Double? in
                guard let a = s.point(p, i - 1), let b = s.point(p, i) else { return nil }
                return (b - a).length / dt / leg
            }
            return speeds.count >= 2 ? speeds.reduce(0, +) / Double(speeds.count) : nil
        }
        // First frame borrows the second's value so a stance can start at t = 0.
        guard raw.count > 1 else { return raw }
        var out = raw
        out[0] = raw[1]
        return out
    }

    /// Wrist speed per frame (the faster wrist), leg lengths per second.
    static func wristSpeed(_ s: PoseSeries, _ i: Int) -> Double? {
        guard i > 0, let leg = s.legLength, leg > 0 else { return nil }
        let dt = s.times[i] - s.times[i - 1]
        guard dt > 0 else { return nil }
        let v = [BodyPoint.leftWrist, .rightWrist].compactMap { p -> Double? in
            guard let a = s.point(p, i - 1), let b = s.point(p, i) else { return nil }
            return (b - a).length / dt / leg
        }
        return v.max()
    }

    /// Finds deliveries: a stance held for `minStanceSeconds` or more, followed within
    /// `burstSearchSeconds` by movement faster than `burstActivity`.
    public static func deliveries(_ s: PoseSeries, duration: Double, thresholds t: PoseThresholds = .standard) -> [PoseDeliveryWindow] {
        let act = activity(s)
        let n = s.count
        guard n > 2 else { return [] }

        // Still runs, tolerating up to `maxInterpolationGap` unknown frames inside a run.
        var runs: [(Int, Int)] = []
        var i = 0
        while i < n {
            guard let a = act[i], a < t.stillActivity else { i += 1; continue }
            var end = i, j = i + 1, unknown = 0
            while j < n {
                if let a = act[j] {
                    if a < t.stillActivity { end = j; unknown = 0 } else { break }
                } else {
                    unknown += 1
                    if unknown > t.maxInterpolationGap { break }
                }
                j += 1
            }
            runs.append((i, end))
            i = end + 1
        }

        var out: [PoseDeliveryWindow] = []
        var busyUntil = -Double.infinity
        for (a, b) in runs {
            // A stance that began while the previous response was settling counts from its end.
            let stanceStart = max(s.times[a], busyUntil), onset = s.times[b]
            guard onset - stanceStart >= t.minStanceSeconds else { continue }

            // The burst must begin soon after the stance ends.
            let search = s.indices(in: onset...(onset + t.burstSearchSeconds)).filter { $0 > b }
            guard search.contains(where: { (act[$0] ?? 0) > t.burstActivity }) else { continue }

            let response = s.indices(in: onset...(onset + t.maxResponseSeconds)).filter { $0 > b }
            guard let peak = response.max(by: { (act[$0] ?? 0) < (act[$1] ?? 0) }), let peakActivity = act[peak] else { continue }
            let shotSearch = s.indices(in: onset...(onset + t.burstSearchSeconds)).filter { $0 > b }
            let shot = shotSearch.max { (wristSpeed(s, $0) ?? 0) < (wristSpeed(s, $1) ?? 0) } ?? peak

            // Response ends when the batter is still again for two frames running (or at the cap).
            var endIndex = response.last ?? peak
            var k = peak + 1
            while k + 1 < n, s.times[k] <= onset + t.maxResponseSeconds {
                if let x = act[k], let y = act[k + 1], x < t.stillActivity, y < t.stillActivity { endIndex = k; break }
                k += 1
            }
            let responseEnd = max(s.times[endIndex], s.times[shot])

            let joints = (a...endIndex).map { idx in
                [BodyPoint.head, .hips, .leftAnkle, .rightAnkle].map { s.conf($0, idx) }.reduce(0, +) / 4
            }
            let jointQuality = clamp((joints.reduce(0, +) / Double(joints.count) - 0.2) / 0.6)
            let stanceFactor = clamp((onset - stanceStart) / 1.5, 0.4, 1)
            let burstFactor = clamp(peakActivity / (2 * t.burstActivity), 0.4, 1)
            let confidence = PoseConfidence.round(min(t.unvalidatedConfidenceCap, stanceFactor * burstFactor * jointQuality))

            out.append(PoseDeliveryWindow(
                stanceStart: stanceStart, onset: onset, shotMoment: s.times[shot], responseEnd: responseEnd,
                start: max(stanceStart, onset - t.preRollSeconds),
                end: min(duration, responseEnd + t.postRollSeconds),
                confidence: confidence))
            busyUntil = responseEnd
        }
        // Playback ranges never overlap: trim each end to the next start. A stance only counts
        // once the previous response has ended, so the next start is never before that.
        for idx in out.indices.dropLast() where out[idx].end > out[idx + 1].start {
            out[idx].end = out[idx + 1].start
        }
        return out
    }
}

enum PoseConfidence {
    /// Two decimals: finer than that would claim precision we don't have.
    static func round(_ v: Double) -> Double { (clamp(v) * 100).rounded() / 100 }

    /// Maps the detector's joint confidence to a 0...1 quality: 0.2 or less → 0, 0.8 or more → 1.
    static func jointQuality(_ c: Double) -> Double { clamp((c - 0.2) / 0.6) }
}
