import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

/// A bowled ball with a known speed and spin, flown with the engine's own physics (drag, a
/// constant vertical acceleration), seen by the synthetic behind-the-bowler camera at 240 fps up
/// to its bounce, with pixel noise.
struct SpeedFlight {
    var speedKph = 110.0
    /// Gravity minus spin lift (−9.81 without spin; backspin lifts, topspin dips).
    var verticalAccel = -9.81
    var release = (-0.6, 1.0, 2.05)
    /// Downward release angle, degrees.
    var downDegrees = 6.0
    var lateralDegrees = 1.5
    var fps = 240.0
    var noisePx = 0.5
    /// Where the true bounce falls between frames: 0 = exactly on a frame, 0.5 = half way.
    var bouncePhase = 0.0
    var ball = BallKind.leather
    var seed: UInt64 = 11

    var velocity: Vec3 {
        let v = speedKph / 3.6, d = downDegrees * .pi / 180, l = lateralDegrees * .pi / 180
        return Vec3(v * cos(d) * sin(l), v * cos(d) * cos(l), -v * sin(d))
    }

    var params: [Double] {
        [release.0, release.1, release.2, velocity.x, velocity.y, velocity.z, verticalAccel]
    }

    /// Time from the first point to the ball's centre one radius above the pitch (bisection).
    var bounceTime: Double {
        func z(_ t: Double) -> Double { BallSpeed.fly(params, [0, t], k: ball.dragK).pos[1].z - PitchDimensions.ballRadiusM }
        var lo = 0.0, hi = 2.0
        for _ in 0..<60 { let m = (lo + hi) / 2; if z(m) > 0 { lo = m } else { hi = m } }
        return (lo + hi) / 2
    }

    /// The track: frames from the first one after release up to the last frame before (or at) the bounce.
    func track(pitch: SyntheticPitch = SyntheticPitch(), start: Double = 10, timeStretch: Double = 1) -> TrackedBall {
        let tb = bounceTime
        let last = tb - bouncePhase / fps
        let n = Int((last * fps).rounded(.down))
        let times = (0...n).map { last - Double(n - $0) / fps }
        let path = BallSpeed.fly(params, [0] + times, k: ball.dragK).pos.dropFirst()
        var rng = BallRandom(seed: seed)
        let points = zip(times, path).map { t, p -> BallTrackPoint in
            let q = pitch.camera.project(p).point
            return BallTrackPoint(time: start + t * timeStretch, u: q.u + noisePx * rng.gaussian(), v: q.v + noisePx * rng.gaussian(),
                                  diameter: nil, contrast: 50)
        }
        return TrackedBall(points: points, extendedCount: 0, bounce: points.last, noBounce: nil)
    }
}

@Suite("Ball speed: bounce-anchored flight fit")
struct BallSpeedTests {
    static let pitch = SyntheticPitch()
    static let calibration: PitchCalibration = try! PitchCalibration.fit(pitch.taps(noise: 0), width: 1080, height: 1920)

    func measure(_ f: SpeedFlight, thresholds: BallThresholds = .standard) -> Result<SpeedReading, SpeedGap> {
        BallSpeed.measure(f.track(), calibration: Self.calibration, fps: f.fps, thresholds: thresholds)
    }

    @Test(arguments: [(110.0, -9.81), (132.0, -7.0), (85.0, -12.0), (65.0, -9.0)])
    func recoversTheSpeedWithAndWithoutSpinLift(speed: Double, accel: Double) throws {
        let f = SpeedFlight(speedKph: speed, verticalAccel: accel)
        let s = try measure(f).get()
        #expect(abs(s.kph - speed) < 2.0, "fitted \(s.kph) for \(speed)")
        #expect(abs(s.verticalAccel - accel) < 2.0, "spin lift is fitted, not assumed: \(s.verticalAccel) for \(accel)")
        #expect(s.lowKph <= speed && speed <= s.highKph, "the 95 % range \(s.lowKph)–\(s.highKph) holds the truth \(speed)")
        #expect(s.lowKph < s.kph && s.kph < s.highKph)
        #expect(s.confidence > 0 && s.confidence <= BallThresholds.unvalidatedSpeedCap)
        #expect(s.budget.calibration > 0 && s.budget.ballType > 0, "the budget has its calibration and ball-type terms")
        #expect(s.rmsPx < 1.5)
    }

    @Test func theRangeHoldsTheTruthWhenTheBounceFallsBetweenFrames() throws {
        for phase in [0.3, 0.7] {
            let f = SpeedFlight(speedKph: 118, verticalAccel: -8.0, bouncePhase: phase, seed: 5)
            let s = try measure(f).get()
            #expect(s.lowKph <= 118 && 118 <= s.highKph, "phase \(phase): \(s.lowKph)–\(s.highKph)")
            #expect(s.budget.bounceFrame > 0)
        }
    }

    /// Assuming plain gravity on a ball with backspin lift gives the wrong speed; the engine fits the
    /// lift, so its answer doesn't depend on the assumption (docs/SPEED.md §2, "a trap we found").
    @Test func spinLiftDoesNotBiasTheSpeed() throws {
        let lift = try measure(SpeedFlight(speedKph: 120, verticalAccel: -6.5)).get()
        let plain = try measure(SpeedFlight(speedKph: 120, verticalAccel: -9.81)).get()
        #expect(abs(lift.kph - plain.kph) < 2.5)
        #expect(lift.verticalAccel > plain.verticalAccel + 2)
    }

    @Test func slowMotionFileSecondsAreScaledToRealSeconds() throws {
        let f = SpeedFlight(speedKph: 100)
        let real = try BallSpeed.measure(f.track(), calibration: Self.calibration, fps: 240).get()
        // The same frames written 8× slower (240 fps shown at 30): file seconds × 1/8 = real seconds.
        let slow = try BallSpeed.measure(f.track(timeStretch: 8), calibration: Self.calibration, fps: 240, timeScale: 1.0 / 8).get()
        #expect(abs(real.kph - slow.kph) < 0.2)
        let wrong = try? BallSpeed.measure(f.track(timeStretch: 8), calibration: Self.calibration, fps: 240).get()
        #expect(wrong == nil || abs((wrong?.kph ?? 0) - 100) > 50, "unscaled slow motion is never read as the real speed")
    }

    // MARK: Not measurable

    @Test func noBounceOrOutOfFrameIsNotMeasurable() {
        var t = SpeedFlight().track()
        t.bounce = nil
        t.noBounce = .notSeen
        #expect(BallSpeed.measure(t, calibration: Self.calibration, fps: 240) == .failure(.bounceNotFound))
        t.noBounce = .outOfFrame
        #expect(BallSpeed.measure(t, calibration: Self.calibration, fps: 240) == .failure(.ballOutOfFrame))
    }

    @Test func tooFewFramesIsNotMeasurable() {
        var t = SpeedFlight().track()
        t.points = Array(t.points.suffix(12))
        #expect(BallSpeed.measure(t, calibration: Self.calibration, fps: 240) == .failure(.tooFewFrames(12)))
    }

    @Test func aTrackThatIsNotAFlightIsNotMeasurable() {
        var rng = BallRandom(seed: 3)
        let pts = (0..<60).map { i in
            BallTrackPoint(time: Double(i) / 240, u: 500 + 80 * rng.gaussian(), v: 1200 - Double(i) * 3 + 80 * rng.gaussian(),
                           diameter: nil, contrast: 40)
        }
        let t = TrackedBall(points: pts, extendedCount: 0, bounce: pts.last, noBounce: nil)
        switch BallSpeed.measure(t, calibration: Self.calibration, fps: 240) {
        case .success(let s): Issue.record("a random track got a speed: \(s.kph)")
        case .failure(let gap): #expect(gap == .fitFailed || { if case .implausible = gap { true } else { false } }(), "\(gap)")
        }
    }

    @Test func aRangeTooWideIsNotShown() {
        var t = BallThresholds.standard
        t.maxSpeedHalfWidthKph = 0.5
        guard case .failure(.rangeTooWide(let h)) = measure(SpeedFlight(), thresholds: t) else {
            Issue.record("expected rangeTooWide"); return
        }
        #expect(h > 0.5)
    }

    /// A poor calibration (taps 6 px off) widens the range, through the calibration term.
    @Test func aWorseCalibrationGivesAWiderRange() throws {
        let rough = try PitchCalibration.fit(Self.pitch.taps(noise: 6, seed: 2), width: 1080, height: 1920)
        let f = SpeedFlight(speedKph: 105)
        let good = try BallSpeed.measure(f.track(), calibration: Self.calibration, fps: 240).get()
        var t = BallThresholds.standard
        t.maxSpeedHalfWidthKph = 100
        let bad = try BallSpeed.measure(f.track(), calibration: rough, fps: 240, thresholds: t).get()
        #expect(bad.budget.calibration > good.budget.calibration)
        #expect(bad.halfWidthKph > good.halfWidthKph)
    }

    // MARK: Confidence

    @Test func confidenceFollowsTheRangeAndIsCappedAtMedium() {
        #expect(BallSpeed.confidence(halfWidthKph: 0.5) == BallThresholds.unvalidatedSpeedCap)
        #expect(BallSpeed.confidence(halfWidthKph: 15) == 0.3)
        #expect(BallSpeed.confidence(halfWidthKph: 6) > BallSpeed.confidence(halfWidthKph: 10))
        #expect(BallThresholds.unvalidatedSpeedCap == BallThresholds.unvalidatedLengthCap)
        #expect(BallThresholds.unvalidatedSpeedCap == SpeedSummary.confidenceCap)
        #expect(BallThresholds.unvalidatedSpeedCap < 0.8, "never High until the radar session")
    }
}
