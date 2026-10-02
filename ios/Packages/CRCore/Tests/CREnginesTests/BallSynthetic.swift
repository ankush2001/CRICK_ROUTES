import Foundation
@testable import CRContract
@testable import CRDomain
@testable import CREngines

/// A synthetic camera behind the bowler, a bowled ball, and rendered frames: everything the ball
/// engine needs, with known truth (no video, no Vision).
struct SyntheticPitch {
    var width = 1080
    var height = 1920
    var focal = 1282.0
    /// Like the founder's clip: about 2° up, small yaw and roll (as in ml/speed/test_speed.py).
    var rvec = (0.04, 0.01, -0.005)
    var centre = (0.05, -3.4, 1.45)

    var camera: PitchCamera {
        PitchCamera(params: [focal, rvec.0, rvec.1, rvec.2, centre.0, centre.1, centre.2], width: width, height: height)
    }

    func project(_ x: Double, _ y: Double, _ z: Double) -> ImagePoint { camera.project(Vec3(x, y, z)).point }

    /// What a careful tap gives: the true position plus a little noise.
    func taps(noise: Double = 0, seed: UInt64 = 7, stumpTops: Bool = true) -> PitchTaps {
        var rng = BallRandom(seed: seed)
        func p(_ x: Double, _ y: Double, _ z: Double) -> ImagePoint {
            let q = project(x, y, z)
            return ImagePoint(q.u + noise * rng.gaussian(), q.v + noise * rng.gaussian())
        }
        let far = PitchDimensions.stumpsToStumpsM, c = PitchDimensions.creaseToStumpsM, h = PitchDimensions.returnCreaseHalfWidthM
        return PitchTaps(bowlerStumpsBase: p(0, 0, 0), bowlerCreaseLeft: p(-h, c, 0), bowlerCreaseRight: p(h, c, 0),
                         batterStumpsBase: p(0, far, 0), batterCreaseLeft: p(-h, far - c, 0), batterCreaseRight: p(h, far - c, 0),
                         bowlerStumpsTop: stumpTops ? p(0, 0, PitchDimensions.stumpHeightM) : nil,
                         batterStumpsTop: stumpTops ? p(0, far, PitchDimensions.stumpHeightM) : nil)
    }

    /// The same taps as a contract calibration (normalised points, off/leg for a right-hander).
    func contractCalibration(noise: Double = 0) -> Calibration {
        let t = taps(noise: noise)
        func n(_ p: ImagePoint) -> [Double] { [p.u / Double(width), p.v / Double(height)] }
        // Right-hander from behind the bowler: off side = left.
        return Calibration(method: .tapStumpsBothEnds,
                           imagePoints: [n(t.batterStumpsBase), n(t.bowlerStumpsBase), n(t.batterCreaseLeft), n(t.batterCreaseRight)],
                           homography: camera.contractHomography(battingHand: .right) ?? [],
                           extraImagePoints: [n(t.bowlerCreaseLeft), n(t.bowlerCreaseRight), n(t.batterStumpsTop!), n(t.bowlerStumpsTop!)])
    }
}

/// A delivery in the view frame (origin bowler's stumps, y towards the batter): released at
/// `release`, straight flight with gravity, a bounce that keeps 60 % of the vertical speed.
struct SyntheticFlight {
    var releaseTime = 3.0
    var speedKph = 110.0
    var releasePoint = (-0.6, 1.3, 2.1)
    /// Where it pitches, metres from the batter's stumps.
    var lengthFromBatter = 8.0
    var flightAfterBounce = 0.25

    /// The ball's centre at time t (nil before release or after the end).
    func position(at t: Double) -> (Double, Double, Double)? {
        let dt = t - releaseTime
        guard dt >= 0 else { return nil }
        let v = speedKph / 3.6
        let (x0, y0, z0) = releasePoint
        let yb = PitchDimensions.stumpsToStumpsM - lengthFromBatter
        let tb = (yb - y0) / v   // flat speed along the pitch
        // Vertical: z0 + vz t − g t²/2 reaches the ball radius at tb.
        let g = 9.81, r = PitchDimensions.ballRadiusM
        let vz = (r - z0 + g * tb * tb / 2) / tb
        let vx = (0 - x0) / (tb + 0.15)
        if dt <= tb {
            return (x0 + vx * dt, y0 + v * dt, z0 + vz * dt - g * dt * dt / 2)
        }
        let a = dt - tb
        guard a <= flightAfterBounce else { return nil }
        let vzBounce = -(vz - g * tb) * 0.6
        return (x0 + vx * dt, yb + v * 0.9 * a, r + vzBounce * a - g * a * a / 2)
    }

    var bounceTime: Double {
        releaseTime + (PitchDimensions.stumpsToStumpsM - lengthFromBatter - releasePoint.1) / (speedKph / 3.6)
    }
}

/// Renders frames of a synthetic delivery for the ball engine.
struct SyntheticBallSource: BallFrameSource {
    var pitch = SyntheticPitch()
    var flights: [SyntheticFlight] = [SyntheticFlight()]
    var fps = 120.0
    var duration = 6.0
    var background: UInt8 = 100
    var ballValue: UInt8 = 230

    func info(of url: URL) async throws -> BallVideoInfo {
        BallVideoInfo(width: pitch.width, height: pitch.height, fps: fps, durationSeconds: duration)
    }

    /// The bowler's last strides: a block flickering in the bottom of the picture for 0.6 s before each release.
    func scanFrames(in url: URL, every: Int, width: Int, progress: @escaping @Sendable (Double) -> Void,
                    _ body: (ScanFrame) throws -> Void) async throws {
        let h = Int((Double(pitch.height) * Double(width) / Double(pitch.width) / 2).rounded()) * 2
        var n = 0
        var frame = 0
        while Double(frame) / fps < duration {
            defer { frame += every }
            let t = Double(frame) / fps
            var luma = [UInt8](repeating: 90, count: width * h)
            if flights.contains(where: { t > $0.releaseTime - 0.7 && t < $0.releaseTime - 0.1 }) {
                let on: UInt8 = n % 2 == 0 ? 200 : 40
                for y in (h * 13 / 16)..<(h * 15 / 16) { for x in (width / 3)..<(width / 3 + 90) { luma[y * width + x] = on } }
            }
            n += 1
            try body(ScanFrame(time: t, width: width, height: h, luma: luma))
        }
        progress(1)
    }

    func frames(in url: URL, start: Double, duration: Double, region: PixelRect,
                _ body: (BallFrame) throws -> Bool) async throws {
        var i = Int((max(0, start) * fps).rounded(.up))
        let cam = pitch.camera
        while Double(i) / fps < start + duration - 1e-9, Double(i) / fps < self.duration {
            let t = Double(i) / fps
            i += 1
            var value = [UInt8](repeating: background, count: region.width * region.height)
            let spread = [UInt8](repeating: 0, count: value.count)
            for f in flights {
                guard let (x, y, z) = f.position(at: t) else { continue }
                let (c, depth) = cam.project(Vec3(x, y, z))
                guard depth > 0 else { continue }
                let r = cam.focalPx * PitchDimensions.ballRadiusM / depth
                draw(&value, region, c.u, c.v, r)
            }
            if try !body(BallFrame(time: t, region: region, value: value, spread: spread)) { break }
        }
    }

    /// An anti-aliased disc (4×4 supersampling).
    @_optimize(speed) func draw(_ img: inout [UInt8], _ reg: PixelRect, _ cu: Double, _ cv: Double, _ r: Double) {
        let x0 = max(reg.x0, Int(cu - r - 1)), x1 = min(reg.x1, Int(cu + r + 2))
        let y0 = max(reg.y0, Int(cv - r - 1)), y1 = min(reg.y1, Int(cv + r + 2))
        guard x0 < x1, y0 < y1 else { return }
        for y in y0..<y1 {
            for x in x0..<x1 {
                var cover = 0.0
                for sy in 0..<4 { for sx in 0..<4 {
                    let px = Double(x) + (Double(sx) + 0.5) / 4 - 0.5, py = Double(y) + (Double(sy) + 0.5) / 4 - 0.5
                    if (px - cu) * (px - cu) + (py - cv) * (py - cv) <= r * r { cover += 1 / 16 }
                } }
                guard cover > 0 else { continue }
                let i = (y - reg.y0) * reg.width + (x - reg.x0)
                img[i] = UInt8(min(255, Double(background) + (Double(ballValue) - Double(background)) * cover))
            }
        }
    }
}

struct BallRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func gaussian() -> Double {
        let u = max(next(), 1e-12), v = next()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}
