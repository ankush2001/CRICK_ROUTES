import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

func poseContext(hand: BattingHand = .right, camera: CameraPosition = .sideOnOff, profile: CaptureProfile = .tripodNets,
                 bowlers: [Bowler] = [Bowler(id: "b1", type: .pace)], calibration: Calibration? = nil) -> AnalysisContext {
    AnalysisContext(sessionId: "ses_pose", mode: .nets, battingHand: hand, captureProfile: profile,
                    cameraPosition: camera, bowlers: bowlers, calibration: calibration)
}

let poseDate = Date(timeIntervalSince1970: 1_790_000_000)

func analyse(_ seq: PoseSequence, _ context: AnalysisContext = poseContext()) -> AnalysisResult {
    PoseAnalysis.result(for: seq, context: context, createdAt: poseDate)
}

@Suite("Pose engine: delivery segmentation")
struct PoseSegmentationTests {
    @Test func findsEachStanceThenShot() throws {
        let batter = SyntheticBatter()
        let seq = batter.sequence(Array(repeating: .forwardPress, count: 5))
        let series = PoseSeriesBuilder.build(seq)
        let windows = PoseSegmentation.deliveries(series, duration: seq.durationSeconds)
        #expect(windows.count == 5)
        for (w, onset) in zip(windows, batter.onsets(count: 5)) {
            #expect(abs(w.onset - onset) <= 0.2, "onset \(w.onset) vs \(onset)")
            #expect(w.start < w.onset && w.onset < w.shotMoment && w.shotMoment <= w.responseEnd && w.responseEnd <= w.end)
            #expect(w.confidence > 0 && w.confidence <= PoseThresholds.standard.unvalidatedConfidenceCap)
        }
        // Playback ranges never overlap and stay inside the video.
        for (a, b) in zip(windows, windows.dropFirst()) { #expect(a.end <= b.start) }
        #expect(windows.last!.end <= seq.durationSeconds)
    }

    @Test func aStillBatterHasNoDeliveries() {
        let seq = SyntheticBatter().sequence([])   // lead-in and tail only: standing still throughout
        let r = analyse(seq)
        #expect(r.status == .failed)
        #expect(r.failure?.code == .noDeliveriesDetected)
        #expect(r.deliveries.isEmpty)
    }

    @Test func aKeeperInFrameIsIgnored() {
        var batter = SyntheticBatter()
        batter.keeperX = 0.85
        let r = analyse(batter.sequence(Array(repeating: .forwardPress, count: 4)))
        #expect(r.deliveries.count == 4)
        #expect(r.deliveries.allSatisfy { $0.movement?.initial?.value == .forward })
    }

    @Test func activityIsUnknownWithoutLegs() {
        var seq = SyntheticBatter().sequence([.forwardPress])
        for i in seq.frames.indices {
            for p in seq.frames[i].people.indices {
                for j in [PoseJoint.leftKnee, .rightKnee] { seq.frames[i].people[p].joints[j] = nil }
            }
        }
        let series = PoseSeriesBuilder.build(seq)
        #expect(series.legLength == nil)
        #expect(PoseSegmentation.activity(series).allSatisfy { $0 == nil })
    }
}

@Suite("Pose engine: metrics from synthetic poses")
struct PoseMetricsTests {
    @Test func forwardPress() throws {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 3)))
        #expect(r.deliveries.count == 3)
        for d in r.deliveries {
            let move = try #require(d.movement?.initial)
            #expect(move.value == .forward)
            #expect(move.source == .estimated)
            #expect(move.confidence >= 0.5 && move.confidence <= 0.8)
            let stride = try #require(d.movement?.frontFootStrideLegLengths)
            #expect(abs(stride.value - 0.33) < 0.06, "stride \(stride.value)")
            // No calibration, so no stride in metres.
            #expect(d.movement?.frontFootStrideM == nil)
        }
    }

    @Test func backFootMovement() throws {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .backFoot, count: 3)))
        #expect(r.deliveries.count == 3)
        for d in r.deliveries {
            #expect(d.movement?.initial?.value == .back)
            #expect(d.movement?.frontFootStrideLegLengths == nil)   // stride is for forward movement only
        }
    }

    @Test func whichFootMovesFirstDecides() throws {
        // Both feet move in the same frame: an answer, but a less confident one.
        let r = analyse(SyntheticBatter().sequence([SyntheticBatter.Response(front: 0.3, back: -0.3, backDelay: 0)]))
        let tie = try #require(r.deliveries.first?.movement?.initial)
        let clear = try #require(analyse(SyntheticBatter().sequence([.forwardPress])).deliveries.first?.movement?.initial)
        #expect(tie.confidence < clear.confidence)
        // The front foot goes first and the back foot follows: forward.
        let late = analyse(SyntheticBatter().sequence([SyntheticBatter.Response(front: 0.3, back: -0.3, backDelay: 0.25)]))
        #expect(late.deliveries.first?.movement?.initial?.value == .forward)
    }

    @Test func stillFeetMeanNoMovement() throws {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .stillFeet, count: 2)))
        #expect(r.deliveries.count == 2)
        #expect(r.deliveries.allSatisfy { $0.movement?.initial?.value == InitialMovement.none })
    }

    @Test func leftHanderAndLegSideCameraMirrorTheDirection() {
        var lhbOff = SyntheticBatter()
        lhbOff.bowlerSign = -1   // a left-hander filmed from the off side faces the other way
        let a = analyse(lhbOff.sequence([.forwardPress, .backFoot]), poseContext(hand: .left, camera: .sideOnOff))
        #expect(a.deliveries.map { $0.movement?.initial?.value } == [.forward, .back])

        var rhbLeg = SyntheticBatter()
        rhbLeg.bowlerSign = -1
        let b = analyse(rhbLeg.sequence([.forwardPress, .backFoot]), poseContext(hand: .right, camera: .sideOnLeg))
        #expect(b.deliveries.map { $0.movement?.initial?.value } == [.forward, .back])
    }

    @Test func behindTheBatterForwardAndBackAreNotMeasurable() {
        let r = analyse(SyntheticBatter().sequence([.forwardPress, .backFoot]), poseContext(camera: .behindBatter))
        #expect(r.deliveries.count == 2)
        for d in r.deliveries {
            #expect(d.movement?.initial == nil)
            #expect(d.movement?.frontFootStrideLegLengths == nil)
            #expect(d.movement?.headStability != nil)   // still measurable
        }
    }

    @Test func unknownCameraGuessesDirectionWithLowerConfidence() throws {
        let seq = SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 3))
        let known = analyse(seq)
        let guessed = analyse(seq, poseContext(camera: .unknown))
        let k = try #require(known.deliveries.first?.movement?.initial)
        let g = try #require(guessed.deliveries.first?.movement?.initial)
        #expect(g.value == .forward)
        #expect(g.confidence < k.confidence)
    }

    @Test func stableHeadScoresHigh() throws {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 2)))
        for d in r.deliveries {
            let head = try #require(d.movement?.headStability)
            #expect(head.value >= 0.8, "head \(head.value)")
            #expect(head.source == .estimated)
        }
    }

    @Test func movingHeadScoresLow() throws {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: SyntheticBatter.Response(front: 0.3, headSway: 0.4), count: 2)))
        for d in r.deliveries {
            let head = try #require(d.movement?.headStability)
            #expect(head.value <= 0.35, "head \(head.value)")
        }
    }

    @Test func balanceFallsWhenTheBodyIsOutsideTheFeet() throws {
        let balanced = analyse(SyntheticBatter().sequence([.forwardPress]))
        let falling = analyse(SyntheticBatter().sequence([SyntheticBatter.Response(front: 0.1, lean: 0.6)]))
        let b = try #require(balanced.deliveries.first?.movement?.balanceAtContact)
        let f = try #require(falling.deliveries.first?.movement?.balanceAtContact)
        #expect(b.value >= 0.9)
        #expect(f.value < b.value - 0.3, "falling \(f.value) vs balanced \(b.value)")
    }

    @Test func strideInMetresNeedsACalibration() throws {
        // A homography that maps normalised image x to metres along the pitch: 1 unit = 10 m.
        let cal = Calibration(method: .tap4Point, imagePoints: [[0.5, 0.9], [0.5, 0.1], [0.4, 0.9], [0.6, 0.9]],
                              homography: [10, 0, 0, 0, 10, 0, 0, 0, 1])
        let r = analyse(SyntheticBatter().sequence([.forwardPress]), poseContext(calibration: cal))
        let metres = try #require(r.deliveries.first?.movement?.frontFootStrideM)
        // 0.35 × 0.30 image units ÷ aspect along x, × 10 m per unit ≈ 0.59 m.
        #expect(abs(metres.value - 0.59) < 0.08, "metres \(metres.value)")
        #expect(metres.confidence < (r.deliveries.first?.movement?.frontFootStrideLegLengths?.confidence ?? 0))
    }
}

@Suite("Pose engine: honesty when the input is poor")
struct PoseHonestyTests {
    @Test func noPersonDetected() {
        let r = analyse(SyntheticBatter.empty(seconds: 60))
        #expect(r.status == .failed)
        #expect(r.failure?.code == .noBatterDetected)
        #expect(r.deliveries.isEmpty)
        #expect(r.metrics == nil)
        #expect(r.overallConfidence == 0)
        #expect(r.engine.isSimulated == false)
    }

    @Test func jointsBelowTheDetectorThresholdAreMissing() {
        var batter = SyntheticBatter()
        batter.jointConfidence = 0.25   // below minJointConfidence: treated as not seen
        let r = analyse(batter.sequence(Array(repeating: .forwardPress, count: 3)))
        #expect(r.status == .failed)
        #expect(r.failure?.code == .noBatterDetected)
    }

    @Test func lowConfidenceJointsGiveNoConfidentNumbers() {
        var batter = SyntheticBatter()
        batter.jointConfidence = 0.35   // seen, but only just
        let r = analyse(batter.sequence(Array(repeating: .forwardPress, count: 3)))
        // The deliveries are still found, but every measurement falls below the reporting
        // floor, so it is left out ("not measurable") rather than shown with a shaky number.
        #expect(r.deliveries.count == 3)
        #expect(r.deliveries.allSatisfy { $0.movement == nil })
        #expect(r.metrics == nil)
        for d in r.deliveries {
            let confidences = [d.movement?.initial?.confidence, d.movement?.headStability?.confidence,
                               d.movement?.balanceAtContact?.confidence, d.movement?.frontFootStrideLegLengths?.confidence].compactMap { $0 }
            #expect(confidences.allSatisfy { $0 >= PoseThresholds.standard.minReportConfidence && $0 < 0.5 })
            #expect(d.overallConfidence < 0.5)
        }
        let good = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 3)))
        #expect(r.overallConfidence < good.overallConfidence)
    }

    @Test func handheldLowersConfidenceAndSaysWhy() throws {
        let seq = SyntheticBatter().sequence([.forwardPress])
        let tripod = try #require(analyse(seq).deliveries.first?.movement?.headStability?.confidence)
        let handheldResult = analyse(seq, poseContext(profile: .handheld))
        let handheld = try #require(handheldResult.deliveries.first?.movement?.headStability?.confidence)
        #expect(handheld < tripod)
        #expect(handheldResult.warnings.contains { $0.code == .cameraMoving })
    }

    @Test func confidenceNeverExceedsTheUnvalidatedCap() {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 13)))
        let cap = PoseThresholds.standard.unvalidatedConfidenceCap
        #expect(r.overallConfidence <= cap)
        for d in r.deliveries {
            #expect(d.overallConfidence <= cap)
            for c in [d.movement?.initial?.confidence, d.movement?.headStability?.confidence, d.movement?.balanceAtContact?.confidence].compactMap({ $0 }) {
                #expect(c <= cap)
            }
        }
    }
}

@Suite("Pose engine: contract output")
struct PoseContractTests {
    @Test func declaresOnlyPoseCapabilitiesAndNothingSimulated() throws {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 12)))
        #expect(r.analysisVersion == AnalysisResult.currentVersion)
        #expect(r.engine.id == "ondevice-pose")
        #expect(r.engine.isSimulated == false)
        #expect(Set(r.engine.capabilities) == [.pose, .deliverySegmentation])
        #expect(!r.warnings.contains { $0.code == .simulatedData })
        let notMeasurable = try #require(r.warnings.first { $0.code == .ballNotDetected })
        #expect(Set(notMeasurable.affects ?? []) == [.pitchLocation, .ballSpeed])
        for d in r.deliveries {
            #expect(d.ball == nil && d.contact == nil && d.shot == nil && d.outcome == nil)
            #expect(d.timing.release == nil && d.timing.contact == nil && d.timing.bounce == nil)
            #expect(d.movement?.headOverBall == nil)
            #expect(d.bowlerId == "b1")
            #expect(d.reviewState == .unreviewed)
        }
    }

    @Test func statusFollowsTheNumberOfDeliveries() {
        #expect(analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 12))).status == .partiallyAnalyzed)
        let few = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 3)))
        #expect(few.status == .insufficientData)
        #expect(few.warnings.contains { $0.code == .insufficientDeliveries })
    }

    @Test func sessionMetricsCarrySampleSizeAndConfidence() throws {
        let r = analyse(SyntheticBatter().sequence([.forwardPress, .forwardPress, .backFoot, .stillFeet]))
        let metrics = try #require(r.metrics)
        let share = try #require(metrics.first { $0.id == "pose_forward_first_movement_share" })
        #expect(share.sampleSize == 4)
        #expect(share.value == 0.5)
        #expect(share.evidenceDeliveryIds.count == 4)
        let stride = try #require(metrics.first { $0.id == "pose_front_foot_stride_leg_lengths" })
        #expect(stride.sampleSize == 2)
        for m in metrics { #expect(m.confidence > 0 && m.confidence <= 0.8) }
    }

    @Test func manyBowlersLeaveBowlerUnknown() {
        let r = analyse(SyntheticBatter().sequence([.forwardPress]),
                        poseContext(bowlers: [Bowler(id: "b1", type: .pace), Bowler(id: "b2", type: .spin)]))
        #expect(r.deliveries.first?.bowlerId == nil)
    }

    @Test func roundTripsThroughTheContract() throws {
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 3)))
        let data = try AnalysisResult.makeEncoder().encode(r)
        #expect(try AnalysisResult.decode(from: data) == r)
    }

    @Test func domainMetricsTreatBallMetricsAsNotMeasurable() throws {
        // The app's skill metrics read these deliveries unchanged: movement metrics count them,
        // anything that needs where the ball pitched finds nothing to count.
        let r = analyse(SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 12)))
        #expect(r.deliveries.allSatisfy { $0.ball?.pitch == nil })
        #expect(r.deliveries.filter { $0.movement?.headStability != nil }.count == 12)
    }
}

@Suite("Pose engine: signal helpers")
struct PoseSignalTests {
    @Test func fillsShortGapsOnly() {
        let a = PoseVector(x: 0, y: 0), b = PoseVector(x: 3, y: 3)
        let filled = PoseSignal.fillGaps([a, nil, nil, b], maxGap: 2)
        #expect(filled[1] == PoseVector(x: 1, y: 1))
        #expect(filled[2] == PoseVector(x: 2, y: 2))
        #expect(PoseSignal.fillGaps([a, nil, nil, nil, b], maxGap: 2)[2] == nil)
        #expect(PoseSignal.fillGaps([nil, a], maxGap: 2)[0] == nil)   // never extrapolates
    }

    @Test func smoothingRemovesASingleFrameSpike() {
        let s: [PoseVector?] = [0, 0, 0, 5, 0, 0, 0].map { PoseVector(x: $0, y: 0) }
        let out = PoseSignal.smooth(s)
        #expect(out.compactMap { $0?.x }.max()! < 0.01)
        #expect(PoseSignal.smooth([PoseVector(x: 1, y: 1), nil, PoseVector(x: 1, y: 1)])[1] == nil)
    }
}
