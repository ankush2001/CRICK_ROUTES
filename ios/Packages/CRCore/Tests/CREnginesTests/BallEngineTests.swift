import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

private let contractDir: URL = {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/schema").path) {
        dir = dir.deletingLastPathComponent()
    }
    return dir.appendingPathComponent("contract")
}()

func contractZones() throws -> ZoneClassifier {
    let d = JSONDecoder()
    return ZoneClassifier(
        pace: try d.decode(ZoneConfig.self, from: Data(contentsOf: contractDir.appendingPathComponent("config/zones.pace.json"))),
        spin: try d.decode(ZoneConfig.self, from: Data(contentsOf: contractDir.appendingPathComponent("config/zones.spin.json"))))
}

/// A quarter-size picture keeps the rendered end-to-end tests quick in debug builds (the image
/// kernels are about 200 times slower unoptimised). Pixel thresholds are scaled to match; the
/// full-size behaviour is checked on the founder's clip (CRBallVisionTests, local only).
let smallPitch = SyntheticPitch(width: 270, height: 480, focal: 320, centre: (0.05, -2.0, 1.45))
let smallThresholds: BallThresholds = {
    var t = BallThresholds.standard
    t.nearDiameterPx = 4.5
    t.minTravelPx = 30
    t.minArea = 2
    t.scanWidth = 135
    return t
}()

func ballContext(calibration: Calibration?, camera: CameraPosition = .behindBowler, fps: Double = 120,
                 pitch: SyntheticPitch = smallPitch, duration: Double = 6) -> AnalysisContext {
    AnalysisContext(sessionId: "ses_ball", mode: .nets, battingHand: .right, captureProfile: .highFPS,
                    cameraPosition: camera, bowlers: [Bowler(id: "bwl_1", type: .pace)], calibration: calibration,
                    video: VideoMetadata(durationSeconds: duration, width: pitch.width, height: pitch.height, fps: fps, fileSizeBytes: 1))
}

// MARK: - Calibration

@Suite("Ball engine: calibration")
struct PitchCalibrationTests {
    @Test func homographyIsExactOnFourPoints() throws {
        let pitch = SyntheticPitch()
        let world = [(0.0, 0.0), (-1.32, 1.22), (1.32, 1.22), (0, 20.12)]
        let image = world.map { pitch.project($0.0, $0.1, 0) }
        let h = try #require(PitchCalibration.homography(world, image))
        let q = h * Vec3(0.5, 10, 1)
        let truth = pitch.project(0.5, 10, 0)
        #expect(abs(q.x / q.z - truth.u) < 1e-6 && abs(q.y / q.z - truth.v) < 1e-6)
    }

    @Test func recoversTheCameraFromBothEndsTaps() throws {
        let pitch = SyntheticPitch()
        let cal = try PitchCalibration.fit(pitch.taps(noise: 1.0), width: pitch.width, height: pitch.height)
        #expect(abs(cal.camera.focalPx - 1282) / 1282 < 0.05)
        #expect(abs(cal.camera.heightM - 1.45) < 0.1)
        #expect(abs(cal.camera.behindStumpsM - 3.4) < 0.3)
        #expect(cal.rmsErrorPx < 3)
        // A bounce 8 m from the batter's stumps comes back within 15 cm.
        let bounce = pitch.project(0.1, 20.12 - 8, PitchDimensions.ballRadiusM)
        let l = try #require(cal.lengthFromBatterStumps(bounce: bounce))
        #expect(abs(l - 8) < 0.15)
        #expect(cal.lengthSigmaFromCalibration(bounce: bounce) < 0.5)
    }

    @Test func gravityPinsTheTilt() throws {
        let pitch = SyntheticPitch()
        let down = pitch.camera.rotation * Vec3(0, 0, -1)
        let cal = try PitchCalibration.fit(pitch.taps(noise: 2.0), width: pitch.width, height: pitch.height,
                                           gravity: (down.x, down.y, down.z))
        #expect(cal.usedGravity)
        #expect(abs(cal.camera.tiltDegrees - pitch.camera.tiltDegrees) < 0.2)
    }

    @Test func ignoresTheBallRadiusNowhere() throws {
        // The ball's centre is 3.6 cm up: projecting it to the ground instead would add ~40 cm.
        let pitch = SyntheticPitch()
        let cal = try PitchCalibration.fit(pitch.taps(), width: pitch.width, height: pitch.height)
        let centre = pitch.project(0, 20.12 - 10, PitchDimensions.ballRadiusM)
        let ground = try #require(cal.camera.point(onPlaneZ: 0, through: centre))
        #expect(abs((20.12 - ground.y) - 10) > 0.2)
        let l = try #require(cal.lengthFromBatterStumps(bounce: centre)); #expect(abs(l - 10) < 0.02, "\(l) f=\(cal.camera.focalPx) rms=\(cal.rmsErrorPx)")
    }

    @Test func swappedOrMissingTapsAreRejected() throws {
        let pitch = SyntheticPitch()
        var t = pitch.taps()
        swap(&t.bowlerCreaseLeft, &t.bowlerCreaseRight)
        swap(&t.batterCreaseLeft, &t.batterCreaseRight)
        #expect(throws: PitchCalibration.Failure.self) { try PitchCalibration.fit(t, width: pitch.width, height: pitch.height) }
        var far = pitch.taps()
        far.batterStumpsBase = ImagePoint(far.batterStumpsBase.u + 80, far.batterStumpsBase.v + 60)
        #expect(throws: PitchCalibration.Failure.self) { try PitchCalibration.fit(far, width: pitch.width, height: pitch.height) }
    }

    @Test func contractRoundTripAndHomography() throws {
        let pitch = SyntheticPitch()
        let c = pitch.contractCalibration()
        let taps = try #require(PitchTaps.from(c, battingHand: .right, width: pitch.width, height: pitch.height))
        let cal = try PitchCalibration.fit(taps, width: pitch.width, height: pitch.height)
        // The contract homography maps a normalised pixel to batter-frame metres (off side +x for a right-hander = left).
        let h = try #require(cal.camera.contractHomography(battingHand: .right))
        let p = pitch.project(-0.3, 20.12 - 6, 0)   // 0.3 m to the camera's left = off side for a right-hander
        let u = p.u / Double(pitch.width), v = p.v / Double(pitch.height)
        let w = h[6] * u + h[7] * v + h[8]
        #expect(abs((h[0] * u + h[1] * v + h[2]) / w - 0.3) < 0.02)
        #expect(abs((h[3] * u + h[4] * v + h[5]) / w - 6) < 0.05)
        #expect(PitchTaps.from(Calibration(method: .tap4Point, imagePoints: c.imagePoints, homography: c.homography),
                               battingHand: .right, width: 1, height: 1) == nil)
    }
}

// MARK: - Detector, tracker, bounce

@Suite("Ball engine: detection and tracking")
struct BallTrackingTests {
    func frame(_ t: Double, ball: (Double, Double, Double)?, w: Int = 120, h: Int = 80, background: UInt8 = 100) -> BallFrame {
        var src = SyntheticBallSource()
        src.background = background
        let reg = PixelRect(x0: 1000, y0: 500, x1: 1000 + w, y1: 500 + h)
        var value = [UInt8](repeating: background, count: w * h)
        if let (u, v, r) = ball { src.draw(&value, reg, u, v, r) }
        return BallFrame(time: t, region: reg, value: value, spread: [UInt8](repeating: 0, count: w * h))
    }

    @Test func findsAWhiteBallAndMeasuresItsSize() {
        let prev = frame(0, ball: (1030, 540, 6)), next = frame(0.02, ball: (1090, 540, 6))
        let cur = frame(0.01, ball: (1060.3, 540.6, 6))
        let dets = BallDetector.detect(prev: prev, cur: cur, next: next)
        #expect(dets.count == 1)
        let d = dets[0]
        #expect(abs(d.u - 1060.3) < 0.5 && abs(d.v - 540.6) < 0.5)
        #expect(abs(d.diameter - 12) < 2.5)
        #expect(d.contrast >= 40)
    }

    @Test func ignoresStillThingsDarkThingsAndLines() {
        let still = frame(0, ball: (1060, 540, 6))
        #expect(BallDetector.detect(prev: still, cur: still, next: still).isEmpty)
        // A long thin bright line (a crease, a bat edge) is rejected by shape.
        var cur = frame(0.01, ball: nil)
        for x in 1005..<1100 { for y in 540..<543 { cur.value[(y - 500) * 120 + (x - 1000)] = 240 } }
        #expect(BallDetector.detect(prev: frame(0, ball: nil), cur: cur, next: frame(0.02, ball: nil)).isEmpty)
        // A dim grey blob (not bright enough to be the ball) too.
        let dim = frame(0.01, ball: nil, background: 60)
        #expect(BallDetector.detect(prev: frame(0, ball: nil, background: 60), cur: dim, next: frame(0.02, ball: nil, background: 60)).isEmpty)
    }

    func det(_ u: Double, _ v: Double, _ d: Double) -> BallDetection { BallDetection(u: u, v: v, area: 20, diameter: d, contrast: 60) }

    @Test func theBallIsTheLongShrinkingTrack() {
        var dets: [[BallDetection]] = Array(repeating: [], count: 60)
        for i in 5..<45 { dets[i].append(det(200 + Double(i) * 6, 600 + Double(i) * 5, 14 - Double(i) * 0.2)) }   // the ball
        for i in 0..<60 { dets[i].append(det(900, 300 + Double(i) * 2, 6)) }                                       // a walker: no shrink
        for i in stride(from: 0, to: 60, by: 7) { dets[i].append(det(Double(i * 13 % 700), 1000, 8)) }             // noise
        let times = (0..<60).map { Double($0) / 240 }
        let ball = BallTracker.ball(dets, times: times)
        #expect(ball?.count == 40)
        #expect(ball?.first?.time == times[5])
        // Without the ball nothing qualifies: the walker doesn't shrink.
        let rest = dets.map { $0.filter { $0.u >= 850 || $0.v == 1000 } }
        #expect(BallTracker.ball(rest, times: times) == nil)
    }

    // Ported from ml/speed/test_speed.py (BounceTests).
    func pts(_ vs: [Double], t0: Double = 0) -> [BallTrackPoint] {
        vs.enumerated().map { BallTrackPoint(time: t0 + Double($0.offset) / 240, u: 500, v: $0.element, diameter: nil, contrast: 20) }
    }

    @Test func bounceFoundWhenTheBallClimbsBackUp() {
        let b = BallExtender.findBounce(added: pts([1100, 1105, 1110, 1114, 1117]), after: pts([1115, 1112, 1109], t0: 5.0 / 240))
        #expect(b?.v == 1117)
    }

    @Test func noBounceFromClutterOrTooFewPoints() {
        let added = pts([1100, 1105, 1110])
        #expect(BallExtender.findBounce(added: added, after: pts([1112, 1114, 1116], t0: 3.0 / 240)) == nil)
        #expect(BallExtender.findBounce(added: added, after: pts([1108], t0: 3.0 / 240)) == nil)
        #expect(BallExtender.findBounce(added: [], after: []) == nil)
    }

    // Ported from test_speed.py (DeliveryScanTests).
    @Test func bowlerStridesWithAQuietSceneMakeOneCandidate() {
        let times = stride(from: 0.0, to: 20, by: 1.0 / 30).map { $0 }
        var bands = times.map { _ in [Double](repeating: 0.01, count: 16) }
        var shift = [Double](repeating: 0, count: times.count)
        for (i, t) in times.enumerated() {
            if t > 10, t < 10.8 { for b in 12..<16 { bands[i][b] = 0.12 } }          // the bowler's last strides
            if t > 15, t < 16 { for b in 0..<16 { bands[i][b] = 0.12 } }             // everyone moving
            if t > 5, t < 6 { for b in 12..<16 { bands[i][b] = 0.12 }; shift[i] = 6 } // the camera moved
        }
        let c = BallDeliveryScan.find(times: times, shifts: shift, bands: bands)
        #expect(c.count == 1)
        #expect(abs((c.first?.start ?? 0) - 10) <= 0.6)
    }

    @Test func aBallThatNeverClimbsBackHasNoBounce() {
        let src = SyntheticBallSource()
        let reg = PixelRect(x0: 300, y0: 900, x1: 500, y1: 1300)
        func pos(_ i: Int) -> (Double, Double) { (400 + Double(i) * 0.8, 1000 + Double(i) * 4) }
        let track = (0..<12).map { i in BallTrackPoint(time: Double(i) / 240, u: pos(i).0, v: pos(i).1, diameter: 6, contrast: 50) }
        var ext = BallExtender(track: track)
        for i in 7..<45 {
            var value = [UInt8](repeating: 100, count: reg.width * reg.height)
            src.draw(&value, reg, pos(i).0, pos(i).1, 2.0)
            if !ext.feed(BallFrame(time: Double(i) / 240, region: reg, value: value, spread: [UInt8](repeating: 0, count: value.count))) { break }
        }
        let r = ext.result(track: track)
        #expect(r.bounce == nil)
        #expect(r.noBounce == .notSeen)
        #expect(BallExtender.bounceIndex(in: r.points) == nil)
    }

    @Test func aBounceInsideTheMainTrackIsFound() {
        let vs: [Double] = [400, 410, 419, 427, 434, 440, 445, 449, 452, 454, 455, 454.8, 453, 451, 449]
        let track = vs.enumerated().map { BallTrackPoint(time: Double($0.offset) / 240, u: 300, v: $0.element, diameter: 5, contrast: 60) }
        #expect(BallExtender.bounceIndex(in: track) == 10)
        #expect(BallExtender.bounceIndex(in: Array(track.prefix(12))) == nil)
    }

    @Test func extenderFollowsAFaintBallToItsBounce() {
        // Image path: down the picture, then back up after frame 30.
        let src = SyntheticBallSource()
        let reg = PixelRect(x0: 300, y0: 900, x1: 500, y1: 1300)
        func pos(_ i: Int) -> (Double, Double) {
            let v = i <= 30 ? 1000 + Double(i) * 6 - Double(i * i) * 0.05 : 1000 + 30 * 6 - 900 * 0.05 - Double(i - 30) * 2.5
            return (400 + Double(i) * 0.8, v)
        }
        var track: [BallTrackPoint] = []
        for i in 0..<12 { let p = pos(i); track.append(BallTrackPoint(time: Double(i) / 240, u: p.0, v: p.1, diameter: 6, contrast: 50)) }
        var ext = BallExtender(track: track)
        for i in 7..<70 {
            var value = [UInt8](repeating: 100, count: reg.width * reg.height)
            let p = pos(i)
            src.draw(&value, reg, p.0, p.1, 2.0)
            if !ext.feed(BallFrame(time: Double(i) / 240, region: reg, value: value, spread: [UInt8](repeating: 0, count: value.count))) { break }
        }
        let r = ext.result(track: track)
        let b = try? #require(r.bounce)
        #expect(b.map { abs($0.time - 30.0 / 240) < 1.5 / 240 } == true)
        #expect(r.noBounce == nil)
        #expect(r.extendedCount >= 15)
    }
}

// MARK: - Length and zones

@Suite("Ball engine: length")
struct BallLengthTests {
    @Test func zoneConfidenceIsLowNearAnEdgeAndCapped() throws {
        let pace = try contractZones().pace
        let middle = BallAnalysis.reading(metres: 5.5, sigma: 0.2, config: pace)   // GOOD is 4–7 m
        #expect(middle.zone == .good)
        #expect(middle.confidence == BallThresholds.unvalidatedLengthCap)   // capped until validated
        let edge = BallAnalysis.reading(metres: 7.02, sigma: 0.3, config: pace)
        #expect(edge.zone == .backOfLength)
        #expect(edge.confidence < 0.6)
        let loose = BallAnalysis.reading(metres: 5.5, sigma: 1.2, config: pace)
        #expect(loose.confidence < 0.3)
        // Spin zones are shorter: 5.5 m is back of a length for a spinner.
        #expect(BallAnalysis.reading(metres: 5.6, sigma: 0.2, config: try contractZones().spin).zone == .backOfLength)
    }

    /// Until the validation day (D5) no length may show "High" (single-value badge: 0.8 and up).
    @Test func unvalidatedLengthTopsOutAtMedium() {
        let highAtLeast = 0.8, mediumAtLeast = 0.6   // design/tokens.json → encoding.confidence
        #expect(BallThresholds.unvalidatedLengthCap < highAtLeast)
        #expect(BallThresholds.unvalidatedLengthCap >= mediumAtLeast)
        #expect(LengthStrip.confidenceCap == BallThresholds.unvalidatedLengthCap, "the strip mirrors the engine")
        // The tightest possible reading, with no zone to be unsure about, stops at the cap.
        let tightest = BallAnalysis.reading(metres: 6, sigma: 0, config: nil)
        #expect(tightest.confidence == BallThresholds.unvalidatedLengthCap)
        #expect(tightest.confidence < highAtLeast)
    }

    @Test func gateExplainsWhyLengthIsNotMeasured() {
        let cal = smallPitch.contractCalibration()
        func gate(_ c: AnalysisContext, fps: Double = 240) -> BallSession.Skipped? {
            if case .failure(let why) = BallAnalysis.gate(context: c, fps: fps, width: 270, height: 480) { return why }
            return nil
        }
        #expect(gate(ballContext(calibration: cal, camera: .sideOnOff)) == .notBehindBowler)
        #expect(gate(ballContext(calibration: cal), fps: 60) == .lowFPS(60))
        #expect(gate(ballContext(calibration: nil)) == .noCalibration)
        var bad = cal
        bad.extraImagePoints = [[0.9, 0.1], [0.1, 0.9]]
        #expect(gate(ballContext(calibration: bad)) == .calibrationFailed)
        #expect(gate(ballContext(calibration: cal)) == nil)
    }
}

// MARK: - End to end

@Suite("Ball engine: end to end on rendered video")
struct BallEndToEndTests {
    @Test func measuresTheLengthOfARenderedDelivery() async throws {
        var flight = SyntheticFlight()
        flight.lengthFromBatter = 7.5
        let src = SyntheticBallSource(pitch: smallPitch, flights: [flight], duration: 4.6)
        let session = try await BallAnalysis.run(url: URL(fileURLWithPath: "/dev/null"),
                                                 context: ballContext(calibration: smallPitch.contractCalibration(noise: 0.3), duration: 4.6),
                                                 source: src, zones: try contractZones(), thresholds: smallThresholds)
        #expect(session.skipped == nil)
        #expect(session.deliveries.count == 1)
        let d = try #require(session.deliveries.first)
        #expect(abs(d.ball.release - flight.releaseTime) < 0.1)
        let bounce = try #require(d.ball.bounce)
        #expect(abs(bounce.time - flight.bounceTime) <= 2.0 / 120)
        let l = try #require(d.length)
        #expect(abs(l.metres - 7.5) < 0.5)
        #expect(l.zone == .backOfLength)
        #expect(l.confidence > 0.3 && l.confidence <= BallThresholds.unvalidatedLengthCap)
        #expect(d.trackConfidence <= BallThresholds.unvalidatedLengthCap)
        // Speed from the same rendered video (120 fps, a 270 × 480 picture): the range holds the truth.
        let s = try #require(d.speed, "speed: \(String(describing: d.speedGap))")
        #expect(s.lowKph <= flight.speedKph && flight.speedKph <= s.highKph, "\(s.lowKph)–\(s.highKph)")
        #expect(s.confidence <= BallThresholds.unvalidatedSpeedCap)
    }

    @Test func combinedEngineAddsLengthToTheOnDeviceResult() async throws {
        let engine = OnDeviceAnalyticsEngine(
            poseSource: FakePoseSource(error: .detectorFailed("no pose model here")),
            ballSource: SyntheticBallSource(pitch: smallPitch, duration: 4.6), zones: try contractZones(),
            ballThresholds: smallThresholds, now: { poseDate })
        let job = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"),
                                          context: ballContext(calibration: smallPitch.contractCalibration(), duration: 4.6))
        for try await _ in engine.progress(of: job) {}
        let r = try await engine.result(of: job)
        #expect(r.engine.id == "ondevice-pose")
        #expect(r.engine.isSimulated == false)
        #expect(r.engine.capabilities.contains(.pitchLocation))
        #expect(r.analysisVersion == AnalysisResult.currentVersion)
        #expect(r.input.capture == nil)   // a phone clip with no capture info stays without one
        #expect(r.status == .insufficientData)
        #expect(r.deliveries.count == 1)
        let length = try #require(r.deliveries.first?.ball?.lengthM)
        #expect(length.source == .estimated)
        #expect(r.deliveries.first?.ball?.pitch == nil)   // line is not measured yet
        #expect(r.metrics?.contains { $0.id == "ball_length_m_median" && $0.sampleSize == 1 } == true)
    }
}

// MARK: - Combining pose and ball

@Suite("Ball engine: combined result")
struct OnDeviceCombineTests {
    static func ball(_ release: Double, length: Double?, gap: LengthGap? = nil, speed: Double? = nil,
                     speedGap: SpeedGap? = nil) -> BallDelivery {
        let pts = (0..<80).map { BallTrackPoint(time: release + Double($0) / 240, u: 300, v: 900 + Double($0), diameter: 10, contrast: 50) }
        let bounce = length == nil ? nil : pts[70]
        let reading = speed.map { v in
            SpeedReading(kph: v, lowKph: v - 8.5, highKph: v + 8.5, confidence: BallSpeed.confidence(halfWidthKph: 8.5),
                         verticalAccel: -8.4, budget: SpeedBudget(fit: 3, calibration: 7, ballType: 3.5, trackStart: 0.5, bounceFrame: 1.8),
                         frames: 70, rmsPx: 0.7)
        }
        return BallDelivery(
            ball: TrackedBall(points: pts, extendedCount: 20, bounce: bounce, noBounce: length == nil ? .notSeen : nil),
            length: length.map { BallAnalysis.reading(metres: $0, sigma: 0.35, config: try? contractZones().pace) },
            gap: length == nil ? (gap ?? .bounceNotFound) : nil, trackConfidence: BallThresholds.unvalidatedLengthCap,
            speed: reading, speedGap: reading != nil ? nil : (speedGap ?? (length == nil ? (gap == .ballOutOfFrame ? .ballOutOfFrame : .bounceNotFound) : .fitFailed)))
    }

    static func goldenResult() -> AnalysisResult {
        combined { pose in
            // Balls released 1.9 s into the first five pose deliveries, one more after the last (ball only).
            let starts = pose.deliveries.map(\.timing.start)
            return [ball(starts[0] + 1.9, length: 6.2, speed: 112.4), ball(starts[1] + 1.9, length: 8.4, speed: 96.1),
                    ball(starts[2] + 1.9, length: nil), ball(starts[3] + 1.9, length: 3.1, speedGap: .rangeTooWide(halfWidthKph: 18.2)),
                    ball(starts[4] + 1.9, length: nil, gap: .ballOutOfFrame),
                    ball((pose.deliveries.last?.timing.end ?? 60) + 2, length: 5.0, speed: 88.0)]
        }
    }

    /// The golden pose result combined with the balls `balls` makes from it.
    static func combined(_ balls: (AnalysisResult) -> [BallDelivery]) -> AnalysisResult {
        let pose = PoseGoldenFixtureTests.goldenResult()
        var context = AnalysisContext(sessionId: "ses_ondevice_pose_ball", mode: .nets, battingHand: .right,
                                      captureProfile: .tripodNets, cameraPosition: .behindBowler,
                                      bowlers: [Bowler(id: "bwl_1", name: "Net bowler", type: .pace)],
                                      calibration: SyntheticPitch().contractCalibration())
        context.video = VideoMetadata(durationSeconds: 80, width: 1080, height: 1920, fps: 240, fileSizeBytes: 1)
        var p = pose
        p.sessionId = context.sessionId
        p.input.durationSeconds = 80
        p.input.calibration = context.calibration
        let found = balls(pose)
        return OnDeviceAnalysis.combine(pose: p, ball: BallSession(deliveries: found, candidatesChecked: found.count + 2), context: context)
    }

    @Test func mergesBallsIntoPoseDeliveriesAndAddsBallOnlyOnes() {
        let r = Self.goldenResult()
        let pose = PoseGoldenFixtureTests.goldenResult()
        #expect(r.deliveries.count == pose.deliveries.count + 1)
        #expect(r.deliveries.filter { $0.ball?.lengthM != nil }.count == 4)
        #expect(r.deliveries.map(\.index) == Array(1...r.deliveries.count))
        #expect(r.deliveries.first?.movement != nil && r.deliveries.first?.ball?.lengthM?.value == 6.2)
        #expect(r.deliveries.last?.movement == nil && r.deliveries.last?.timing.release != nil)
        #expect(r.warnings.contains { $0.code == .bounceNotFound && $0.message.hasPrefix("Ball 3:") })
        #expect(r.warnings.contains { $0.code == .ballOutOfFrame && $0.message.hasPrefix("Ball 5:") })
        let share = r.metrics?.first { $0.id == "ball_length_measured_share" }
        #expect(share?.sampleSize == 6 && share?.value == 0.67)
        // Pose metric evidence still points at real deliveries.
        let ids = Set(r.deliveries.map(\.id))
        #expect(r.metrics?.allSatisfy { Set($0.evidenceDeliveryIds).isSubset(of: ids) } == true)
        for (a, b) in zip(r.deliveries, r.deliveries.dropFirst()) { #expect(a.timing.end <= b.timing.start) }
    }

    /// With lengths measured, the pose engine's "line and length … not measurable yet" would
    /// contradict the length strip under it: the warning says line and speed only.
    @Test func measuredLengthNarrowsTheBallWarningToLineAndSpeed() throws {
        let pose = PoseGoldenFixtureTests.goldenResult()
        #expect(pose.warnings.contains { $0.code == .ballNotDetected && $0.message.contains("line and length") })
        // Lengths but no speed: line and speed are still unmeasured.
        let r = Self.combined { pose in
            pose.deliveries.prefix(3).map { Self.ball($0.timing.start + 1.9, length: 7.0) }
        }
        #expect(r.deliveries.contains { $0.ball?.lengthM != nil })
        #expect(r.warnings.filter { $0.code == .ballNotDetected }.map(\.message) == [OnDeviceAnalysis.lineAndSpeedNotMeasured])
        // With speeds too (the golden result), only line is.
        #expect(Self.goldenResult().warnings.filter { $0.code == .ballNotDetected }.map(\.message) == [OnDeviceAnalysis.lineNotMeasured])
        #expect(!OnDeviceAnalysis.lineNotMeasured.lowercased().contains("speed is not") && OnDeviceAnalysis.lineNotMeasured.contains("Line is not measurable yet"))
        #expect(!r.warnings.contains { $0.message.contains("line and length") }, "no warning calls length unmeasurable")
        let narrowed = OnDeviceAnalysis.lineAndSpeedNotMeasured.lowercased()
        #expect(narrowed.contains("line and speed are not measurable yet"))
        #expect(!narrowed.contains("length are not") && !narrowed.contains("length is not"))
    }

    /// With no length measured (the ball pass ran but no bounce was usable, or no ball was found),
    /// the pose engine's full wording stays.
    @Test func noMeasuredLengthKeepsTheFullWording() throws {
        let full = try #require(PoseGoldenFixtureTests.goldenResult().warnings.first { $0.code == .ballNotDetected })
        #expect(full.message.contains("its line and length, and its speed are not measurable yet"))

        let r = Self.combined { pose in
            let starts = pose.deliveries.map(\.timing.start)
            return [Self.ball(starts[0] + 1.9, length: nil), Self.ball(starts[1] + 1.9, length: nil, gap: .ballOutOfFrame)]
        }
        #expect(r.deliveries.allSatisfy { $0.ball?.lengthM == nil })
        #expect(r.warnings.contains(full))
        #expect(!r.warnings.contains { $0.message == OnDeviceAnalysis.lineAndSpeedNotMeasured })
        // The strip still gives each tracked ball its own reason, not "Ball not found" for the video.
        let strip = try #require(LengthStrip.make(result: r, zones: try contractZones()))
        #expect(strip.sessionReason == nil)
        #expect(strip.reason(for: r.deliveries[0].id) == .bounceNotFound)
        #expect(strip.reason(for: r.deliveries[1].id) == .ballOutOfFrame)

        let none = Self.combined { _ in [] }
        #expect(none.warnings.contains(full))
        #expect(LengthStrip.make(result: none, zones: try contractZones())?.sessionReason == .ballNotFound)
    }

    @Test func skippedBallPassKeepsThePoseResultAndSaysWhy() {
        let pose = PoseGoldenFixtureTests.goldenResult()
        let ctx = ballContext(calibration: nil)
        let r = OnDeviceAnalysis.combine(pose: pose, ball: BallSession(skipped: .noCalibration), context: ctx)
        #expect(r.deliveries == pose.deliveries)
        #expect(!r.engine.capabilities.contains(.pitchLocation))
        #expect(r.warnings.contains { $0.code == .noCalibration && $0.affects == [.pitchLocation, .ballSpeed] })
        let side = OnDeviceAnalysis.combine(pose: pose, ball: BallSession(skipped: .notBehindBowler), context: ctx)
        #expect(side.warnings == pose.warnings)
    }

    // MARK: Speed (contract 1.3)

    @Test func speedsComeWithTheirRangeMethodAndCapability() throws {
        let r = Self.goldenResult()
        #expect(r.analysisVersion == AnalysisResult.currentVersion)
        #expect(r.engine.version == "0.3.0")
        #expect(r.engine.capabilities.contains(.ballSpeed), "BALL_SPEED once a speed is measured")
        let first = try #require(r.deliveries.first?.ball)
        #expect(first.speedKph?.value == 112.4 && first.speedKph?.source == .estimated)
        #expect(first.speedRangeKph == [103.9, 120.9])
        #expect(first.speedMethod == .bounceFit)
        #expect((first.speedKph?.confidence ?? 1) <= BallThresholds.unvalidatedSpeedCap)
        // Every speed has its range; none without a bounce time.
        for d in r.deliveries where d.ball?.speedKph != nil {
            #expect(d.ball?.speedRange != nil && d.timing.bounce != nil)
        }
        let gaps = r.warnings.filter { $0.code == .speedNotMeasurable }
        #expect(gaps.contains { $0.message.hasPrefix("Ball 3: ") && SpeedGapReason.from(warning: $0.message) == .bounceNotFound })
        #expect(gaps.contains { $0.message.hasPrefix("Ball 4: ") && SpeedGapReason.from(warning: $0.message) == .rangeTooWide })
        #expect(gaps.contains { $0.message.hasPrefix("Ball 5: ") && SpeedGapReason.from(warning: $0.message) == .ballOutOfFrame })
        #expect(gaps.allSatisfy { $0.affects == [.ballSpeed] })
        let median = try #require(r.metrics?.first { $0.id == "ball_speed_kph_median" })
        #expect(median.sampleSize == 3 && median.value == 96.1 && median.unit == "km/h")
        #expect(r.metrics?.first { $0.id == "ball_speed_measured_share" }?.value == 0.5)
        #expect(r.warnings.filter { $0.code == .ballNotDetected }.map(\.message) == [OnDeviceAnalysis.lineNotMeasured])
    }

    @Test func noSpeedMeansNoSpeedCapability() {
        let r = Self.combined { pose in [Self.ball(pose.deliveries[0].timing.start + 1.9, length: 6.0)] }
        #expect(r.deliveries.allSatisfy { $0.ball?.speedKph == nil })
        #expect(!r.engine.capabilities.contains(.ballSpeed))
        #expect(r.warnings.contains { $0.code == .speedNotMeasurable && $0.message.hasPrefix("Ball 1: ") })
        #expect(r.warnings.filter { $0.code == .ballNotDetected }.map(\.message) == [OnDeviceAnalysis.lineAndSpeedNotMeasured])
    }

    /// ML.md §5 found a length without a bounce time (d4 of the founder's clip): the pose window
    /// ended before the ball bounced. The window now stretches to the bounce.
    @Test func aBounceAfterThePoseWindowStretchesIt() throws {
        let r = Self.combined { pose in
            let d = pose.deliveries[0]
            // Released just before the window ends, so the bounce (70 frames later) falls after it.
            return [Self.ball(d.timing.end - 0.1, length: 6.0, speed: 101)]
        }
        let d = try #require(r.deliveries.first { $0.ball?.lengthM != nil })
        let bounce = try #require(d.timing.bounce)
        #expect(bounce <= d.timing.end)
        #expect(d.ball?.speedKph?.value == 101)
        for (a, b) in zip(r.deliveries, r.deliveries.dropFirst()) { #expect(a.timing.end <= b.timing.start) }
    }

    /// The founder's d4: the next pose "delivery" (a run-up, no ball) starts right where the ball's
    /// window ends. Its start moves back instead, so the ball keeps its bounce, length and speed.
    @Test func aStretchedWindowPushesBackABalllessNeighbour() throws {
        var pose = PoseGoldenFixtureTests.goldenResult()
        pose.deliveries[1].timing.start = pose.deliveries[0].timing.end
        var context = AnalysisContext(sessionId: "ses_stretch", mode: .nets, battingHand: .right, captureProfile: .tripodNets,
                                      cameraPosition: .behindBowler, bowlers: [Bowler(id: "bwl_1", type: .pace)],
                                      calibration: SyntheticPitch().contractCalibration())
        context.video = VideoMetadata(durationSeconds: 80, width: 1080, height: 1920, fps: 240, fileSizeBytes: 1)
        pose.input.durationSeconds = 80
        let b = Self.ball(pose.deliveries[0].timing.end - 0.1, length: 6.0, speed: 99)
        let r = OnDeviceAnalysis.combine(pose: pose, ball: BallSession(deliveries: [b], candidatesChecked: 1), context: context)
        let d = try #require(r.deliveries.first)
        #expect(d.timing.bounce != nil && d.ball?.lengthM?.value == 6.0 && d.ball?.speedKph?.value == 99)
        for (a, c) in zip(r.deliveries, r.deliveries.dropFirst()) { #expect(a.timing.end <= c.timing.start && c.timing.start < c.timing.end) }

        // A ball-less pose "delivery" wholly inside the ball's flight is dropped.
        var inside = pose
        inside.deliveries[1].timing.start = pose.deliveries[0].timing.end
        inside.deliveries[1].timing.end = pose.deliveries[0].timing.end + 0.1
        let r2 = OnDeviceAnalysis.combine(pose: inside, ball: BallSession(deliveries: [b], candidatesChecked: 1), context: context)
        #expect(r2.deliveries.count == pose.deliveries.count - 1)
        #expect(r2.deliveries.first?.ball?.speedKph?.value == 99 && r2.deliveries.first?.timing.bounce != nil)
    }

    @Test func theSpeedSummaryReadsTheEngineResult() throws {
        let r = Self.goldenResult()
        let s = try #require(SpeedSummary.make(result: r))
        #expect(s.measuredCount == 3)
        #expect(s.fastest?.kph == 112.4 && s.fastest?.index == 1)
        #expect(s.median?.kph == 96.1 && s.median?.sampleSize == 3)
        #expect(s.median.map { $0.lowKph < 96.1 && 96.1 < $0.highKph } == true)
        #expect(s.sessionReason == nil)
        #expect(s.reason(for: r.deliveries[2].id) == .bounceNotFound)
        #expect(s.reason(for: r.deliveries[3].id) == .rangeTooWide)
        #expect(s.reason(for: r.deliveries[4].id) == .ballOutOfFrame)
        #expect(s.readings.allSatisfy { $0.confidence <= SpeedSummary.confidenceCap && $0.lowKph < $0.kph && $0.kph < $0.highKph })
        // Pose-only deliveries (no ball tracked) say so.
        #expect(s.unmeasured.contains { $0.reason == .ballNotFound })
    }

    @Test func skippedBallPassGivesTheSpeedSummaryItsReason() throws {
        let pose = PoseGoldenFixtureTests.goldenResult()
        let r = OnDeviceAnalysis.combine(pose: pose, ball: BallSession(skipped: .noCalibration), context: ballContext(calibration: nil))
        var behind = r
        behind.input.cameraPosition = .behindBowler
        #expect(SpeedSummary.make(result: behind)?.sessionReason == .noCalibration)
        var side = r
        side.input.cameraPosition = .sideOnOff
        #expect(SpeedSummary.make(result: side) == nil, "side-on pose sessions don't get a speed section")
    }

    /// Regenerate after an intended change: `CR_WRITE_BALL_FIXTURE=1 swift test --filter combinedGoldenFixture`.
    @Test func combinedGoldenFixture() throws {
        let url = contractDir.appendingPathComponent("fixtures/session-ondevice-pose-ball.json")
        let encoder = AnalysisResult.makeEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Self.goldenResult())
        if ProcessInfo.processInfo.environment["CR_WRITE_BALL_FIXTURE"] == "1" {
            try (data + Data("\n".utf8)).write(to: url)
        }
        let onDisk = try AnalysisResult.decode(from: Data(contentsOf: url))
        #expect(onDisk == Self.goldenResult())
    }
}
