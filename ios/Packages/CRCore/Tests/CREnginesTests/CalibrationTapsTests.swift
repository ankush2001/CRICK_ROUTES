import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

private let fixturesDir: URL = {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/fixtures").path) {
        dir = dir.deletingLastPathComponent()
    }
    return dir.appendingPathComponent("contract/fixtures")
}()

/// The six taps of a synthetic camera, normalised, in the order the calibration screen asks for them.
func tapSequence(_ pitch: SyntheticPitch = SyntheticPitch(), noise: Double = 0, seed: UInt64 = 7) -> PitchTapSequence {
    let t = pitch.taps(noise: noise, seed: seed, stumpTops: false)
    let w = Double(pitch.width), h = Double(pitch.height)
    var seq = PitchTapSequence()
    for p in [t.bowlerStumpsBase, t.bowlerCreaseLeft, t.bowlerCreaseRight, t.batterStumpsBase, t.batterCreaseLeft, t.batterCreaseRight] {
        seq.add(ImagePoint(p.u / w, p.v / h))
    }
    return seq
}

@Suite("Calibration taps: order, contract and check")
struct CalibrationTapsTests {
    @Test func tapsGoInTheEnginesOrderNearEndFirst() {
        var seq = PitchTapSequence()
        #expect(seq.next == .nearStumps)
        #expect(PitchTapTarget.allCases.map(\.number) == [1, 2, 3, 4, 5, 6])
        #expect(PitchTapTarget.allCases.filter(\.isFarEnd) == [.farStumps, .farCreaseLeft, .farCreaseRight])
        for (i, target) in PitchTapTarget.allCases.enumerated() {
            #expect(seq.add(ImagePoint(0.1 * Double(i), 0.9 - 0.1 * Double(i))) == target)
        }
        #expect(seq.isComplete && seq.next == nil)
        #expect(seq.add(ImagePoint(0.5, 0.5)) == nil)           // a seventh tap is ignored
        #expect(seq.points.count == 6)

        seq.undo()
        #expect(seq.next == .farCreaseRight)
        seq.move(.nearStumps, to: ImagePoint(1.4, -0.2))          // clamped into the frame
        #expect(seq.point(.nearStumps) == ImagePoint(1, 0))
        seq.move(.farCreaseRight, to: ImagePoint(0.3, 0.3))       // not tapped yet: ignored
        #expect(seq.point(.farCreaseRight) == nil)
        seq.reset()
        #expect(seq.points.isEmpty && seq.next == .nearStumps)
        seq.undo()
        #expect(seq.points.isEmpty)
    }

    @Test func contractCalibrationReadsBackAsTheSameTaps() throws {
        let pitch = SyntheticPitch()
        let seq = tapSequence(pitch)
        let px = try #require(seq.pitchTaps(width: pitch.width, height: pitch.height))
        for hand in [BattingHand.right, .left, .unknown] {
            let cal = try #require(seq.contractCalibration(battingHand: hand, fitted: nil))
            #expect(cal.method == .tapStumpsBothEnds)
            #expect(cal.imagePoints.count == 4 && cal.extraImagePoints?.count == 2)
            #expect(cal.homography.count == 9)
            let back = try #require(PitchTaps.from(cal, battingHand: hand, width: pitch.width, height: pitch.height))
            #expect(back == px)
        }
        // A right-hander's off side is on the left from behind the bowler, a left-hander's on the right.
        let right = try #require(seq.contractCalibration(battingHand: .right, fitted: nil))
        let left = try #require(seq.contractCalibration(battingHand: .left, fitted: nil))
        #expect(right.imagePoints[2] == [seq.points[4].u, seq.points[4].v])
        #expect(left.imagePoints[2] == [seq.points[5].u, seq.points[5].v])
        #expect(PitchTapSequence(points: Array(seq.points.prefix(5))).contractCalibration(battingHand: .right, fitted: nil) == nil)
    }

    @Test func goodTapsPassTheEnginesFitAndCarryItsHomography() throws {
        let pitch = SyntheticPitch()
        let check = try #require(PitchTapCheck.check(tapSequence(pitch, noise: 0.8), width: pitch.width, height: pitch.height))
        #expect(check.isUsable)
        #expect(check.problem == nil && check.looseTaps.isEmpty)
        let cal = try #require(check.calibration)
        #expect(cal.rmsErrorPx < 2)
        #expect(abs(cal.camera.heightM - 1.45) < 0.1)
        let contract = try #require(tapSequence(pitch).contractCalibration(battingHand: .right, fitted: cal))
        #expect(contract.homography == cal.camera.contractHomography(battingHand: .right))
        // The engine's own gate accepts what the screen accepted.
        let ctx = ballContext(calibration: contract, pitch: pitch)
        if case .failure(let why) = BallAnalysis.gate(context: ctx, fps: 240, width: pitch.width, height: pitch.height) {
            Issue.record("gate refused: \(why)")
        }
        #expect(PitchTapCheck.check(PitchTapSequence(points: Array(tapSequence(pitch).points.prefix(5))), width: 1080, height: 1920) == nil)
    }

    @Test func orderMistakesAreNamed() throws {
        let pitch = SyntheticPitch()
        var near = tapSequence(pitch)
        near.swapCreaseEnds(farEnd: false)
        #expect(PitchTapCheck.check(near, width: pitch.width, height: pitch.height)?.problem == .creaseEndsSwapped(farEnd: false))
        near.swapCreaseEnds(farEnd: false)   // the offered fix puts them back
        #expect(PitchTapCheck.check(near, width: pitch.width, height: pitch.height)?.isUsable == true)

        var far = tapSequence(pitch)
        far.swapCreaseEnds(farEnd: true)
        #expect(PitchTapCheck.check(far, width: pitch.width, height: pitch.height)?.problem == .creaseEndsSwapped(farEnd: true))

        // Far end tapped first: the "far" stumps sit lower in the picture than the "near" ones.
        let s = tapSequence(pitch).points
        let ends = PitchTapSequence(points: [s[3], s[5], s[4], s[0], s[2], s[1]])
        #expect(PitchTapCheck.check(ends, width: pitch.width, height: pitch.height)?.problem == .endsSwapped)
    }

    @Test(arguments: PitchTapTarget.allCases)
    func oneMisplacedTapIsSingledOut(_ target: PitchTapTarget) throws {
        let pitch = SyntheticPitch()
        for (du, dv) in [(12.0, -28.0), (30.0, 0.0), (0.0, 30.0)] {
            var seq = tapSequence(pitch, noise: 0.5)
            let p = try #require(seq.point(target))
            // About 30 px off in a 1080 × 1920 frame: e.g. the top of the stump instead of its base.
            seq.move(target, to: ImagePoint(p.u + du / 1080, p.v + dv / 1920))
            let check = try #require(PitchTapCheck.check(seq, width: pitch.width, height: pitch.height))
            if target.isFarEnd {
                // At the far end the fit fails, and names the tap.
                #expect(check.problem == .suspectTaps([target]))
            } else {
                // At the near end a slip can hide inside an acceptable fit: it's flagged, never misnamed.
                let named = check.looseTaps + { if case .suspectTaps(let t) = check.problem { t } else { [] } }()
                #expect(named.contains(target), "\(target) moved \(du), \(dv): \(named)")
                #expect(named.count <= 2)
            }
        }
    }

    @Test func nonsenseTapsAreAPoorFitNotABlock() throws {
        let seq = PitchTapSequence(points: [ImagePoint(0.5, 0.9), ImagePoint(0.2, 0.7), ImagePoint(0.9, 0.85),
                                            ImagePoint(0.5, 0.3), ImagePoint(0.1, 0.35), ImagePoint(0.52, 0.31)])
        let check = try #require(PitchTapCheck.check(seq, width: 1080, height: 1920))
        #expect(check.calibration == nil)
        #expect(check.problem != nil)
    }
}

@Suite("Calibration taps: live overlay")
struct PitchOverlayTests {
    func px(_ p: ImagePoint, _ pitch: SyntheticPitch) -> ImagePoint { ImagePoint(p.u * Double(pitch.width), p.v * Double(pitch.height)) }

    @Test func beforeFourTapsOnlyTheNearCreaseIsDrawn() {
        let seq = tapSequence()
        #expect(PitchOverlay.make(PitchTapSequence(points: Array(seq.points.prefix(2)))).segments.isEmpty)
        let three = PitchOverlay.make(PitchTapSequence(points: Array(seq.points.prefix(3))))
        #expect(three.segments == [PitchOverlay.Segment(from: seq.points[1], to: seq.points[2], kind: .crease)])
        #expect(three.expected.isEmpty)
    }

    @Test func fourTapsProjectThePitchLikeTheEnginesCamera() throws {
        let pitch = SyntheticPitch()
        let four = PitchTapSequence(points: Array(tapSequence(pitch).points.prefix(4)))
        let overlay = PitchOverlay.make(four)
        #expect(overlay.segments.count == PitchOverlay.lines.count)
        // Exact taps: the homography through four of them is the camera's ground plane.
        for (x, y) in [(0.0, 10.0), (1.525, 20.42), (-1.32, 18.9), (0.7, 4.0)] {
            let mine = try #require(PitchOverlay.project(four, x: x, y: y))
            let truth = pitch.project(x, y, 0)
            #expect(abs(px(mine, pitch).u - truth.u) < 0.01 && abs(px(mine, pitch).v - truth.v) < 0.01)
        }
        // And it shows where the two taps still to come should land.
        let expected = try #require(overlay.expected[.farCreaseLeft])
        let truth = pitch.project(-PitchDimensions.returnCreaseHalfWidthM, PitchDimensions.stumpsToStumpsM - PitchDimensions.creaseToStumpsM, 0)
        #expect(abs(px(expected, pitch).u - truth.u) < 0.01 && abs(px(expected, pitch).v - truth.v) < 0.01)
        #expect(overlay.expected[.farCreaseRight] != nil && overlay.expected[.farStumps] == nil)
    }

    @Test func aFittedCalibrationDrawsWithItsCamera() throws {
        let pitch = SyntheticPitch()
        let seq = tapSequence(pitch, noise: 1)
        let cal = try #require(PitchTapCheck.check(seq, width: pitch.width, height: pitch.height)?.calibration)
        let overlay = PitchOverlay.make(seq, fitted: cal)
        #expect(overlay.expected.isEmpty)
        for seg in overlay.segments {
            for p in [seg.from, seg.to] { #expect(p.u > -0.5 && p.u < 1.5 && p.v > 0 && p.v < 1) }
        }
        for (x, y) in [(0.0, 0.0), (0.0, 20.12), (1.32, 1.22), (-1.525, 12.0)] {
            let mine = try #require(PitchOverlay.project(seq, x: x, y: y, fitted: cal))
            let engine = cal.camera.project(Vec3(x, y, 0)).point
            #expect(abs(px(mine, pitch).u - engine.u) < 1e-6 && abs(px(mine, pitch).v - engine.v) < 1e-6)
            let truth = pitch.project(x, y, 0)
            #expect(abs(engine.u - truth.u) < 3 && abs(engine.v - truth.v) < 3)
        }
    }
}

@Suite("Length strip")
struct LengthStripTests {
    @Test func zonesGroupsAndReasonsFromTheCombinedResult() throws {
        let result = OnDeviceCombineTests.goldenResult()
        let strip = try #require(LengthStrip.make(result: result, zones: try contractZones()))
        #expect(strip.sessionReason == nil)
        #expect(strip.markers.map(\.metres) == [6.2, 8.4, 3.1, 5.0])
        #expect(strip.markers.map(\.zone) == [.good, .backOfLength, .full, .good])
        #expect(strip.markers.allSatisfy { $0.confidence <= LengthStrip.confidenceCap })
        #expect(strip.zoneCounts.map(\.zone) == [.yorker, .full, .good, .backOfLength, .short])
        #expect(strip.zoneCounts.map(\.count) == [0, 1, 2, 1, 0])
        #expect(strip.zoneCounts.map(\.count).reduce(0, +) == strip.measuredCount)
        #expect(strip.median?.sampleSize == 4)
        #expect(strip.median?.metres == 5.6)
        #expect(strip.median?.level == .low)   // 4 balls: never more than low
        // Ball 3: no bounce; ball 5: out of the picture; pose-only deliveries: no ball found.
        let reasons = Dictionary(uniqueKeysWithValues: strip.unmeasured.map { ($0.index, $0.reason) })
        #expect(reasons[3] == .bounceNotFound)
        #expect(reasons[5] == .ballOutOfFrame)
        #expect(strip.unmeasured.filter { $0.index > 5 }.allSatisfy { $0.reason == .ballNotFound })
        #expect(strip.markers.count + strip.unmeasured.count == strip.deliveryCount)
        #expect(strip.unmeasuredByReason.first?.reason == .bounceNotFound)
        #expect(strip.reason(for: strip.markers[0].deliveryId) == nil)
    }

    @Test func theBundledFixtureMatches() throws {
        let data = try Data(contentsOf: fixturesDir.appendingPathComponent("session-ondevice-pose-ball.json"))
        let strip = try #require(LengthStrip.make(result: try AnalysisResult.decode(from: data), zones: try contractZones()))
        #expect(strip.measuredCount == 4)
        #expect(strip.reason(for: "d003") == .bounceNotFound)
        #expect(strip.reason(for: "d005") == .ballOutOfFrame)
    }

    @Test func ballNumbersComeFromTheEnginesWording() {
        #expect(LengthStrip.ballNumbers(in: OnDeviceAnalysis.ballList([3]) + ": no bounce") == [3])
        #expect(LengthStrip.ballNumbers(in: OnDeviceAnalysis.ballList([2, 4, 15]) + ": out") == [2, 4, 15])
        #expect(LengthStrip.ballNumbers(in: OnDeviceAnalysis.ballList([7, 8]) + ": x") == [7, 8])
        #expect(LengthStrip.ballNumbers(in: "The taps at the two ends didn't fit the pitch, so length wasn't measured.") == [])
        #expect(LengthStrip.ballNumbers(in: "To measure where each ball pitched: tap 2 ends") == [])
    }

    @Test func confidenceIsCappedAndALineNeverUsesTheStrip() throws {
        var result = OnDeviceCombineTests.goldenResult()
        let i = try #require(result.deliveries.firstIndex { $0.ball?.lengthM != nil })
        result.deliveries[i].ball?.lengthM?.confidence = 0.97
        let strip = try #require(LengthStrip.make(result: result, zones: try contractZones()))
        #expect(strip.marker(for: result.deliveries[i].id)?.confidence == LengthStrip.confidenceCap)

        // Once any ball has a line, the full pitch map draws it instead.
        result.deliveries[i].ball?.pitch = Measured(PitchPoint(x: 0.1, y: 6), confidence: 0.7, source: .estimated)
        #expect(LengthStrip.make(result: result, zones: try contractZones()) == nil)
    }

    @Test func simulatedAndSideOnResultsHaveNoStrip() throws {
        var pose = PoseGoldenFixtureTests.goldenResult()
        #expect(LengthStrip.make(result: pose, zones: try contractZones()) == nil)   // side-on pose only
        pose.engine.isSimulated = true
        pose.input.cameraPosition = .behindBowler
        pose.warnings.append(AnalysisWarning(code: .noCalibration, message: "x"))
        #expect(LengthStrip.make(result: pose, zones: try contractZones()) == nil)
    }

    @Test func skippingCalibrationMeansNoCalibrationForTheWholeVideo() throws {
        // What the app sends after "Skip calibration": behind the bowler, no calibration.
        let ctx = ballContext(calibration: nil)
        guard case .failure(let why) = BallAnalysis.gate(context: ctx, fps: 240, width: 270, height: 480) else {
            Issue.record("the gate ran without a calibration"); return
        }
        #expect(why == .noCalibration)
        var pose = PoseGoldenFixtureTests.goldenResult()
        pose.input.cameraPosition = .behindBowler
        let result = OnDeviceAnalysis.combine(pose: pose, ball: BallSession(skipped: why), context: ctx)
        #expect(result.warnings.contains { $0.code == .noCalibration })
        let strip = try #require(LengthStrip.make(result: result, zones: try contractZones()))
        #expect(strip.sessionReason == .noCalibration)
        #expect(strip.markers.isEmpty && strip.unmeasured.isEmpty && strip.median == nil)
        #expect(strip.reason(for: result.deliveries[0].id) == .noCalibration)

        // A calibration that failed reads differently from one that was skipped.
        let failed = OnDeviceAnalysis.combine(pose: pose, ball: BallSession(skipped: .calibrationFailed), context: ctx)
        #expect(LengthStrip.make(result: failed, zones: try contractZones())?.sessionReason == .calibrationFailed)
    }
}

@Suite("Calibration taps: end to end on rendered video")
struct CalibrationGoldenTests {
    /// Taps as the screen collects them (normalised, a little human noise) → contract calibration →
    /// the on-device engine on a rendered delivery → the length strip shows the ball's length.
    @Test func tappedCalibrationGivesALengthOnTheStrip() async throws {
        let seq = tapSequence(smallPitch, noise: 0.3)
        let check = try #require(PitchTapCheck.check(seq, width: smallPitch.width, height: smallPitch.height))
        #expect(check.isUsable)
        let calibration = try #require(seq.contractCalibration(battingHand: .right, fitted: check.calibration))

        var flight = SyntheticFlight()
        flight.lengthFromBatter = 7.5
        let engine = OnDeviceAnalyticsEngine(
            poseSource: FakePoseSource(error: .detectorFailed("no pose model here")),
            ballSource: SyntheticBallSource(pitch: smallPitch, flights: [flight], duration: 4.6), zones: try contractZones(),
            ballThresholds: smallThresholds, now: { poseDate })
        let job = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"),
                                          context: ballContext(calibration: calibration, duration: 4.6))
        for try await _ in engine.progress(of: job) {}
        let result = try await engine.result(of: job)
        #expect(result.input.calibration?.method == .tapStumpsBothEnds)

        let strip = try #require(LengthStrip.make(result: result, zones: try contractZones()))
        let marker = try #require(strip.markers.first)
        #expect(strip.markers.count == 1)
        #expect(abs(marker.metres - 7.5) < 0.5)
        #expect(marker.zone == .backOfLength)
        #expect(marker.confidence > 0.3 && marker.confidence <= 0.8)
        #expect(strip.median?.sampleSize == 1)
        #expect(result.deliveries.allSatisfy { $0.ball?.pitch == nil })   // no line, ever
    }
}
