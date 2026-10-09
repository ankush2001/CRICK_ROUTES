import Foundation
import CRContract

// Calibration of a camera behind the bowler from points the user taps at BOTH ends of the
// pitch (docs/BALL_TRACKING.md §4.1: the bounce is then interpolated between known points
// instead of extrapolated from the bowler's end, so a tilt error largely cancels).
//
// The "view frame" used for the maths (metres), as in ml/speed/calibrate.py: origin at the
// foot of the middle stump at the BOWLER's end, +y down the pitch towards the batter, +x to
// the right as the camera sees it, +z up. Contract results use the batter frame instead
// (`PitchPoint`: origin at the batter's stumps, y towards the bowler, x = off side).

/// A pixel position in the upright (displayed) video frame: origin top-left, `v` downwards.
public struct ImagePoint: Sendable, Equatable, Codable {
    public var u: Double
    public var v: Double
    public init(_ u: Double, _ v: Double) { self.u = u; self.v = v }
}

/// Pitch dimensions (Laws of Cricket) used by the calibration.
public enum PitchDimensions {
    public static let stumpsToStumpsM = 20.12
    public static let creaseToStumpsM = 1.22
    /// Return creases are 2.64 m apart, so the popping crease meets them 1.32 m either side of middle stump.
    public static let returnCreaseHalfWidthM = 1.32
    public static let stumpHeightM = 0.711
    /// A cricket ball's radius: at the bounce its centre is this far above the pitch.
    public static let ballRadiusM = 0.036
}

/// What the user tapped, in upright-frame pixels. Left and right are as the camera sees them.
public struct PitchTaps: Sendable, Equatable {
    public var bowlerStumpsBase: ImagePoint
    public var bowlerCreaseLeft: ImagePoint
    public var bowlerCreaseRight: ImagePoint
    public var batterStumpsBase: ImagePoint
    public var batterCreaseLeft: ImagePoint
    public var batterCreaseRight: ImagePoint
    /// The tops of the middle stumps (optional: they pin the camera's height and focal length better).
    public var bowlerStumpsTop: ImagePoint?
    public var batterStumpsTop: ImagePoint?

    public init(bowlerStumpsBase: ImagePoint, bowlerCreaseLeft: ImagePoint, bowlerCreaseRight: ImagePoint,
                batterStumpsBase: ImagePoint, batterCreaseLeft: ImagePoint, batterCreaseRight: ImagePoint,
                bowlerStumpsTop: ImagePoint? = nil, batterStumpsTop: ImagePoint? = nil) {
        self.bowlerStumpsBase = bowlerStumpsBase
        self.bowlerCreaseLeft = bowlerCreaseLeft
        self.bowlerCreaseRight = bowlerCreaseRight
        self.batterStumpsBase = batterStumpsBase
        self.batterCreaseLeft = batterCreaseLeft
        self.batterCreaseRight = batterCreaseRight
        self.bowlerStumpsTop = bowlerStumpsTop
        self.batterStumpsTop = batterStumpsTop
    }

    /// (image point, view-frame world point) for every tap.
    var correspondences: [(ImagePoint, Vec3)] {
        let d = PitchDimensions.self
        let far = d.stumpsToStumpsM, crease = d.creaseToStumpsM, half = d.returnCreaseHalfWidthM
        var out: [(ImagePoint, Vec3)] = [
            (bowlerStumpsBase, Vec3(0, 0, 0)),
            (bowlerCreaseLeft, Vec3(-half, crease, 0)),
            (bowlerCreaseRight, Vec3(half, crease, 0)),
            (batterStumpsBase, Vec3(0, far, 0)),
            (batterCreaseLeft, Vec3(-half, far - crease, 0)),
            (batterCreaseRight, Vec3(half, far - crease, 0)),
        ]
        if let p = bowlerStumpsTop { out.append((p, Vec3(0, 0, d.stumpHeightM))) }
        if let p = batterStumpsTop { out.append((p, Vec3(0, far, d.stumpHeightM))) }
        return out
    }

    /// Reads a contract `TAP_STUMPS_BOTH_ENDS` calibration. The contract stores normalised points
    /// by off and leg side; seen from behind the bowler a right-hander's off side is on the left.
    /// Returns nil for other methods or missing points.
    public static func from(_ cal: Calibration, battingHand: BattingHand, width: Int, height: Int) -> PitchTaps? {
        guard cal.method == .tapStumpsBothEnds, cal.imagePoints.count >= 4,
              let extra = cal.extraImagePoints, extra.count >= 2 else { return nil }
        let pts = cal.imagePoints + extra
        guard pts.allSatisfy({ $0.count == 2 }) else { return nil }
        func px(_ i: Int) -> ImagePoint { ImagePoint(pts[i][0] * Double(width), pts[i][1] * Double(height)) }
        let offIsLeft = battingHand != .left
        // imagePoints: batting stumps base, bowling stumps base, batting crease off end, batting crease leg end.
        // extraImagePoints: bowling crease off end, bowling crease leg end, [batting stumps top, bowling stumps top].
        let batOff = px(2), batLeg = px(3), bowlOff = px(4), bowlLeg = px(5)
        return PitchTaps(
            bowlerStumpsBase: px(1),
            bowlerCreaseLeft: offIsLeft ? bowlOff : bowlLeg, bowlerCreaseRight: offIsLeft ? bowlLeg : bowlOff,
            batterStumpsBase: px(0),
            batterCreaseLeft: offIsLeft ? batOff : batLeg, batterCreaseRight: offIsLeft ? batLeg : batOff,
            bowlerStumpsTop: pts.count >= 8 ? px(7) : nil, batterStumpsTop: pts.count >= 8 ? px(6) : nil)
    }
}

/// A pinhole camera in the view frame. Principal point at the image centre, square pixels.
public struct PitchCamera: Sendable, Equatable {
    public var focalPx: Double
    public var width: Int
    public var height: Int
    /// World (view frame) → camera rotation. Camera axes: x right, y down, z forward.
    var rotation: Mat3
    /// Camera centre in the view frame (metres).
    var centre: Vec3

    /// Camera looking along +y, level.
    static let level = Mat3(r0: Vec3(1, 0, 0), r1: Vec3(0, 0, -1), r2: Vec3(0, 1, 0))

    var cx: Double { Double(width) / 2 }
    var cy: Double { Double(height) / 2 }

    public var heightM: Double { centre.z }
    /// How far behind the bowler's stumps the camera is.
    public var behindStumpsM: Double { -centre.y }
    /// Upward tilt of the optical axis, degrees.
    public var tiltDegrees: Double { asin(max(-1, min(1, (rotation.transposed * Vec3(0, 0, 1)).z))) * 180 / .pi }

    /// Parameters for the optimiser: focal length, rotation vector (relative to `level`), centre.
    init(params p: [Double], width: Int, height: Int) {
        focalPx = p[0]
        rotation = Mat3.rotation(Vec3(p[1], p[2], p[3])) * Self.level
        centre = Vec3(p[4], p[5], p[6])
        self.width = width
        self.height = height
    }

    init(focalPx: Double, rotation: Mat3, centre: Vec3, width: Int, height: Int) {
        self.focalPx = focalPx; self.rotation = rotation; self.centre = centre
        self.width = width; self.height = height
    }

    var params: [Double] {
        let r = (rotation * Self.level.transposed).rotationVector
        return [focalPx, r.x, r.y, r.z, centre.x, centre.y, centre.z]
    }

    /// Image position of a world point, and its depth in front of the camera.
    func project(_ p: Vec3) -> (point: ImagePoint, depth: Double) {
        let c = rotation * (p - centre)
        return (ImagePoint(focalPx * c.x / c.z + cx, focalPx * c.y / c.z + cy), c.z)
    }

    /// Unit direction (view frame) of the ray through a pixel.
    func ray(_ p: ImagePoint) -> Vec3 {
        let d = rotation.transposed * Vec3((p.u - cx) / focalPx, (p.v - cy) / focalPx, 1)
        return d / norm(d)
    }

    /// Where the ray through a pixel meets the horizontal plane at height `z` (nil if it never does).
    func point(onPlaneZ z: Double, through p: ImagePoint) -> Vec3? {
        let d = ray(p)
        guard abs(d.z) > 1e-9 else { return nil }
        let s = (z - centre.z) / d.z
        guard s > 0 else { return nil }
        return centre + d * s
    }

    /// The ground-plane homography (view-frame metres x, y → pixels).
    var groundHomography: Mat3 {
        let k = Mat3(r0: Vec3(focalPx, 0, cx), r1: Vec3(0, focalPx, cy), r2: Vec3(0, 0, 1))
        let t = rotation * (Vec3(0, 0, 0) - centre)
        return k * Mat3(columns: rotation.column(0), rotation.column(1), t)
    }

    /// The contract's homography: normalised (0...1) image coordinates → batter-frame pitch metres
    /// (x = off side), row-major, scaled so the last entry is 1.
    public func contractHomography(battingHand: BattingHand) -> [Double]? {
        guard let inv = groundHomography.inverse else { return nil }
        let s: Double = battingHand == .left ? 1 : -1   // view-frame right = leg side for a right-hander
        let toBatter = Mat3(r0: Vec3(s, 0, 0), r1: Vec3(0, -1, PitchDimensions.stumpsToStumpsM), r2: Vec3(0, 0, 1))
        let fromNormalised = Mat3(r0: Vec3(Double(width), 0, 0), r1: Vec3(0, Double(height), 0), r2: Vec3(0, 0, 1))
        let m = (toBatter * inv * fromNormalised).rowMajor
        guard abs(m[8]) > 1e-12 else { return m }
        return m.map { $0 / m[8] }
    }
}

/// A fitted calibration: the camera, how well it fits the taps, and its uncertainty.
public struct PitchCalibration: Sendable {
    public var camera: PitchCamera
    /// Root-mean-square distance between the taps and the fitted camera's projections, pixels.
    public var rmsErrorPx: Double
    /// 7×7 covariance of the camera parameters (focal length, rotation vector, centre), row-major.
    var covariance: [Double]
    /// Whether a Core Motion gravity reading constrained the tilt and roll.
    public var usedGravity: Bool

    public enum Failure: Error, Equatable, Sendable {
        /// The taps don't describe a pitch seen from behind the bowler (wrong order, or points missing).
        case tapsInconsistent
        /// The fit was poor: points tapped in the wrong places, or the phone moved between taps.
        case poorFit(rmsPx: Double)
    }

    /// Standard deviation of a human tap, pixels (the prototype's crease fit left about 2 px).
    static let tapSigmaPx = 2.0
    /// Core Motion gravity on a still tripod: about 0.1–0.2° (docs/SPEED.md §6).
    static let gravitySigmaRad = 0.15 * Double.pi / 180

    /// Fits a camera to the taps: a ground-plane homography from the six pitch points gives a
    /// first camera, then Levenberg–Marquardt refines focal length, rotation and position using
    /// every tap (stump tops included) and, when given, the gravity direction.
    ///
    /// - Parameters:
    ///   - gravity: optional unit vector of gravity in camera axes (x right, y down, z forward),
    ///     from Core Motion while the phone sat on the tripod.
    ///   - focalPx: optional focal length from the camera's intrinsics; otherwise it is fitted.
    public static func fit(_ taps: PitchTaps, width: Int, height: Int, gravity: (Double, Double, Double)? = nil,
                           focalPx: Double? = nil, maxRmsPx: Double = 8) throws -> PitchCalibration {
        let pairs = taps.correspondences
        let ground = pairs.filter { $0.1.z == 0 }
        guard let h = homography(ground.map { ($0.1.x, $0.1.y) }, ground.map(\.0)) else { throw Failure.tapsInconsistent }
        let longSide = Double(max(width, height))
        var starts: [Double] = [focalPx ?? 0.67 * longSide]
        if focalPx == nil, let f = focalFromHomography(h, width: width, height: height), f > 0.3 * longSide, f < 3 * longSide {
            starts.append(f)
        }
        let g = gravity.map { Vec3($0.0, $0.1, $0.2) / norm(Vec3($0.0, $0.1, $0.2)) }
        var best: (cal: PitchCalibration, cost: Double)?
        for f0 in starts {
            guard let cam0 = decompose(h, focalPx: f0, width: width, height: height) else { continue }
            let (cam, cost, cov) = refine(cam0, pairs, gravity: g, fixedFocal: focalPx != nil)
            let rms = rmsError(cam, pairs)
            let cal = PitchCalibration(camera: cam, rmsErrorPx: rms, covariance: cov, usedGravity: g != nil)
            if best == nil || cost < best!.cost { best = (cal, cost) }
        }
        guard let cal = best?.cal else { throw Failure.tapsInconsistent }
        let cam = cal.camera
        // Sanity: a camera above the pitch, behind (or just beside) the bowler's stumps, both ends in front.
        let farDepth = cam.project(Vec3(0, PitchDimensions.stumpsToStumpsM, 0)).depth
        guard cam.heightM > 0.2, cam.heightM < 15, cam.centre.y < 1.0, farDepth > 0,
              cam.project(Vec3(0, 0, 0)).depth > 0 else { throw Failure.tapsInconsistent }
        guard cal.rmsErrorPx <= maxRmsPx else { throw Failure.poorFit(rmsPx: cal.rmsErrorPx) }
        return cal
    }

    /// The fit with Core Motion's gravity (live mode records it at the taps), but only when it agrees
    /// with them: the camera and the motion sensor may not be perfectly aligned, and a wrong tilt
    /// prior would bend every length and speed. If adding gravity makes the taps fit worse by more
    /// than `maxGravityCostPx`, the fit without it is used (`usedGravity` says which).
    /// - Parameter gravity: a vector in the upright picture's camera axes (x right, y down, z forward).
    public static func fit(_ taps: PitchTaps, width: Int, height: Int, checkedGravity gravity: [Double]?,
                           maxRmsPx: Double = 8) throws -> PitchCalibration {
        let plain = try fit(taps, width: width, height: height, maxRmsPx: maxRmsPx)
        guard let g = gravity, g.count == 3, g.allSatisfy(\.isFinite),
              (g[0] * g[0] + g[1] * g[1] + g[2] * g[2]).squareRoot() > 0.5,
              let with = try? fit(taps, width: width, height: height, gravity: (g[0], g[1], g[2]), maxRmsPx: maxRmsPx),
              with.rmsErrorPx <= plain.rmsErrorPx + maxGravityCostPx else { return plain }
        return with
    }

    /// How much worse (pixels, root-mean-square) the taps may fit once gravity is added before it is dropped.
    public static let maxGravityCostPx = 1.0

    /// The camera's height above the pitch is under this (metres): the player is asked to raise the
    /// phone (the calibration error, the largest term in a speed's range, shrinks with height).
    public static let raiseThePhoneBelowM = 1.8

    public var shouldRaiseThePhone: Bool { camera.heightM < Self.raiseThePhoneBelowM }

    // MARK: Homography

    /// Direct linear transform with Hartley normalisation: plane (x, y) → pixels. Needs ≥ 4 points.
    static func homography(_ world: [(Double, Double)], _ image: [ImagePoint]) -> Mat3? {
        guard world.count >= 4, world.count == image.count else { return nil }
        func normaliser(_ pts: [(Double, Double)]) -> Mat3 {
            let n = Double(pts.count)
            let mx = pts.map(\.0).reduce(0, +) / n, my = pts.map(\.1).reduce(0, +) / n
            let d = pts.map { (($0.0 - mx) * ($0.0 - mx) + ($0.1 - my) * ($0.1 - my)).squareRoot() }.reduce(0, +) / n
            let s = d > 1e-12 ? 2.0.squareRoot() / d : 1
            return Mat3(r0: Vec3(s, 0, -s * mx), r1: Vec3(0, s, -s * my), r2: Vec3(0, 0, 1))
        }
        let tw = normaliser(world), ti = normaliser(image.map { ($0.u, $0.v) })
        // Unknowns h0...h7 with h8 = 1: two equations per point, solved by normal equations.
        var ata = [Double](repeating: 0, count: 64), atb = [Double](repeating: 0, count: 8)
        for (w, p) in zip(world, image) {
            let a = tw * Vec3(w.0, w.1, 1), b = ti * Vec3(p.u, p.v, 1)
            let x = a.x / a.z, y = a.y / a.z, u = b.x / b.z, v = b.y / b.z
            let rows: [([Double], Double)] = [([x, y, 1, 0, 0, 0, -u * x, -u * y], u),
                                              ([0, 0, 0, x, y, 1, -v * x, -v * y], v)]
            for (r, rhs) in rows {
                for i in 0..<8 {
                    atb[i] += r[i] * rhs
                    for j in 0..<8 { ata[i * 8 + j] += r[i] * r[j] }
                }
            }
        }
        guard let h = solveLinear(ata, atb), let tiInv = ti.inverse else { return nil }
        let hn = Mat3(rowMajor: h + [1])
        return tiInv * hn * tw
    }

    /// Focal length from a plane homography, assuming square pixels and a centred principal point:
    /// the images of the plane's x and y axes must be orthogonal and equally long once K is removed.
    static func focalFromHomography(_ h: Mat3, width: Int, height: Int) -> Double? {
        let shift = Mat3(r0: Vec3(1, 0, -Double(width) / 2), r1: Vec3(0, 1, -Double(height) / 2), r2: Vec3(0, 0, 1))
        let a = shift * h
        let a1 = a.column(0), a2 = a.column(1)
        let p1 = a1.x * a2.x + a1.y * a2.y, q1 = a1.z * a2.z
        let p2 = a1.x * a1.x + a1.y * a1.y - a2.x * a2.x - a2.y * a2.y, q2 = a1.z * a1.z - a2.z * a2.z
        let denom = p1 * p1 + p2 * p2
        guard denom > 0 else { return nil }
        let w = -(p1 * q1 + p2 * q2) / denom   // w = 1 / f²
        guard w > 0 else { return nil }
        return 1 / w.squareRoot()
    }

    /// Camera pose from a plane homography with a known focal length.
    static func decompose(_ h: Mat3, focalPx f: Double, width: Int, height: Int) -> PitchCamera? {
        let kInv = Mat3(r0: Vec3(1 / f, 0, -Double(width) / 2 / f), r1: Vec3(0, 1 / f, -Double(height) / 2 / f), r2: Vec3(0, 0, 1))
        let a = kInv * h
        var a1 = a.column(0), a2 = a.column(1), a3 = a.column(2)
        var lambda = 2 / (norm(a1) + norm(a2))
        if a3.z * lambda < 0 { lambda = -lambda }   // the plane's origin must be in front of the camera
        a1 *= lambda; a2 *= lambda; a3 *= lambda
        let r1 = a1 / norm(a1)
        var r2 = a2 - r1 * dot(a2, r1)
        guard norm(r2) > 1e-9 else { return nil }
        r2 /= norm(r2)
        let r = Mat3(columns: r1, r2, cross(r1, r2))
        let centre = r.transposed * (Vec3(0, 0, 0) - a3)
        let cam = PitchCamera(focalPx: f, rotation: r, centre: centre, width: width, height: height)
        return cam.params.allSatisfy(\.isFinite) ? cam : nil
    }

    // MARK: Refinement

    static func residuals(_ p: [Double], _ pairs: [(ImagePoint, Vec3)], gravity: Vec3?, width: Int, height: Int) -> [Double] {
        let cam = PitchCamera(params: p, width: width, height: height)
        var r: [Double] = []
        r.reserveCapacity(pairs.count * 2 + 3)
        for (img, world) in pairs {
            let (q, depth) = cam.project(world)
            if depth <= 0 { r += [1e3, 1e3]; continue }
            r += [(q.u - img.u) / tapSigmaPx, (q.v - img.v) / tapSigmaPx]
        }
        if let g = gravity {
            let down = cam.rotation * Vec3(0, 0, -1)
            let d = (down - g) / gravitySigmaRad
            r += [d.x, d.y, d.z]
        }
        return r
    }

    static let steps: [Double] = [0.5, 1e-6, 1e-6, 1e-6, 1e-5, 1e-5, 1e-5]

    static func jacobian(_ p: [Double], _ f: ([Double]) -> [Double]) -> (j: [[Double]], r: [Double]) {
        let r0 = f(p)
        var cols: [[Double]] = []
        for k in 0..<p.count {
            var hi = p, lo = p
            hi[k] += steps[k]; lo[k] -= steps[k]
            let a = f(hi), b = f(lo)
            cols.append(zip(a, b).map { ($0 - $1) / (2 * steps[k]) })
        }
        return (cols, r0)
    }

    static func refine(_ start: PitchCamera, _ pairs: [(ImagePoint, Vec3)], gravity: Vec3?,
                       fixedFocal: Bool) -> (PitchCamera, Double, [Double]) {
        let w = start.width, h = start.height
        let f: ([Double]) -> [Double] = { residuals($0, pairs, gravity: gravity, width: w, height: h) }
        var p = start.params
        var cost = f(p).reduce(0) { $0 + $1 * $1 }
        var lambda = 1e-3
        let free = fixedFocal ? Array(1..<7) : Array(0..<7)
        for _ in 0..<100 {
            let (cols, r) = jacobian(p, f)
            let n = free.count
            var jtj = [Double](repeating: 0, count: n * n), jtr = [Double](repeating: 0, count: n)
            for (a, ka) in free.enumerated() {
                jtr[a] = zip(cols[ka], r).reduce(0) { $0 + $1.0 * $1.1 }
                for (b, kb) in free.enumerated() { jtj[a * n + b] = zip(cols[ka], cols[kb]).reduce(0) { $0 + $1.0 * $1.1 } }
            }
            var improved = false
            for _ in 0..<10 {
                var damped = jtj
                for i in 0..<n { damped[i * n + i] += lambda * max(jtj[i * n + i], 1e-12) }
                guard let delta = solveLinear(damped, jtr.map { -$0 }) else { lambda *= 10; continue }
                var q = p
                for (a, k) in free.enumerated() { q[k] += delta[a] }
                let c = f(q).reduce(0) { $0 + $1 * $1 }
                if c < cost {
                    let gain = cost - c
                    p = q; cost = c; lambda = max(lambda / 3, 1e-9); improved = true
                    if gain < 1e-10 * max(cost, 1) { break }
                    break
                }
                lambda *= 4
            }
            if !improved || lambda > 1e8 { break }
        }
        // Covariance of the parameters: inverse of JᵀJ (residuals are already in units of their
        // sigma), inflated when the taps fit worse than the assumed tap noise.
        let (cols, r) = jacobian(p, f)
        var jtj = [Double](repeating: 0, count: 49)
        for a in 0..<7 { for b in 0..<7 { jtj[a * 7 + b] = zip(cols[a], cols[b]).reduce(0) { $0 + $1.0 * $1.1 } } }
        if fixedFocal { for i in 0..<7 { jtj[i] = 0; jtj[i * 7] = 0 }; jtj[0] = 1e12 }
        let dof = max(1, r.count - (fixedFocal ? 6 : 7))
        let scale = max(1, r.reduce(0) { $0 + $1 * $1 } / Double(dof))
        let cov = (invertMatrix(jtj, n: 7) ?? [Double](repeating: 0, count: 49)).map { $0 * scale }
        return (PitchCamera(params: p, width: w, height: h), cost, cov)
    }

    static func rmsError(_ cam: PitchCamera, _ pairs: [(ImagePoint, Vec3)]) -> Double {
        let sq = pairs.map { img, world -> Double in
            let q = cam.project(world).point
            return (q.u - img.u) * (q.u - img.u) + (q.v - img.v) * (q.v - img.v)
        }
        return (sq.reduce(0, +) / Double(max(1, sq.count))).squareRoot()
    }

    // MARK: Uses

    /// Distance of a bounce from the batter's stumps along the pitch (metres), from the ball's
    /// image position at the bounce: its centre is one ball radius above the pitch.
    public func lengthFromBatterStumps(bounce p: ImagePoint) -> Double? {
        Self.length(camera, p)
    }

    static func length(_ cam: PitchCamera, _ p: ImagePoint) -> Double? {
        guard let q = cam.point(onPlaneZ: PitchDimensions.ballRadiusM, through: p) else { return nil }
        return PitchDimensions.stumpsToStumpsM - q.y
    }

    /// Lateral position of a bounce, view frame (+ = right as the camera sees it). Not reported yet (line is a later PR).
    func lateral(bounce p: ImagePoint) -> Double? {
        camera.point(onPlaneZ: PitchDimensions.ballRadiusM, through: p)?.x
    }

    /// Standard deviation (metres) of the length at a bounce pixel that comes from the calibration alone.
    public func lengthSigmaFromCalibration(bounce p: ImagePoint) -> Double {
        let base = camera.params
        guard let l0 = Self.length(camera, p) else { return .infinity }
        var g = [Double](repeating: 0, count: 7)
        for k in 0..<7 {
            var q = base
            q[k] += Self.steps[k] * 10
            let cam = PitchCamera(params: q, width: camera.width, height: camera.height)
            guard let l = Self.length(cam, p) else { return .infinity }
            g[k] = (l - l0) / (Self.steps[k] * 10)
        }
        var v = 0.0
        for a in 0..<7 { for b in 0..<7 { v += g[a] * covariance[a * 7 + b] * g[b] } }
        return max(v, 0).squareRoot()
    }

    /// The image region a delivery's flight can occupy: from just in front of the bowler's stumps
    /// (at release height) to just past the batter's stumps, up to 2.7 m. The pitch surface in the
    /// first 8 m is left out (the ball is still in the air there unless it is a bouncer), so the
    /// bowler's follow-through and feet don't flood the detector; the prototype did the same with
    /// a fixed band of the picture.
    public func flightRegion(margin: Int = 40) -> PixelRect {
        var us: [Double] = [], vs: [Double] = []
        for y in stride(from: 0.5, through: 21.5, by: 0.5) {
            for x in [-1.8, 1.8] {
                for z in [y < 4 ? 1.2 : (y < 8 ? 0.6 : 0), 2.7] {
                    let (q, depth) = camera.project(Vec3(x, y, z))
                    guard depth > 0.5 else { continue }
                    us.append(q.u); vs.append(q.v)
                }
            }
        }
        guard let u0 = us.min(), let u1 = us.max(), let v0 = vs.min(), let v1 = vs.max() else {
            return PixelRect(x0: 0, y0: 0, x1: camera.width, y1: camera.height)
        }
        let x0 = max(0, Int(u0) - margin), x1 = min(camera.width, Int(u1.rounded(.up)) + margin)
        let y0 = max(0, Int(v0) - margin), y1 = min(camera.height, Int(v1.rounded(.up)) + margin)
        return PixelRect(x0: x0, y0: y0, x1: max(x0 + 2, x1), y1: max(y0 + 2, y1))
    }
}
