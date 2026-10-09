import Foundation
import Testing
import UIKit
import SwiftUI
@testable import CrickRoutes
import CRContract
import CRDomain
import CREngines

/// Live mode in the app (docs/LIVE_SPEED.md): calibration before and during recording, the
/// phone-moved guard with a fake motion source, the heat policy, the voice, the live log, and the
/// flow handing the segments and ball type to the full analysis.
@Suite("Live mode (app)")
struct LiveModeAppTests {
    final class FakeSpeaker: LiveSpeaking {
        var said: [String] = []
        var announced: [String] = []
        func say(_ text: String) { said.append(text) }
        func announce(_ text: String) { announced.append(text) }
    }

    /// Standing up on a tripod, looking slightly down: the drawn pitch's camera.
    static let still = (0.0, -cos(0.035), -sin(0.035))

    func model(_ sb: TestSandbox, motion: FakeMotionSource, speaker: FakeSpeaker = FakeSpeaker()) -> LiveModeModel {
        let m = LiveModeModel(setup: SessionSetup(battingHand: .right, cameraPosition: .behindBowler, ballType: .leather),
                              zones: nil, motion: motion, speaker: speaker, defaults: sb.defaults)
        m.start()
        return m
    }

    /// The drawn pitch's six taps, as the calibration screen would return them.
    func calibrate(_ m: LiveModeModel) -> Bool {
        _ = m.calibrationModel(snapshot: UIImage(), width: Int(CalibrationDebug.demoSize.width), height: Int(CalibrationDebug.demoSize.height))
        return m.finishCalibration(.calibrated(PitchTapSequence(points: CalibrationDebug.demoTaps),
                                               width: Int(CalibrationDebug.demoSize.width), height: Int(CalibrationDebug.demoSize.height)))
    }

    func hold(_ motion: FakeMotionSource, tiltDegrees: Double = 0, from: Double, seconds: Double) {
        let a = 0.035 + tiltDegrees * .pi / 180
        var t = from
        while t < from + seconds { motion.send(gravity: (0, -cos(a), -sin(a)), rotation: 0, at: t); t += 0.05 }
    }

    @Test func calibratingBeforeRecordingSaysDontMoveAndRaiseThePhone() throws {
        try withSandbox { sb in
            let motion = FakeMotionSource()
            let m = model(sb, motion: motion)
            #expect(m.guidance == LiveCopy.calibrateFirst && !m.isCalibrated)
            hold(motion, from: 0, seconds: 0.5)
            #expect(m.orientation == .right, "standing up: portrait")
            #expect(calibrate(m))
            #expect(m.isCalibrated && m.segments.count == 1 && m.segments[0].start == 0)
            // The drawn pitch's camera is 1.45 m up: under 1.8 m, so the player is asked to go higher.
            let c = try #require(m.calibration)
            #expect(abs(c.heightM - 1.45) < 0.1)
            #expect(m.guidance == LiveCopy.raiseThePhone(heightM: c.heightM))
            #expect(m.guidance?.contains("Raise the phone") == true)
            // A skip changes nothing.
            #expect(!m.finishCalibration(.skipped) && m.isCalibrated)
        }
    }

    @Test func aMovedPhonePausesLiveResultsAndStartsAnUncalibratedStretch() throws {
        try withSandbox { sb in
            let motion = FakeMotionSource()
            let m = model(sb, motion: motion)
            hold(motion, from: 0, seconds: 0.5)
            #expect(calibrate(m))
            var now = 0.0
            m.recordingTime = { now }
            _ = m.recordingStarted(fps: 240, format: "1080p · 240 fps", clock: { 0 })
            hold(motion, from: 0.5, seconds: 2)
            #expect(!m.phoneMoved)
            // Knocked: 1° of tilt that stays.
            now = 30
            hold(motion, tiltDegrees: 1, from: 2.5, seconds: 1.5)
            #expect(m.phoneMoved && !m.isCalibrated)
            #expect(m.guidance == LiveCopy.moved)
            #expect(m.segments.map(\.start) == [0, 30] && m.segments[1].calibration == nil)
            // Recalibrated during the recording: a third segment, live results back on.
            now = 42
            #expect(calibrate(m))
            #expect(m.segments.map(\.start) == [0, 30, 42] && m.segments[2].calibration != nil)
            #expect(!m.phoneMoved)
            let out = m.recordingStopped(videoURL: URL(fileURLWithPath: "/tmp/x.mov"), framesRecorded: 100, framesDropped: 1)
            #expect(out.log.segments.count == 3 && out.log.cameraHeightsM.count == 3 && out.log.cameraHeightsM[1] == nil)
            #expect(out.calibration != nil && out.log.ballType == .leather && out.log.framesDroppedByCamera == 1)
        }
    }

    @Test func eachBallIsShownSpokenWhenAskedAndKept() throws {
        try withSandbox { sb in
            let speaker = FakeSpeaker()
            let m = model(sb, motion: FakeMotionSource(), speaker: speaker)
            #expect(!m.voiceOn, "the voice is off by default")
            let ball = LiveBallResult(number: 1, release: 5, bounce: 5.4, speedKph: 101, speedLowKph: 93, speedHighKph: 109, publishedAt: 5.5)
            m.handle(.ball(ball))
            #expect(m.latest == ball && speaker.said.isEmpty)
            m.voiceOn = true
            #expect(sb.defaults.bool(forKey: LiveModeModel.voiceKey), "remembered")
            let second = LiveBallResult(number: 2, release: 30, speedGap: .bounceNotFound, publishedAt: 31)
            m.handle(.ball(second))
            #expect(speaker.said == ["Ball 2, no speed"])
            m.handle(.skipped(LiveSkip(time: 50, reason: .fellBehind)))
            #expect(m.notice?.contains("measured after recording") == true)
            #expect(m.summary.balls.count == 2)
        }
    }

    @Test func heatTurnsLiveAnalysisDownAndIsLogged() throws {
        try withSandbox { sb in
            let m = model(sb, motion: FakeMotionSource())
            #expect(m.heatChip == nil && m.analysisMode == .everyBall)
            m.updateThermal(.serious)
            #expect(m.analysisMode == .everyOtherBall && m.heatChip?.text == "Phone warm" && !m.animates)
            m.updateThermal(.critical)
            #expect(m.analysisMode == .off && m.heatChip?.detail?.contains("Recording continues") == true)
            _ = m.recordingStarted(fps: 240, format: nil, clock: { 0 })
            m.updateThermal(.fair)
            let out = m.recordingStopped(videoURL: URL(fileURLWithPath: "/tmp/x.mov"), framesRecorded: 1, framesDropped: 0)
            #expect(out.log.hottest == .fair, "the log keeps the hottest it got while recording")
            #expect(LiveThermalLevel(ProcessInfo.ThermalState.critical) == .critical)
        }
    }

    @Test func theLiveLogIsKeptWithTheSessionAndDeletedWithIt() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            let live = LiveResultStore(folder: store.liveFolder)
            var log = LiveSessionLog(recordedAt: Date(timeIntervalSince1970: 1_790_000_000), fps: 240, ballType: .tennis)
            log.results = [LiveBallResult(number: 1, release: 1, speedKph: 99, speedLowKph: 90, speedHighKph: 108, publishedAt: 2)]
            try live.save(log, sessionId: "ses_live")
            #expect(live.load(sessionId: "ses_live") == log)
            store.delete("ses_live")
            #expect(live.load(sessionId: "ses_live") == nil)
        }
    }

    @Test func theFlowHandsTheSegmentsAndBallTypeToTheFullAnalysis() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env) }
            flow.chooseGoal(.speed)
            flow.setup.ballType = .tennis
            let cal = PitchTapSequence(points: CalibrationDebug.demoTaps)
                .contractCalibration(battingHand: .right, fitted: nil)
            var log = LiveSessionLog(recordedAt: .now, fps: 240)
            log.segments = [CalibrationSegment(start: 0, calibration: cal, gravity: [0, 0.99, 0.1]),
                            CalibrationSegment(start: 40, calibration: nil)]
            flow.adoptLive(LiveSessionOutcome(videoURL: URL(fileURLWithPath: "/tmp/x.mov"), log: log,
                                              calibration: .calibrated(PitchTapSequence(points: CalibrationDebug.demoTaps), width: 1080, height: 1920)))
            let ctx = flow.analysisContext(video: VideoMetadata(durationSeconds: 60, width: 1080, height: 1920, fps: 240, fileSizeBytes: 1))
            #expect(ctx.ballType == .tennis)
            #expect(ctx.calibrationSegments.count == 2 && ctx.calibrationSegments[1].calibration == nil)
            #expect(ctx.calibration?.method == .tapStumpsBothEnds)
        }
    }

    @Test func theOverlayTurnsWithThePhone() {
        #expect(OrientedOverlay<EmptyView>.degrees(.right) == 0)
        #expect(OrientedOverlay<EmptyView>.degrees(.up) == 90 && OrientedOverlay<EmptyView>.degrees(.down) == -90)
        #expect(LiveRecorder.cgOrientation(.right) == .right)
        #expect(LiveCopy.fps(120) == nil && LiveCopy.fps(60)?.contains("120 fps") == true)
    }
}
