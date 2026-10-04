import Foundation
import Testing
import UIKit
import CRContract
import CRDomain
import CRDesign
import CREngines
@testable import CrickRoutes

@Suite("Calibration screen and length strip")
struct CalibrationTests {
    func model(taps: [ImagePoint] = []) -> CalibrationModel {
        CalibrationModel(width: 1080, height: 1920, duration: 4, taps: PitchTapSequence(points: taps),
                         frameSource: { _ in UIImage() })
    }

    @Test func tapsFillTheEnginesOrderAndUndoAndResetWork() {
        let m = model()
        #expect(m.frameTime == 1)                     // an early frame, past the first moments
        #expect(CalibrationModel.earlyFrameTime(duration: 1) == 0.5)
        for (i, p) in CalibrationDebug.demoTaps.enumerated() {
            #expect(m.next?.rawValue == i)
            #expect(m.tap(at: p)?.rawValue == i)
            #expect(m.selected?.rawValue == i)
            #expect(m.check == nil || i == 5)          // checked only once all six are in
        }
        #expect(m.isComplete && m.isUsable)
        #expect(m.overlay.segments.count > 6)
        #expect(m.tap(at: ImagePoint(0.5, 0.5)) == nil)
        m.undo()
        #expect(m.next == .farCreaseRight && m.check == nil && !m.isUsable)
        #expect(m.selected == .farCreaseLeft)
        m.reset()
        #expect(m.taps.points.isEmpty && m.selected == nil && m.overlay.segments.isEmpty)
    }

    @Test func nudgingMovesTheSelectedPointOnePixel() throws {
        let m = model(taps: CalibrationDebug.demoTaps)
        m.selected = .farStumps
        let before = try #require(m.taps.point(.farStumps))
        m.nudge(dx: 1, dy: -1)
        let after = try #require(m.taps.point(.farStumps))
        #expect(abs((after.u - before.u) * 1080 - 1) < 1e-9)
        #expect(abs((after.v - before.v) * 1920 + 1) < 1e-9)
    }

    @Test func aWrongTapIsNamedAndSelectedAndSkippingIsAlwaysThere() throws {
        var taps = CalibrationDebug.demoTaps
        taps[4] = ImagePoint(taps[4].u + 0.03, taps[4].v - 0.02)   // far crease, left end: way off
        let m = model(taps: Array(taps.prefix(5)))
        m.tap(at: taps[5])
        #expect(!m.isUsable && m.outcome == nil)
        #expect(m.check?.problem == .suspectTaps([.farCreaseLeft]))
        #expect(m.selected == .farCreaseLeft)         // the nudge buttons point at it
        let verdict = try #require(CalibrationCopy.verdict(m.check))
        #expect(verdict.hasPrefix("Point 5 (far crease, left end) doesn't line up"))
        #expect(m.failedChecks == 1)
        // Fixing the tap makes it usable again.
        m.move(.farCreaseLeft, to: CalibrationDebug.demoTaps[4])
        m.finishMove()
        #expect(m.isUsable)
    }

    @Test func theOutcomeBecomesTheContractCalibration() throws {
        let m = model(taps: CalibrationDebug.demoTaps)
        let outcome = try #require(m.outcome)
        let cal = try #require(outcome.contractCalibration(battingHand: .right))
        #expect(cal.method == .tapStumpsBothEnds)
        #expect(cal.imagePoints[0] == [CalibrationDebug.demoTaps[3].u, CalibrationDebug.demoTaps[3].v])   // batting stumps = far
        #expect(cal.imagePoints[1] == [CalibrationDebug.demoTaps[0].u, CalibrationDebug.demoTaps[0].v])   // bowling stumps = near
        #expect(cal.homography.count == 9 && cal.homography != [1, 0, 0, 0, 1, 0, 0, 0, 1])
        #expect(CalibrationOutcome.skipped.contractCalibration(battingHand: .right) == nil)
    }

    @Test func theFlowSendsTheCalibrationOnlyForThePitchMapGoal() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env) }
            let video = VideoMetadata(durationSeconds: 30, width: 1080, height: 1920, fps: 240, fileSizeBytes: 1)
            flow.chooseGoal(.batting)
            #expect(!flow.needsCalibration)
            flow.chooseGoal(.pitchMap)
            #expect(flow.needsCalibration)
            // Not calibrated yet, or skipped: no calibration, so the engine reports NO_CALIBRATION.
            #expect(flow.analysisContext(video: video).calibration == nil)
            #expect(flow.analysisContext(video: video).cameraPosition == .behindBowler)
            #expect(flow.makeCalibrationModel() == nil)   // no video picked yet
        }
    }

    @Test func everyReasonHasPlainWordsAndAFix() {
        for r in LengthGapReason.allCases {
            #expect(!CalibrationCopy.reason(r).isEmpty)
            #expect(CalibrationCopy.fix(r).count > 20)
        }
        #expect(CalibrationCopy.reason(.bounceNotFound) == "Bounce not found")
        #expect(CalibrationCopy.reason(.ballOutOfFrame) == "Ball left the picture")
        #expect(CalibrationCopy.reason(.noCalibration) == "Camera not calibrated")
        #expect(CalibrationCopy.balls([3]) == "Ball 3")
        #expect(CalibrationCopy.balls([6, 7, 9]) == "Balls 6, 7 and 9")
        let all = LengthGapReason.allCases.map { CalibrationCopy.reason($0) + CalibrationCopy.fix($0) }
            + [CalibrationCopy.intro, CalibrationCopy.needsSight, CalibrationCopy.validation, CalibrationCopy.lineNotMeasured,
               CameraSetup.calibrationNext]
        for text in all {
            for banned in ["precise", "100%", "upload", "guarantee"] { #expect(!text.lowercased().contains(banned), "\(banned): \(text)") }
        }
        #expect(CalibrationCopy.validation.contains("validation day"))
        #expect(!CameraSetup.calibrationNext.contains("coming"))
    }

    @Test func everyProblemNamesWhatToDo() {
        #expect(CalibrationCopy.problem(.creaseEndsSwapped(farEnd: false)).hasPrefix("Points 2 and 3 look swapped"))
        #expect(CalibrationCopy.problem(.creaseEndsSwapped(farEnd: true)).hasPrefix("Points 5 and 6 look swapped"))
        #expect(CalibrationCopy.problem(.endsSwapped).contains("point 4"))
        #expect(CalibrationCopy.problem(.suspectTaps([.nearStumps, .nearCreaseLeft])).hasPrefix("Point 1 or point 2"))
        #expect(CalibrationCopy.problem(.poorFit).contains("skip calibration"))
    }

    @Test func lengthOnlyResultsGetTheStripAndOthersDont() throws {
        let zones = try Contract.zones(), patterns = try Contract.patterns()
        let lengthOnly = AnalysisModel(result: try Contract.result("session-ondevice-pose-ball"), zones: zones, patterns: patterns)
        #expect(!lengthOnly.hasPitchData)
        let strip = try #require(lengthOnly.lengthStrip)
        #expect(strip.measuredCount == 4)
        #expect(strip.reason(for: "d003") == .bounceNotFound)

        let simulated = AnalysisModel(result: try Contract.result(), zones: zones, patterns: patterns)
        #expect(simulated.hasPitchData && simulated.lengthStrip == nil)
        let poseOnly = AnalysisModel(result: try Contract.result("session-ondevice-pose"), zones: zones, patterns: patterns)
        #expect(poseOnly.lengthStrip == nil)            // side-on: still "Pitch map unavailable"
    }

    /// Until the validation day (D5) no length badge may say "High", even for a result saved with
    /// the old 0.8 cap or higher.
    @Test func unvalidatedLengthBadgesTopOutAtMedium() throws {
        #expect(ConfidenceBadge.Level(value: LengthStrip.confidenceCap) == .medium)
        #expect(ConfidenceBadge.Level(value: BallThresholds.unvalidatedLengthCap) == .medium)
        var result = try Contract.result("session-ondevice-pose-ball")
        for i in result.deliveries.indices where result.deliveries[i].ball?.lengthM != nil {
            result.deliveries[i].ball?.lengthM?.confidence = 0.8   // as saved before this cap
        }
        let strip = try #require(AnalysisModel(result: result, zones: try Contract.zones(), patterns: try Contract.patterns()).lengthStrip)
        #expect(!strip.markers.isEmpty)
        #expect(strip.markers.allSatisfy { ConfidenceBadge.Level(value: $0.confidence) == .medium })
        #expect(strip.median.map { $0.level != .high } ?? true)
    }
}
