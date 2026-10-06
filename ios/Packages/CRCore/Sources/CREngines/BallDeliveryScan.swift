import Foundation

/// Finds candidate deliveries in a long clip from motion alone: the port of
/// `ml/speed/motion_scan.py` and `find_deliveries.py`.
///
/// With the phone behind the bowler's stumps, a delivery has a clear signature: the bowler runs
/// through the *bottom* of the picture while the rest of the scene is quiet and the camera is
/// still. Candidates are then confirmed (or not) by the ball tracker.
public struct BallDeliveryScan {
    public struct Sample: Sendable, Equatable {
        public var time: Double
        /// Global image shift against the previous scan frame, scan pixels.
        public var shift: Double
        /// Share of pixels that changed by more than `scanDelta`, per horizontal band (top first).
        public var bands: [Double]
    }

    public struct Candidate: Sendable, Equatable {
        public var start: Double
        public var end: Double
        /// The window the ball tracker searches: the strides, plus the time to release.
        public var trackStart: Double
        public var trackEnd: Double
    }

    let t: BallThresholds
    private var previous: (blurred: [Double], width: Int, height: Int)?
    public private(set) var samples: [Sample] = []

    public init(thresholds: BallThresholds = .standard) { t = thresholds }

    /// Adds the next scan frame (every `scanEvery`-th frame of the video, greyscale, small).
    @_optimize(speed) public mutating func add(_ frame: ScanFrame) {
        let f = Self.blur5(frame.luma, frame.width, frame.height)
        defer { previous = (f, frame.width, frame.height) }
        guard let prev = previous, prev.width == frame.width, prev.height == frame.height else { return }
        let w = frame.width, h = frame.height
        let nb = t.scanBands
        var counts = [Int](repeating: 0, count: nb), totals = [Int](repeating: 0, count: nb)
        let delta = Double(t.scanDelta)
        for y in 0..<h {
            // Band edges as numpy.linspace(0, h, nb + 1).astype(int).
            var b = 0
            while b < nb - 1 && y >= Int(Double(h) * Double(b + 1) / Double(nb)) { b += 1 }
            let row = y * w
            var c = 0
            for x in 0..<w where abs(f[row + x] - prev.blurred[row + x]) > delta { c += 1 }
            counts[b] += c
            totals[b] += w
        }
        let bands = zip(counts, totals).map { $1 > 0 ? Double($0) / Double($1) : 0 }
        samples.append(Sample(time: frame.time, shift: Self.globalShift(prev.blurred, f, w, h), bands: bands))
    }

    /// OpenCV's 5×5 Gaussian with the default sigma uses the binomial kernel [1 4 6 4 1] / 16,
    /// edges reflected. Plain loops (no closures) so `@_optimize(speed)` applies in debug builds too.
    @_optimize(speed) static func blur5(_ img: [UInt8], _ w: Int, _ h: Int) -> [Double] {
        var xs = [Int](repeating: 0, count: w + 4), ys = [Int](repeating: 0, count: h + 4)
        for i in 0..<(w + 4) { xs[i] = reflect(i - 2, w) }
        for i in 0..<(h + 4) { ys[i] = reflect(i - 2, h) }
        var tmp = [Double](repeating: 0, count: w * h), out = tmp
        for y in 0..<h {
            let row = y * w
            for x in 0..<w {
                let a = Double(img[row + xs[x]]) + Double(img[row + xs[x + 4]])
                let b = Double(img[row + xs[x + 1]]) + Double(img[row + xs[x + 3]])
                tmp[row + x] = (a + 4 * b + 6 * Double(img[row + xs[x + 2]])) / 16
            }
        }
        for y in 0..<h {
            let r0 = ys[y] * w, r1 = ys[y + 1] * w, r2 = ys[y + 2] * w, r3 = ys[y + 3] * w, r4 = ys[y + 4] * w
            for x in 0..<w {
                out[y * w + x] = (tmp[r0 + x] + tmp[r4 + x] + 4 * (tmp[r1 + x] + tmp[r3 + x]) + 6 * tmp[r2 + x]) / 16
            }
        }
        return out
    }

    static func reflect(_ i: Int, _ n: Int) -> Int {
        guard n > 1 else { return 0 }
        var i = i
        while i < 0 || i >= n { i = i < 0 ? -i : 2 * n - 2 - i }
        return i
    }

    /// Global shift between two frames: the integer offset (within ±3 px) that best aligns them,
    /// by the sum of absolute differences over every 3rd pixel, each frame normalised to zero mean
    /// and unit spread first (floodlights flicker at 240 fps: whole frames brighten and darken by
    /// about 10 grey levels from one frame to the next). The prototype used phase correlation;
    /// this only has to tell "phone still" (0–1 px) from "phone moved", at a 2 px threshold.
    @_optimize(speed) static func globalShift(_ a: [Double], _ b: [Double], _ w: Int, _ h: Int) -> Double {
        let r = 3, step = 3
        guard w > 4 * r, h > 4 * r else { return 0 }
        func stats(_ img: [Double]) -> (Double, Double) {
            var s = 0.0, s2 = 0.0, n = 0.0
            var y = r
            while y < h - r { var x = r; while x < w - r { let v = img[y * w + x]; s += v; s2 += v * v; n += 1; x += step }; y += step }
            let m = s / n
            return (m, max((s2 / n - m * m).squareRoot(), 1e-6))
        }
        let (ma, sa) = stats(a), (mb, sb) = stats(b)
        var best = (0, 0), bestCost = Double.infinity
        for dy in -r...r {
            for dx in -r...r {
                var cost = 0.0
                var y = r
                while y < h - r {
                    let ra = y * w, rb = (y + dy) * w + dx
                    var x = r
                    while x < w - r { cost += abs((a[ra + x] - ma) / sa - (b[rb + x] - mb) / sb); x += step }
                    y += step
                }
                // Ties go to the smaller shift.
                if cost < bestCost - 1e-9 || (abs(cost - bestCost) <= 1e-9 && dx * dx + dy * dy < best.0 * best.0 + best.1 * best.1) {
                    bestCost = cost; best = (dx, dy)
                }
            }
        }
        return Double(best.0 * best.0 + best.1 * best.1).squareRoot()
    }

    /// Live mode (docs/LIVE_SPEED.md §2): the same rule as `find`, judged on the last
    /// `scanWindowSeconds` of samples up to `time` instead of a fixed grid of windows after the fact.
    public func liveHit(at time: Double) -> Bool {
        let recent = samples.filter { $0.time > time - t.scanWindowSeconds - 1e-9 && $0.time <= time + 1e-9 }
        guard !recent.isEmpty, let nb = recent.first?.bands.count, nb > 0 else { return false }
        func mean(_ row: [Double], _ r: Range<Int>) -> Double { r.isEmpty ? 0 : row[r].reduce(0, +) / Double(r.count) }
        let bot = recent.map { mean($0.bands, Int(Double(nb) * 0.75)..<nb) }.max() ?? 0
        let mid = recent.map { mean($0.bands, Int(Double(nb) * 0.375)..<Int(Double(nb) * 0.75)) }.max() ?? 0
        let top = recent.map { mean($0.bands, 0..<Int(Double(nb) * 0.375)) }.max() ?? 0
        return bot >= t.scanBottomMin && top < t.scanTopMax && mid < t.scanMiddleMax
            && (ballMedian(recent.map(\.shift)) ?? 0) < t.scanMaxShift
    }

    /// Live mode: forgets samples older than `time` (the trigger only looks at the last half second).
    public mutating func dropSamples(before time: Double) {
        if let i = samples.firstIndex(where: { $0.time >= time }), i > 0 { samples.removeFirst(i) }
        else if samples.last.map({ $0.time < time }) ?? false { samples.removeAll() }
    }

    /// Candidate deliveries (rule per 0.5 s window, tuned on the founder's clip):
    /// bottom quarter changed ≥ 6 % of pixels, top 3/8 < 5 %, middle < 8 %, median shift < 2 px.
    /// Windows within 3 s merge.
    public func candidates() -> [Candidate] {
        Self.find(times: samples.map(\.time), shifts: samples.map(\.shift), bands: samples.map(\.bands), thresholds: t)
    }

    public static func find(times: [Double], shifts: [Double], bands: [[Double]], thresholds t: BallThresholds = .standard) -> [Candidate] {
        guard let first = times.first, let last = times.last, let nb = bands.first?.count, nb > 0 else { return [] }
        func mean(_ row: [Double], _ r: Range<Int>) -> Double { r.isEmpty ? 0 : row[r].reduce(0, +) / Double(r.count) }
        let bot = bands.map { mean($0, Int(Double(nb) * 0.75)..<nb) }
        let mid = bands.map { mean($0, Int(Double(nb) * 0.375)..<Int(Double(nb) * 0.75)) }
        let top = bands.map { mean($0, 0..<Int(Double(nb) * 0.375)) }
        var hits: [Double] = []
        var a = first
        while a < last {
            let idx = times.indices.filter { times[$0] >= a && times[$0] < a + t.scanWindowSeconds }
            if !idx.isEmpty,
               idx.map({ bot[$0] }).max()! >= t.scanBottomMin,
               idx.map({ top[$0] }).max()! < t.scanTopMax,
               idx.map({ mid[$0] }).max()! < t.scanMiddleMax,
               (ballMedian(idx.map { shifts[$0] }) ?? 0) < t.scanMaxShift {
                hits.append(a)
            }
            a += t.scanWindowSeconds
        }
        var out: [Candidate] = []
        for h in hits {
            if let lastC = out.last, h - lastC.end <= t.scanMergeSeconds {
                out[out.count - 1].end = h + t.scanWindowSeconds
            } else {
                out.append(Candidate(start: h, end: h + t.scanWindowSeconds, trackStart: 0, trackEnd: 0))
            }
        }
        return out.map { c in
            var c = c
            c.trackStart = c.start
            c.trackEnd = c.end + t.scanTrackTail
            return c
        }
    }
}
