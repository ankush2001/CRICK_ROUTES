import Foundation
import CRDomain

// Ball speed from one camera behind the bowler: the Swift port of the prototype's bounce-anchored
// flight fit (`ml/speed/speed_fit.py`, docs/SPEED.md §2).
//
// The ball flies almost straight away from the lens, so its image position alone says little
// about how far it has gone. Two things fix the depth:
//   * the calibrated camera (`PitchCalibration`): every tracked pixel becomes a ray in metres;
//   * the bounce: at the bounce frame the ball's centre is one radius above the calibrated pitch.
// The fit has 7 unknowns: the position and velocity at the first tracked point, and the vertical
// acceleration. That acceleration is **fitted, not assumed**: a seam-up ball with backspin gets
// Magnus lift (the founder's clip fitted −7.0 to −10.7 m/s², not −9.81), and assuming plain gravity
// would put the ball at the wrong distance and the speed off by up to 35 km/h (SPEED.md §2).
// Air drag is modelled for a leather ball; a tennis ball is part of the error budget.
//
// Every speed comes with a 95 % range from an error budget (as the prototype):
//   half-width = √((1.96 fit)² + (1.96 calibration)² + ball type² + track start² + bounce frame² + (1.96 model)²)
// - fit: the speed's standard deviation from the fit's covariance and the pixel noise;
// - calibration: the camera's 7×7 covariance (focal length, tilt, position) propagated through
//   the fit (the prototype moved focal length and tilt only);
// - ball type: leather vs tennis-ball drag;
// - track start: refit without the first 5 frames (hand and arm blur near release);
// - bounce frame: the true bounce can be up to one frame either side;
// - model: unmodelled error (rolling shutter, lens distortion, the calibration model). Not in the
//   prototype: added because two calibrations of the founder's clip (both ends vs the bowler's end)
//   disagreed by 3–8 km/h, more than the other terms allow (docs/SPEED.md §13).
// Timing uses the video's own frame times; `timeScale` turns file seconds into real seconds for
// slow motion written at a lower rate (contract 1.3 `input.capture.recordedFps`, Camera Link).

/// The ball, for air drag (k = ρ C_d A / 2m, per metre).
public enum BallKind: String, Sendable, CaseIterable {
    case leather, tennis

    public init(_ type: BallType) {
        switch type {
        case .leather: self = .leather
        case .tennis: self = .tennis
        }
    }

    public var dragK: Double {
        switch self {
        case .leather: 1.2 * 0.45 * 0.004015 / (2 * 0.156)
        case .tennis: 1.2 * 0.55 * 0.003526 / (2 * 0.057)
        }
    }

    /// At the bounce the ball's centre is this far above the pitch (a tennis ball is a little smaller).
    public var radiusM: Double {
        switch self {
        case .leather: PitchDimensions.ballRadiusM
        case .tennis: 0.0335
        }
    }
}

/// How the 95 % range of one speed is made up, km/h (each term at 95 %).
public struct SpeedBudget: Sendable, Equatable, Codable {
    public var fit: Double
    public var calibration: Double
    public var ballType: Double
    public var trackStart: Double
    public var bounceFrame: Double
    /// Unmodelled error (`BallThresholds.speedModelSigmaKph` at 95 %): rolling shutter, lens
    /// distortion, the calibration model itself.
    public var model: Double = 0
}

/// One delivery's speed: the estimate at the first tracked point (0.3–0.6 m out of the hand,
/// what a radar gun reports as release speed), its 95 % range and a capped confidence.
public struct SpeedReading: Sendable, Equatable {
    public var kph: Double
    public var lowKph: Double
    public var highKph: Double
    /// From the range's half-width, never above `BallThresholds.unvalidatedSpeedCap`.
    public var confidence: Double
    /// Fitted vertical acceleration, m/s² (gravity minus spin lift; −9.81 without spin).
    public var verticalAccel: Double
    public var budget: SpeedBudget
    /// Tracked frames the fit used (outliers removed).
    public var frames: Int
    /// Root-mean-square pixel error of the fit.
    public var rmsPx: Double

    public var halfWidthKph: Double { (highKph - lowKph) / 2 }
}

/// Why a tracked delivery has no speed.
public enum SpeedGap: Error, Sendable, Equatable {
    /// No bounce, so nothing anchors the distance (full balls, the batter in the way).
    case bounceNotFound
    case ballOutOfFrame
    /// Too few tracked frames between release and bounce.
    case tooFewFrames(Int)
    /// The flight fit didn't converge or fitted the track badly.
    case fitFailed
    /// The fit converged on something a bowled ball doesn't do (speed or spin lift out of range).
    case implausible(String)
    /// The 95 % range was wider than `BallThresholds.maxSpeedHalfWidthKph` (usually the calibration).
    case rangeTooWide(halfWidthKph: Double)
}

public enum BallSpeed {
    static let g = 9.81
    /// The bounce constraint: the ball's centre this close (m, one standard deviation) to one radius above the pitch.
    static let bounceSigmaM = 0.02
    /// Parameter scales for the optimiser: position (m), velocity (m/s), vertical acceleration (m/s²).
    static let scale: [Double] = [1, 1, 1, 10, 10, 10, 3]

    /// Measures the speed of a tracked delivery.
    ///
    /// - Parameters:
    ///   - fps: the true capture rate (for the "bounce ± one frame" term). Today `input.fps`; with
    ///     Camera Link it becomes `capture.recordedFps`.
    ///   - timeScale: real seconds per file second (1, or fileFps ÷ recordedFps for slow motion
    ///     written at a lower rate).
    ///   - ballType: the ball the player said was bowled (docs/LIVE_SPEED.md §6). Known: its drag
    ///     and radius, and the "ball type" term is that ball's drag uncertainty
    ///     (`BallThresholds.knownBallDragUncertainty`). nil (not sure): leather drag, and the term is
    ///     the leather-vs-tennis difference, as before.
    public static func measure(_ ball: TrackedBall, calibration: PitchCalibration, fps: Double, timeScale: Double = 1,
                               ballType: BallType? = nil, thresholds t: BallThresholds = .standard) -> Result<SpeedReading, SpeedGap> {
        guard let bounce = ball.bounce else { return .failure(ball.noBounce == .outOfFrame ? .ballOutOfFrame : .bounceNotFound) }
        let pre = ball.points.filter { $0.time <= bounce.time + 1e-6 }
        guard pre.count >= t.minSpeedFrames else { return .failure(.tooFewFrames(pre.count)) }
        let t0 = pre[0].time
        let rel = pre.map { ($0.time - t0) * timeScale }
        let uv = pre.map { ImagePoint($0.u, $0.v) }
        let tb = (bounce.time - t0) * timeScale
        let ballKind = ballType.map(BallKind.init) ?? .leather
        let k = ballKind.dragK, radius = ballKind.radiusM
        let cam = calibration.camera

        guard let base = fit(cam, rel, uv, k: k, bounce: tb, radius: radius, robust: true) else { return .failure(.fitFailed) }
        guard base.rmsPx <= t.maxSpeedFitRmsPx else { return .failure(.fitFailed) }
        let sp = base.speed
        let kph = sp * 3.6
        guard t.plausibleSpeedKph.contains(kph) else { return .failure(.implausible(String(format: "%.0f km/h", kph))) }
        guard t.plausibleVerticalAccel.contains(base.params[6]) else {
            return .failure(.implausible(String(format: "vertical acceleration %.1f m/s²", base.params[6])))
        }
        // Every refit below starts from the base solution on the same (outlier-free) points.
        let keptRel = base.kept.map { rel[$0] }, keptUV = base.kept.map { uv[$0] }
        func refit(_ c: PitchCamera = cam, k kk: Double = k, tb b: Double = tb, skip: Int = 0) -> FlightFit? {
            let r = Array(keptRel.dropFirst(skip)).map { $0 - keptRel[skip] }
            var start = base.params
            if skip > 0 {   // move the start state forward to the new first point
                let s = fly(base.params, [0, keptRel[skip]], k: kk)
                start = [s.pos[1].x, s.pos[1].y, s.pos[1].z, s.vel.x, s.vel.y, s.vel.z, base.params[6]]
            }
            return fit(c, r, Array(keptUV.dropFirst(skip)), k: kk, bounce: b - keptRel[skip], radius: radius, robust: false, start: start)
        }

        // Calibration: the camera's covariance propagated through the fit (gradient by refits at
        // one standard deviation of each parameter).
        let cov = calibration.covariance
        var grad = [Double](repeating: 0, count: 7)
        let p0 = cam.params
        for i in 0..<7 {
            let sd = max(cov[i * 7 + i], 0).squareRoot()
            guard sd > 0 else { continue }
            var p = p0
            p[i] += sd
            guard let f = refit(PitchCamera(params: p, width: cam.width, height: cam.height)) else { return .failure(.fitFailed) }
            grad[i] = (f.speed - sp) / sd
        }
        var calibVar = 0.0
        for a in 0..<7 { for b in 0..<7 { calibVar += grad[a] * cov[a * 7 + b] * grad[b] } }
        let calibSD = max(calibVar, 0).squareRoot()

        // Ball type: not sure → what the other ball's drag would give; known → that ball's own drag uncertainty.
        let otherK = ballType == nil ? (ballKind == .leather ? BallKind.tennis : .leather).dragK : k * (1 + t.knownBallDragUncertainty)
        let ballShift = refit(k: otherK).map { $0.speed - sp } ?? 0
        // Without the first frames the speed is read later, after drag took about k v² Δt off it: add that back.
        let skip = min(5, max(0, keptRel.count - t.minSpeedFrames))
        var skipShift = 0.0
        if skip > 0, let f = refit(skip: skip) { skipShift = f.speed + k * sp * sp * keptRel[skip] - sp }
        let frame = 1 / max(fps, 1)   // one capture frame, real seconds
        let bounceShift = [-1.0, 1.0].compactMap { s in refit(tb: tb + s * frame).map { abs($0.speed - sp) } }.max() ?? 0
        let budget = SpeedBudget(fit: 1.96 * base.speedSD * 3.6, calibration: 1.96 * calibSD * 3.6, ballType: abs(ballShift) * 3.6,
                                 trackStart: abs(skipShift) * 3.6, bounceFrame: bounceShift * 3.6, model: 1.96 * t.speedModelSigmaKph)
        let half = [budget.fit, budget.calibration, budget.ballType, budget.trackStart, budget.bounceFrame, budget.model]
            .reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard half <= t.maxSpeedHalfWidthKph else { return .failure(.rangeTooWide(halfWidthKph: round1(half))) }
        func r1(_ v: Double) -> Double { round1(v) }
        return .success(SpeedReading(
            kph: r1(kph), lowKph: r1(kph - half), highKph: r1(kph + half), confidence: confidence(halfWidthKph: half, thresholds: t),
            verticalAccel: (base.params[6] * 100).rounded() / 100,
            budget: SpeedBudget(fit: r1(budget.fit), calibration: r1(budget.calibration), ballType: r1(budget.ballType),
                                trackStart: r1(budget.trackStart), bounceFrame: r1(budget.bounceFrame), model: r1(budget.model)),
            frames: base.kept.count, rmsPx: (base.rmsPx * 100).rounded() / 100))
    }

    /// Confidence from the 95 % half-width: 1 at `speedFullConfidenceHalfKph` or tighter, falling
    /// to the report floor at `maxSpeedHalfWidthKph`, and never above `unvalidatedSpeedCap`.
    public static func confidence(halfWidthKph h: Double, thresholds t: BallThresholds = .standard) -> Double {
        let full = t.speedFullConfidenceHalfKph, floor = t.maxSpeedHalfWidthKph
        let tight = h <= full ? 1 : 1 - (1 - t.minReportConfidence) * (h - full) / max(floor - full, 1e-9)
        return PoseConfidence.round(max(0, min(tight, BallThresholds.unvalidatedSpeedCap)))
    }

    static func round1(_ v: Double) -> Double { (v * 10).rounded() / 10 }

    // MARK: Flight

    struct FlightState { var pos: [Vec3]; var vel: Vec3 }

    /// Positions at `times` (times[0] = 0, increasing) from the state `p` = (x, y, z, vx, vy, vz, az):
    /// constant vertical acceleration `az` plus quadratic drag, RK4 with steps of at most `maxStep` s.
    static func fly(_ p: [Double], _ times: [Double], k: Double, maxStep: Double = 1.0 / 240) -> FlightState {
        var pos = Vec3(p[0], p[1], p[2]), vel = Vec3(p[3], p[4], p[5])
        let gv = Vec3(0, 0, p[6])
        func acc(_ v: Vec3) -> Vec3 { gv - v * (k * norm(v)) }
        var out = [pos]
        out.reserveCapacity(times.count)
        var now = times.first ?? 0
        for target in times.dropFirst() {
            let n = max(1, Int(((target - now) / maxStep).rounded(.up)))
            let h = (target - now) / Double(n)
            for _ in 0..<n {
                let k1v = acc(vel), k1p = vel
                let k2v = acc(vel + k1v * (h / 2)), k2p = vel + k1v * (h / 2)
                let k3v = acc(vel + k2v * (h / 2)), k3p = vel + k2v * (h / 2)
                let k4v = acc(vel + k3v * h), k4p = vel + k3v * h
                pos += (k1p + k2p * 2 + k3p * 2 + k4p) * (h / 6)
                vel += (k1v + k2v * 2 + k3v * 2 + k4v) * (h / 6)
            }
            now = target
            out.append(pos)
        }
        return FlightState(pos: out, vel: vel)
    }

    // MARK: Fit

    struct FlightFit {
        /// (x, y, z, vx, vy, vz, az) at the first point.
        var params: [Double]
        /// m/s at the first point.
        var speed: Double
        var speedSD: Double
        var rmsPx: Double
        /// Indices of the points kept (outliers dropped).
        var kept: [Int]
    }

    /// Fits the flight to the image track with the bounce pinned to the pitch at `bounce` seconds
    /// after the first point. `robust`: a soft-L1 first pass and outlier removal (beyond 4 robust
    /// standard deviations), as the prototype; refits for the error budget skip it.
    static func fit(_ cam: PitchCamera, _ rel: [Double], _ uv: [ImagePoint], k: Double, bounce tb: Double,
                    radius: Double = PitchDimensions.ballRadiusM, robust: Bool, start: [Double]? = nil) -> FlightFit? {
        guard rel.count >= 8, rel.count == uv.count else { return nil }
        var x: [Double]
        if let start { x = start } else {
            let p0 = cam.centre + cam.ray(uv[0]) * 4.5
            x = [p0.x, p0.y, p0.z, 0, 30, -1, -g]
        }
        var kept = Array(rel.indices)
        func residuals(_ idx: [Int], soft: Bool) -> ([Double]) -> [Double] {
            let times = idx.map { rel[$0] }, obs = idx.map { uv[$0] }
            // The bounce time is integrated too (it can sit a frame after the last point).
            let all = times.last.map { tb > $0 ? times + [tb] : times } ?? times
            let extra = all.count > times.count
            return { p in
                let path = fly(p, all, k: k).pos
                var r = [Double]()
                r.reserveCapacity(obs.count * 2 + 1)
                for (i, o) in obs.enumerated() {
                    let (q, depth) = cam.project(path[i])
                    if depth <= 0.1 { r += [1e3, 1e3]; continue }
                    var du = q.u - o.u, dv = q.v - o.v
                    if soft {   // soft-L1 (f = 1.5 px) as a least-squares residual
                        du = softL1(du); dv = softL1(dv)
                    }
                    r += [du, dv]
                }
                let zb: Double
                if extra { zb = path[path.count - 1].z } else {
                    // tb at or before the last point: integrate to it directly.
                    zb = fly(p, [0, tb], k: k).pos[1].z
                }
                r.append((zb - radius) / bounceSigmaM)
                return r
            }
        }
        if robust {
            for _ in 0..<3 {
                guard let s = levenbergMarquardt(x, residuals(kept, soft: true)) else { return nil }
                x = s.p
                let plain = residuals(kept, soft: false)(x)
                let pix = kept.indices.map { hypot(plain[2 * $0], plain[2 * $0 + 1]) }
                let sigma = max((ballMedian(pix.map { $0 }) ?? 0) / 0.6745, 0.5)
                let keep = kept.indices.filter { pix[$0] < 4 * sigma }.map { kept[$0] }
                if keep.count == kept.count { break }
                guard keep.count >= 8 else { return nil }
                kept = keep
            }
        }
        let f = residuals(kept, soft: false)
        guard let s = levenbergMarquardt(x, f) else { return nil }
        x = s.p
        let r = s.r, n = kept.count
        let pixSq = r.prefix(2 * n).reduce(0) { $0 + $1 * $1 }
        let s2 = max(pixSq / Double(max(1, 2 * n - 7)), 0.25)   // pixel noise, floor 0.5 px
        // Covariance (Jᵀ W J)⁻¹ with the pixel rows weighted by 1 / s².
        var jtj = [Double](repeating: 0, count: 49)
        for a in 0..<7 {
            for b in a..<7 {
                var sum = 0.0
                for row in 0..<r.count {
                    let w = row < 2 * n ? 1 / s2 : 1
                    sum += s.jac[a][row] * s.jac[b][row] * w
                }
                jtj[a * 7 + b] = sum; jtj[b * 7 + a] = sum
            }
        }
        guard let cov = invertMatrix(jtj, n: 7) else { return nil }
        let v = Vec3(x[3], x[4], x[5])
        let sp = norm(v)
        guard sp.isFinite, sp > 0 else { return nil }
        let gdir = v / sp
        var varSp = 0.0
        for a in 0..<3 { for b in 0..<3 { varSp += gdir[a] * cov[(a + 3) * 7 + b + 3] * gdir[b] } }
        return FlightFit(params: x, speed: sp, speedSD: max(varSp, 0).squareRoot(),
                         rmsPx: (pixSq / Double(max(1, 2 * n))).squareRoot(), kept: kept)
    }

    /// Soft-L1 loss (scale 1.5 px) written as a residual whose square is the loss.
    static func softL1(_ r: Double) -> Double {
        let f = 1.5, z = (r / f) * (r / f)
        return (r < 0 ? -1 : 1) * f * (2 * ((1 + z).squareRoot() - 1)).squareRoot()
    }

    /// Levenberg–Marquardt with numeric (central-difference) Jacobians and Marquardt's diagonal damping.
    static func levenbergMarquardt(_ start: [Double], _ f: ([Double]) -> [Double],
                                   maxIterations: Int = 200) -> (p: [Double], r: [Double], jac: [[Double]])? {
        var p = start
        var r = f(p)
        guard r.allSatisfy(\.isFinite) else { return nil }
        var cost = r.reduce(0) { $0 + $1 * $1 }
        var lambda = 1e-3
        let n = p.count
        func jacobian(_ p: [Double]) -> [[Double]] {
            (0..<n).map { i in
                let h = 1e-6 * max(scale[min(i, scale.count - 1)], abs(p[i]))
                var hi = p, lo = p
                hi[i] += h; lo[i] -= h
                let a = f(hi), b = f(lo)
                return zip(a, b).map { ($0 - $1) / (2 * h) }
            }
        }
        var jac = jacobian(p)
        for _ in 0..<maxIterations {
            var jtj = [Double](repeating: 0, count: n * n), jtr = [Double](repeating: 0, count: n)
            for a in 0..<n {
                jtr[a] = zip(jac[a], r).reduce(0) { $0 + $1.0 * $1.1 }
                for b in a..<n {
                    let s = zip(jac[a], jac[b]).reduce(0) { $0 + $1.0 * $1.1 }
                    jtj[a * n + b] = s; jtj[b * n + a] = s
                }
            }
            var improved = false
            for _ in 0..<12 {
                var damped = jtj
                for i in 0..<n { damped[i * n + i] += lambda * max(jtj[i * n + i], 1e-12) }
                guard let delta = solveLinear(damped, jtr.map { -$0 }) else { lambda *= 10; continue }
                let q = zip(p, delta).map { $0 + $1 }
                let rq = f(q)
                let c = rq.reduce(0) { $0 + $1 * $1 }
                if c.isFinite, c < cost {
                    let gain = cost - c
                    p = q; r = rq; cost = c
                    lambda = max(lambda / 3, 1e-12)
                    improved = true
                    if gain < 1e-12 * max(cost, 1) { return (p, r, jacobian(p)) }
                    break
                }
                lambda *= 4
            }
            if !improved || lambda > 1e10 { break }
            jac = jacobian(p)
        }
        return (p, r, jacobian(p))
    }
}
