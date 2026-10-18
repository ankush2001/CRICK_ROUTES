import Foundation
import Testing
import CRContract
import CRDomain
@testable import CREngines

/// A real-time synthetic source written as a conformed slow-motion file: the same frames, with
/// file times `factor` × longer (what DJI's 8× slow motion is expected to do; founder test T1).
private struct ConformedFile: BallFrameSource {
    var realTime: SyntheticBallSource
    var factor: Double

    func info(of url: URL) async throws -> BallVideoInfo {
        var i = try await realTime.info(of: url)
        i.fps /= factor
        i.durationSeconds *= factor
        return i
    }

    func scanFrames(in url: URL, every: Int, width: Int, progress: @escaping @Sendable (Double) -> Void,
                    _ body: (ScanFrame) throws -> Void) async throws {
        try await realTime.scanFrames(in: url, every: every, width: width, progress: progress) { f in
            var f = f
            f.time *= factor
            try body(f)
        }
    }

    func frames(in url: URL, start: Double, duration: Double, region: PixelRect,
                _ body: (BallFrame) throws -> Bool) async throws {
        try await realTime.frames(in: url, start: start / factor, duration: duration / factor, region: region) { f in
            var f = f
            f.time *= factor
            return try body(f)
        }
    }
}

/// Records what the pose engine was asked for.
private final class SampleRateSpy: PoseSource, @unchecked Sendable {
    var askedRate: Double?
    let sequence: PoseSequence
    init(_ sequence: PoseSequence) { self.sequence = sequence }
    func poses(in url: URL, sampleRate: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> PoseSequence {
        askedRate = sampleRate
        return sequence
    }
}

@Suite("Camera Link: conformed slow motion in the engines")
struct CaptureTimingTests {
    private let capture8x = CaptureInfo(source: .importedFile, cameraModel: "Osmo Nano", recordedFps: 240, fileFps: 30, lensMode: .standard)

    @Test func ballSourceIsPresentedInRealTime() async throws {
        let file = ConformedFile(realTime: SyntheticBallSource(pitch: smallPitch, fps: 240, duration: 4), factor: 8)
        let real = SlowMotionBallFrameSource(base: file, factor: 8)
        let info = try await real.info(of: URL(fileURLWithPath: "/dev/null"))
        #expect(abs(info.fps - 240) < 1e-9)
        #expect(abs(info.durationSeconds - 4) < 1e-9)
        var times: [Double] = []
        try await real.frames(in: URL(fileURLWithPath: "/dev/null"), start: 1, duration: 0.02,
                              region: PixelRect(x0: 0, y0: 0, x1: 4, y1: 4)) { times.append($0.time); return true }
        // 1.000 ..< 1.020 s at 240 fps: frames 240…244.
        #expect(times.count == 5)
        #expect(abs(times[0] - 1) < 1e-9)
    }

    @Test func fourTimesFileFindsTheBallAtTheRightRealTime() async throws {
        // 120 fps recorded, written as a 30 fps file (4×): the rate the existing ball tests are tuned on.
        var flight = SyntheticFlight()
        flight.lengthFromBatter = 7.5
        let realTime = SyntheticBallSource(pitch: smallPitch, flights: [flight], fps: 120, duration: 4.6)
        let file = ConformedFile(realTime: realTime, factor: 4)
        var context = ballContext(calibration: smallPitch.contractCalibration(noise: 0.3), fps: 120, duration: 4.6 * 4)
        context.capture = CaptureInfo(source: .importedFile, cameraModel: "Osmo Nano", recordedFps: 120, fileFps: 30, lensMode: .standard)
        #expect(context.slowMotionFactor == 4)

        let session = try await BallAnalysis.run(url: URL(fileURLWithPath: "/dev/null"), context: context.inRealTime(),
                                                 source: SlowMotionBallFrameSource(base: file, factor: 4),
                                                 zones: try contractZones(), thresholds: smallThresholds)
        #expect(session.skipped == nil)
        let d = try #require(session.deliveries.first)
        #expect(abs(d.ball.release - flight.releaseTime) < 0.1)           // real seconds
        let bounce = try #require(d.ball.bounce)
        #expect(abs(bounce.time - flight.bounceTime) <= 2.0 / 120)

        // Read naively at the file's 30 fps, the pitch map can't run at all.
        var naive = context
        naive.capture = nil
        naive.video?.fps = 30
        let skipped = try await BallAnalysis.run(url: URL(fileURLWithPath: "/dev/null"), context: naive, source: file,
                                                 zones: nil, thresholds: smallThresholds)
        #expect(skipped.skipped == .lowFPS(30))
    }

    @Test func poseSourceSamplesTheFileMoreSparselyAndRescalesTimes() async throws {
        let seq = PoseSequence(frames: [PoseFrame(time: 8, people: []), PoseFrame(time: 16, people: [])],
                               sampleRate: 15.0 / 8, videoFPS: 30, width: 1920, height: 1080, durationSeconds: 80)
        let spy = SampleRateSpy(seq)
        let out = try await SlowMotionPoseSource(base: spy, factor: 8).poses(in: URL(fileURLWithPath: "/dev/null"), sampleRate: 15) { _ in }
        #expect(spy.askedRate == 15.0 / 8)
        #expect(out.frames.map(\.time) == [1, 2])
        #expect(out.videoFPS == 240)
        #expect(out.sampleRate == 15)
        #expect(out.durationSeconds == 10)
    }

    @Test func timingsGoBackToFileSeconds() {
        var r = AnalysisResult(analysisVersion: AnalysisResult.currentVersion,
                               engine: EngineInfo(id: "x", version: "1", isSimulated: false, capabilities: [.pose]),
                               sessionId: "s", createdAt: Date(timeIntervalSince1970: 0), status: .completed,
                               input: VideoInput(captureProfile: .highFPS, cameraPosition: .behindBowler, fps: 240, width: 1920,
                                                 height: 1080, durationSeconds: 10, battingHand: .right),
                               context: SessionContext(mode: .nets, bowlers: []), overallConfidence: 0.5,
                               deliveries: [Delivery(id: "d001", index: 1,
                                                     timing: Delivery.Timing(start: 1, release: 1.5, bounce: 1.9, contact: 2.0001, end: 2.5),
                                                     overallConfidence: 0.5)],
                               warnings: [])
        #expect(r.timingsInFileSeconds(factor: 1) == r)
        r = r.timingsInFileSeconds(factor: 8)
        #expect(r.input.durationSeconds == 80)
        let t = r.deliveries[0].timing
        #expect([t.start, t.release, t.bounce, t.contact, t.end] == [8, 12, 15.2, 16.001, 20])
    }

    @Test func contextInRealTime() {
        var c = ballContext(calibration: nil, fps: 240, duration: 80)
        #expect(c.inRealTime() == c)   // no capture: unchanged
        c.capture = capture8x
        #expect(c.inRealTime().video?.durationSeconds == 10)
        #expect(c.inRealTime().video?.fps == 240)
    }

    @Test func wideLensIsNeverMeasured() {
        var c = ballContext(calibration: smallPitch.contractCalibration(noise: 0), fps: 240)
        c.capture = CaptureInfo(source: .importedFile, cameraModel: "Osmo Nano", lensMode: .wide)
        guard case .failure(let why) = BallAnalysis.gate(context: c, fps: 240, width: smallPitch.width, height: smallPitch.height) else {
            Issue.record("a wide lens must not be measured"); return
        }
        #expect(why == .lensNotCorrected)
        let w = OnDeviceAnalysis.skippedWarning(why, .standard)
        #expect(w?.code == .lensNotCorrected)
        #expect(w?.affects == [.pitchLocation, .ballSpeed])   // no length means no bounce-fit speed either
        // Standard (Dewarp) and unknown lenses still run.
        c.capture?.lensMode = .standard
        if case .failure(let other) = BallAnalysis.gate(context: c, fps: 240, width: smallPitch.width, height: smallPitch.height) {
            #expect(other != .lensNotCorrected)
        }
    }

    @Test func onDeviceEngineReportsFileSecondsAndTheCapture() async throws {
        // No batter in the pose sequence and no ball pass (side-on): the result still carries the capture.
        let seq = PoseSequence(frames: [], sampleRate: 15.0 / 8, videoFPS: 30, width: 1920, height: 1080, durationSeconds: 80)
        let spy = SampleRateSpy(seq)
        let engine = OnDeviceAnalyticsEngine(poseSource: spy, ballSource: SyntheticBallSource())
        let context = AnalysisContext(sessionId: "ses_nano", mode: .nets, battingHand: .right, captureProfile: .highFPS,
                                      cameraPosition: .sideOnOff, bowlers: [],
                                      video: VideoMetadata(durationSeconds: 80, width: 1920, height: 1080, fps: 240, fileSizeBytes: 1),
                                      capture: capture8x)
        let job = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: context)
        for try await _ in engine.progress(of: job) {}
        let r = try await engine.result(of: job)
        #expect(spy.askedRate == 15.0 / 8)
        #expect(r.analysisVersion == AnalysisResult.currentVersion)
        #expect(r.input.capture == capture8x)
        #expect(r.input.fps == 240)
        #expect(r.input.durationSeconds == 80)   // file seconds, as the player needs
    }
}
