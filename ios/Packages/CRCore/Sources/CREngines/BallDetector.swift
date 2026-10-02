import Foundation

/// Finds ball-like blobs in one frame: the Swift port of `detect_frame` in
/// `ml/speed/track_ball.py` (classical image processing, no trained model).
///
/// 1. **Brighter than both neighbours.** D = V(t) − max(V(t−k), V(t+k)), V = max(R, G, B). A white
///    ball that has moved on in the frames k before and after is bright in D; still things cancel
///    and dark moving things come out negative.
/// 2. **White, round, right-sized.** Pixels with D above the threshold that are bright and grey in
///    the frame itself; a 2×2 opening; then blobs that aren't long and thin or ragged, with a
///    contrast of at least 40 grey levels.
/// 3. **Size** across the direction of travel: 4·√(smallest eigenvalue) of the half-maximum
///    region's second moments, so motion blur doesn't inflate it.
public enum BallDetector {
    @_optimize(speed) public static func detect(prev: BallFrame, cur: BallFrame, next: BallFrame,
                              thresholds t: BallThresholds = .standard) -> [BallDetection] {
        let w = cur.region.width, h = cur.region.height
        let n = w * h
        guard n > 0, prev.value.count == n, next.value.count == n else { return [] }
        var d = [Int16](repeating: 0, count: n)
        var mask = [UInt8](repeating: 0, count: n)
        // Plain loops (no closures): `@_optimize(speed)` keeps them fast in debug test builds too.
        let vc = cur.value, vp = prev.value, vn = next.value, sc = cur.spread
        let thr = Int16(t.differenceThreshold), minV = UInt8(t.minValue), maxS = UInt8(t.maxSpread)
        for i in 0..<n {
            let diff = Int16(vc[i]) - Int16(max(vp[i], vn[i]))
            d[i] = diff
            if diff > thr && vc[i] > minV && sc[i] < maxS { mask[i] = 1 }
        }
        let opened = open2x2(mask, w, h)
        return components(opened, d, w, h, t).map { c in
            var det = c
            det.u += Double(cur.region.x0)
            det.v += Double(cur.region.y0)
            return det
        }
    }

    /// Morphological opening with a 2×2 square exactly as OpenCV's `morphologyEx` does it in the
    /// prototype: an even-sized kernel is anchored at its second pixel, so the opened blob comes out
    /// shifted one pixel right and down. That shift matters: the contrast filter is then measured
    /// over partly the wrong pixels, which (by accident) throws out 2×2 and 3×3 specks of noise,
    /// and the ball on the founder's clip depends on it (18 blobs a frame without it, 3 with it).
    /// The port keeps the behaviour and takes the pixel back off the centroid (`components`).
    @_optimize(speed) static func open2x2(_ m: [UInt8], _ w: Int, _ h: Int) -> [UInt8] {
        guard w > 1, h > 1 else { return [UInt8](repeating: 0, count: m.count) }
        // Erode: a pixel stays if it and its left, upper and upper-left neighbours are set (outside the image counts as set).
        var eroded = [UInt8](repeating: 0, count: m.count)
        for y in 0..<h {
            let row = y * w
            for x in 0..<w where m[row + x] != 0 {
                let left = x == 0 || m[row + x - 1] != 0, up = y == 0 || m[row - w + x] != 0
                let upLeft = x == 0 || y == 0 || m[row - w + x - 1] != 0
                if left && up && upLeft { eroded[row + x] = 1 }
            }
        }
        // Dilate with the same anchor: set a pixel and its right, lower and lower-right neighbours.
        var out = [UInt8](repeating: 0, count: m.count)
        for y in 0..<h {
            let row = y * w
            for x in 0..<w where eroded[row + x] != 0 {
                out[row + x] = 1
                if x + 1 < w { out[row + x + 1] = 1 }
                if y + 1 < h { out[row + w + x] = 1; if x + 1 < w { out[row + w + x + 1] = 1 } }
            }
        }
        return out
    }

    /// 8-connected blobs of the mask that pass the shape and contrast filters (region-relative coordinates).
    @_optimize(speed) static func components(_ mask: [UInt8], _ d: [Int16], _ w: Int, _ h: Int, _ t: BallThresholds) -> [BallDetection] {
        var label = [Int32](repeating: 0, count: mask.count)
        var out: [BallDetection] = []
        var next: Int32 = 0
        var stack: [Int] = []
        for start in 0..<mask.count where mask[start] != 0 && label[start] == 0 {
            next += 1
            label[start] = next
            stack.append(start)
            var pixels: [Int] = []
            var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
            var sumX = 0.0, sumY = 0.0, sumD = 0.0
            while let p = stack.popLast() {
                pixels.append(p)
                let x = p % w, y = p / w
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                sumX += Double(x); sumY += Double(y); sumD += Double(d[p])
                for dy in -1...1 {
                    let yy = y + dy
                    guard yy >= 0, yy < h else { continue }
                    for dx in -1...1 {
                        let xx = x + dx
                        guard xx >= 0, xx < w else { continue }
                        let q = yy * w + xx
                        if mask[q] != 0 && label[q] == 0 { label[q] = next; stack.append(q) }
                    }
                }
            }
            let area = pixels.count
            guard area >= t.minArea, area <= t.maxArea else { continue }
            let bw = maxX - minX + 1, bh = maxY - minY + 1
            if max(bw, bh) > t.maxElongation * max(1, min(bw, bh)) || Double(area) / Double(bw * bh) < t.minFill { continue }
            let contrast = sumD / Double(area)
            guard contrast >= t.minContrast else { continue }
            let pad = 3
            let diam = minorDiameter(d, w, h, x0: max(0, minX - pad), y0: max(0, minY - pad),
                                     x1: min(w, maxX + 1 + pad), y1: min(h, maxY + 1 + pad))
            // − 1: the opening shifted the blob one pixel right and down (see `open2x2`).
            out.append(BallDetection(u: sumX / Double(area) - 1, v: sumY / Double(area) - 1, area: area,
                                     diameter: (diam * 100).rounded() / 100, contrast: (contrast * 10).rounded() / 10))
        }
        return out
    }

    /// 4·√(smallest eigenvalue) of the covariance of the pixels at or above half the patch's peak.
    @_optimize(speed) static func minorDiameter(_ d: [Int16], _ w: Int, _ h: Int, x0: Int, y0: Int, x1: Int, y1: Int) -> Double {
        var peak: Int16 = 0
        for y in y0..<y1 { for x in x0..<x1 { peak = max(peak, d[y * w + x]) } }
        let half = 0.5 * Double(peak)
        var xs: [Double] = [], ys: [Double] = []
        for y in y0..<y1 {
            for x in x0..<x1 where Double(max(d[y * w + x], 0)) >= half {
                xs.append(Double(x - x0)); ys.append(Double(y - y0))
            }
        }
        guard xs.count >= 3 else { return Double(max(1, xs.count)) }
        let n = Double(xs.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        var sxx = 0.0, syy = 0.0, sxy = 0.0
        for (x, y) in zip(xs, ys) { sxx += (x - mx) * (x - mx); syy += (y - my) * (y - my); sxy += (x - mx) * (y - my) }
        // numpy.cov uses N − 1; plus 1/12 for pixel quantisation.
        sxx = sxx / (n - 1) + 1.0 / 12; syy = syy / (n - 1) + 1.0 / 12; sxy /= (n - 1)
        let tr = sxx + syy, det = sxx * syy - sxy * sxy
        let lmin = tr / 2 - max(0, tr * tr / 4 - det).squareRoot()
        return 4 * max(lmin, 1e-3).squareRoot()
    }
}

/// Builds tracks from per-frame detections: the port of `build_tracks` and `score` in
/// `track_ball.py`. Greedy, with a constant-velocity prediction and a gate that grows with speed.
/// Among tracks of 15+ frames that move at least 60 px, the ball is the one that shrinks
/// (it flies away from a camera behind the bowler) and lasts longest.
public enum BallTracker {
    public typealias Ref = (frame: Int, index: Int)

    public static func tracks(_ dets: [[BallDetection]], thresholds t: BallThresholds = .standard) -> [[Ref]] {
        var tracks: [[Ref]] = []
        var used = Set<Int>()   // frame << 20 | index
        func key(_ r: Ref) -> Int { r.frame << 20 | r.index }
        for i0 in dets.indices {
            for j0 in dets[i0].indices where !used.contains(key((i0, j0))) {
                var tr: [Ref] = [(i0, j0)]
                var gap = 0, i = i0
                while i + 1 < dets.count && gap <= t.maxTrackGap {
                    i += 1
                    let a = tr[tr.count - 1]
                    let ua = dets[a.frame][a.index].u, va = dets[a.frame][a.index].v
                    var pu = ua, pv = va, gate = 40.0
                    if tr.count >= 2 {
                        let b = tr[tr.count - 2]
                        let span = Double(a.frame - b.frame)
                        let vu = (ua - dets[b.frame][b.index].u) / span, vv = (va - dets[b.frame][b.index].v) / span
                        let dt = Double(i - a.frame)
                        pu = ua + vu * dt; pv = va + vv * dt
                        gate = 5 + 0.5 * (vu * vu + vv * vv).squareRoot() * dt
                    }
                    var best: Int?
                    var bd = gate
                    for (j, det) in dets[i].enumerated() {
                        let dist = ((det.u - pu) * (det.u - pu) + (det.v - pv) * (det.v - pv)).squareRoot()
                        if dist < bd && !used.contains(key((i, j))) { best = j; bd = dist }
                    }
                    guard let j = best else { gap += 1; continue }
                    gap = 0
                    tr.append((i, j))
                }
                if tr.count >= t.minTrackLength {
                    let f = dets[tr[0].frame][tr[0].index], l = dets[tr[tr.count - 1].frame][tr[tr.count - 1].index]
                    if ((l.u - f.u) * (l.u - f.u) + (l.v - f.v) * (l.v - f.v)).squareRoot() > t.minTravelPx {
                        tracks.append(tr)
                        for r in tr { used.insert(key(r)) }
                    }
                }
            }
        }
        return tracks
    }

    public static func score(_ tr: [Ref], _ dets: [[BallDetection]], thresholds t: BallThresholds = .standard) -> Double {
        let ds = tr.map { dets[$0.frame][$0.index].diameter }
        let third = ds.count / 3
        guard third > 0, let first = ballMedian(Array(ds.prefix(third))), let last = ballMedian(Array(ds.suffix(third))) else { return 0 }
        let shrink = first / max(last, 0.5)
        guard shrink > t.minShrink else { return 0 }
        let near = first >= t.nearDiameterPx ? 1.0 : 0.2
        return Double(ds.count) * min(shrink, 3) * near
    }

    /// The ball's track, or nil when nothing in the window behaves like a bowled ball.
    public static func ball(_ dets: [[BallDetection]], times: [Double], thresholds t: BallThresholds = .standard) -> [BallTrackPoint]? {
        let all = tracks(dets, thresholds: t)
        // Highest score; ties keep the earlier track (Python's stable sort).
        var best: (tr: [Ref], s: Double)?
        for tr in all {
            let s = score(tr, dets, thresholds: t)
            if s > (best?.s ?? 0) { best = (tr, s) }
        }
        guard let tr = best?.tr else { return nil }
        return tr.map { r in
            let d = dets[r.frame][r.index]
            return BallTrackPoint(time: times[r.frame], u: d.u, v: d.v, diameter: d.diameter, contrast: d.contrast)
        }
    }
}

/// Follows the ball beyond the main track, where it is only 4–6 px across and faint against the
/// pitch, then looks for the bounce: the port of `extend_track.py`.
///
/// The prototype predicted the next position with a 3-D physics fit through the calibrated
/// camera. Here the prediction is a quadratic in time fitted to the last 20 image positions,
/// which needs no calibration and agrees with the physics a frame or two ahead (the window it
/// opens is 9 px or more). A much weaker detector then looks only in that window.
///
/// After the bounce the ball climbs back up the picture, away from the pre-bounce prediction:
/// such points are kept as "after"; six in a row end the search. Frames are fed in time order.
public struct BallExtender {
    let t: BallThresholds
    let lastTrackTime: Double
    private(set) var times: [Double]
    private(set) var us: [Double]
    private(set) var vs: [Double]
    private var fitU: [Double] = []
    private var fitV: [Double] = []
    private var fitOrigin = 0.0
    private(set) var added: [BallTrackPoint] = []
    private(set) var after: [BallTrackPoint] = []
    private var misses = 0
    private(set) var leftFrame = false
    private(set) var finished = false
    private var ring: [BallFrame] = []

    public init(track: [BallTrackPoint], thresholds: BallThresholds = .standard) {
        t = thresholds
        lastTrackTime = track.last?.time ?? 0
        times = track.map(\.time); us = track.map(\.u); vs = track.map(\.v)
        refit()
    }

    mutating func refit() {
        let k = min(t.predictionPoints, times.count)
        let ts = Array(times.suffix(k)), u = Array(us.suffix(k)), v = Array(vs.suffix(k))
        fitOrigin = ts.last ?? 0
        let rel = ts.map { $0 - fitOrigin }
        let degree = k >= 6 ? 2 : (k >= 2 ? 1 : 0)
        fitU = polyfit(rel, u, degree: degree) ?? [u.last ?? 0]
        fitV = polyfit(rel, v, degree: degree) ?? [v.last ?? 0]
    }

    func predict(_ time: Double) -> (Double, Double) {
        (polyval(fitU, time - fitOrigin), polyval(fitV, time - fitOrigin))
    }

    /// Feeds the next decoded frame. Returns false once the search is over.
    public mutating func feed(_ frame: BallFrame) -> Bool {
        guard !finished else { return false }
        ring.append(frame)
        let span = 2 * t.neighbourGap + 1
        if ring.count > span { ring.removeFirst(ring.count - span) }
        guard ring.count == span else { return true }
        process(prev: ring[0], cur: ring[t.neighbourGap], next: ring[span - 1])
        return !finished
    }

    private mutating func process(prev: BallFrame, cur: BallFrame, next: BallFrame) {
        let time = cur.time
        guard time > lastTrackTime + 1e-6 else { return }
        let (pu, pv) = predict(time)
        let reg = cur.region
        let w = reg.width, h = reg.height
        let r = Double(t.extensionSearchPx + 2 * misses)
        let cu = pu - Double(reg.x0), cv = pv - Double(reg.y0)
        let ya = Int(max(0, cv - r)), yb = Int(min(Double(h), cv + r + 1))
        let xa = Int(max(0, cu - r)), xb = Int(min(Double(w), cu + r + 1))
        if yb - ya < 3 || xb - xa < 3 { leftFrame = true; finished = true; return }
        // Blurred difference image over the window plus 2 px (for the centroid), from raw D over plus 6 px.
        let bx0 = max(0, xa - 2), bx1 = min(w, xb + 2), by0 = max(0, ya - 2), by1 = min(h, yb + 2)
        let blurred = BallExtender.blurredDifference(prev: prev, cur: cur, next: next, x0: bx0, y0: by0, x1: bx1, y1: by1)
        let bw = bx1 - bx0
        func bd(_ x: Int, _ y: Int) -> Double { blurred[(y - by0) * bw + (x - bx0)] }
        var peak = -Double.infinity, px = xa, py = ya
        for y in ya..<yb { for x in xa..<xb where bd(x, y) > peak { peak = bd(x, y); px = x; py = y } }
        if peak < t.weakThreshold {
            misses += 1
            if misses > t.maxMisses { finished = true }
            return
        }
        var sw = 0.0, su = 0.0, sv = 0.0
        for y in max(by0, py - 2)..<min(by1, py + 3) {
            for x in max(bx0, px - 2)..<min(bx1, px + 3) {
                let wgt = max(0, bd(x, y) - peak / 2)
                sw += wgt; su += wgt * Double(x); sv += wgt * Double(y)
            }
        }
        let u = (sw > 0 ? su / sw : Double(px)) + Double(reg.x0)
        let v = (sw > 0 ? sv / sw : Double(py)) + Double(reg.y0)
        let err = ((u - pu) * (u - pu) + (v - pv) * (v - pv)).squareRoot()
        let point = BallTrackPoint(time: time, u: u, v: v, diameter: nil, contrast: (peak * 10).rounded() / 10)
        let gate = (added.count < 4 ? t.gatePx + 3 : t.gatePx) + 0.5 * Double(misses)
        if err <= gate {
            after.removeAll()   // a short run of off-path points was clutter, not the bounce
            added.append(point)
            times.append(time); us.append(u); vs.append(v)
            misses = 0
            refit()
        } else {
            after.append(point)
            misses += 1
            if after.count >= t.maxOffPath || misses > t.maxMisses { finished = true }
        }
    }

    /// D = V − max(V(t−k), V(t+k)) over a rectangle, blurred with a Gaussian of σ = 1 px
    /// (9 taps, edges reflected as OpenCV does), as floats.
    @_optimize(speed) static func blurredDifference(prev: BallFrame, cur: BallFrame, next: BallFrame, x0: Int, y0: Int, x1: Int, y1: Int) -> [Double] {
        let w = cur.region.width, h = cur.region.height
        let radius = 4
        let kernel: [Double] = {
            let raw = (-radius...radius).map { exp(-Double($0 * $0) / 2) }
            let s = raw.reduce(0, +)
            return raw.map { $0 / s }
        }()
        func reflect(_ i: Int, _ n: Int) -> Int {
            guard n > 1 else { return 0 }
            var i = i
            while i < 0 || i >= n { i = i < 0 ? -i : 2 * n - 2 - i }
            return i
        }
        let ex0 = x0 - radius, ey0 = y0 - radius, ew = (x1 - x0) + 2 * radius, eh = (y1 - y0) + 2 * radius
        var raw = [Double](repeating: 0, count: ew * eh)
        for yy in 0..<eh {
            let y = reflect(ey0 + yy, h)
            for xx in 0..<ew {
                let i = y * w + reflect(ex0 + xx, w)
                raw[yy * ew + xx] = Double(cur.value[i]) - Double(max(prev.value[i], next.value[i]))
            }
        }
        // Separable blur: rows, then columns.
        var tmp = [Double](repeating: 0, count: ew * eh)
        for yy in 0..<eh {
            for xx in radius..<(ew - radius) {
                var s = 0.0
                for k in -radius...radius { s += kernel[k + radius] * raw[yy * ew + xx + k] }
                tmp[yy * ew + xx] = s
            }
        }
        let ow = x1 - x0, oh = y1 - y0
        var out = [Double](repeating: 0, count: ow * oh)
        for yy in 0..<oh {
            for xx in 0..<ow {
                var s = 0.0
                for k in -radius...radius { s += kernel[k + radius] * tmp[(yy + radius + k) * ew + xx + radius] }
                out[yy * ow + xx] = s
            }
        }
        return out
    }

    /// The bounce: the lowest point in the picture (largest v) of the last six extension points,
    /// if at least three off-path points after it climb back up the picture.
    public static func findBounce(added: [BallTrackPoint], after: [BallTrackPoint], need: Int = 3) -> BallTrackPoint? {
        guard !added.isEmpty, after.count >= need else { return nil }
        var low = added.suffix(6).first!
        for p in added.suffix(6) where p.v > low.v { low = p }
        let rising = Array(after.filter { $0.time > low.time }.prefix(need))
        guard rising.count == need, rising.allSatisfy({ $0.v < low.v - 0.5 }) else { return nil }
        guard rising[need - 1].v < rising[0].v else { return nil }
        return low
    }

    /// A bounce inside a track: the lowest point in the picture, after the ball has come down
    /// at least 20 px, followed by `need` points that each sit higher and keep climbing.
    public static func bounceIndex(in track: [BallTrackPoint], need: Int = 3) -> Int? {
        guard track.count > need + 2, let i = track.indices.max(by: { track[$0].v < track[$1].v }) else { return nil }
        guard i + need < track.count, track[i].v - track[0].v >= 20 else { return nil }
        // The true bounce can fall between frames, so the first point after it may be only just higher.
        let rising = track[(i + 1)...(i + need)]
        guard rising.allSatisfy({ $0.v < track[i].v }), rising.last!.v < rising.first!.v,
              track[i].v - rising.last!.v >= 1.5 else { return nil }
        return i
    }

    /// The outcome once the frames have run out or the search ended.
    public func result(track: [BallTrackPoint]) -> TrackedBall {
        var bounce = Self.findBounce(added: added, after: after, need: t.bounceRisingPoints)
        // Where the ball moves only a pixel or two a frame, the image-space prediction can follow it
        // round the bounce instead of running away from it: then the climb is inside the followed points.
        if bounce == nil, let i = Self.bounceIndex(in: track + added, need: t.bounceRisingPoints) {
            bounce = (track + added)[i]
        }
        var reason: NoBounceReason?
        if bounce == nil {
            // Out of the picture: the search window was cut off at the edge, or the last point sits at it.
            var nearEdge = false
            if let last = added.last ?? track.last, let reg = ring.last?.region {
                let m = Double(t.extensionSearchPx)
                nearEdge = last.u - Double(reg.x0) < m || Double(reg.x1) - last.u < m
                    || last.v - Double(reg.y0) < m || Double(reg.y1) - last.v < m
            }
            reason = leftFrame || nearEdge ? .outOfFrame : .notSeen
        }
        let points = track + added.filter { p in bounce.map { p.time <= $0.time } ?? true }
        return TrackedBall(points: points, extendedCount: points.count - track.count, bounce: bounce, noBounce: reason)
    }
}
