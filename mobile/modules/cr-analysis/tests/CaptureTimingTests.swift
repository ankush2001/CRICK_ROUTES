import Testing
import Foundation
import CREngines
@testable import CrAnalysisPipeline

private struct Frames: BallFrameSource {
    func info(of url: URL) async throws -> BallVideoInfo { BallVideoInfo(width: 1920, height: 1080, fps: 30, durationSeconds: 8) }
    func scanFrames(in url: URL, every: Int, width: Int, progress: @escaping @Sendable (Double) -> Void, _ body: (ScanFrame) throws -> Void) async throws {
        for time in [0.0, 0.031, 0.069, 0.12] { try body(ScanFrame(time: time, width: 1, height: 1, luma: [100])) }
    }
    func frames(in url: URL, start: Double, duration: Double, region: PixelRect, _ body: (BallFrame) throws -> Bool) async throws {
        _ = try body(BallFrame(time: start + duration / 2, region: PixelRect(x0:0,y0:0,x1:1,y1:1), value:[100], spread:[0]))
    }
}
private struct Poses: PoseSource {
    func poses(in url: URL, sampleRate: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> PoseSequence {
        PoseSequence(frames: [PoseFrame(time: 4, people: [])], sampleRate: sampleRate, videoFPS: 30, width: 1080, height: 1920, durationSeconds: 8)
    }
}
struct CaptureTimingTests {
    let url = URL(fileURLWithPath: "/tmp/test-video.mov")
    @Test func testRealTimeMetadataUsesCaptureRate() async throws {
        let m = try await BridgeSlowMotionBallSource(base: Frames(), factor: 8).info(of: url)
        #expect(m.fps == 240); #expect(m.durationSeconds == 1); #expect(m.width == 1920)
    }
    @Test func testVariableFrameTimestampsArePreserved() async throws {
        var times: [Double] = []
        try await BridgeSlowMotionBallSource(base:Frames(),factor:4).scanFrames(in:url,every:1,width:1,progress:{_ in}) { times.append($0.time) }
        let expected: [Double] = [0, 0.00775, 0.01725, 0.03]
        #expect(times == expected)
    }
    @Test func testBallWindowIsConvertedToFileSeconds() async throws {
        var time: Double?
        try await BridgeSlowMotionBallSource(base:Frames(),factor:8).frames(in:url,start:0.5,duration:1,region:PixelRect(x0:0,y0:0,x1:1,y1:1)) { time=$0.time; return true }
        #expect(time == 1)
    }
    @Test func testPoseTimingAndOrientationArePreserved() async throws {
        let p = try await BridgeSlowMotionPoseSource(base:Poses(),factor:8).poses(in:url,sampleRate:15,progress:{_ in})
        #expect(p.frames[0].time == 0.5); #expect(p.videoFPS == 240); #expect(p.sampleRate == 15)
        #expect(p.width == 1080); #expect(p.height == 1920)
    }
    @Test func testLocalVideoBoundaryRejectsRemoteAndMissingFiles() {
        #expect(throws: Error.self) { try NativeVideo.localURL("https://example.com/video.mp4") }
        #expect(throws: Error.self) { try NativeVideo.localURL("file:///missing-crickroutes-video.mp4") }
    }
    @Test func testCancellationBeforeNativeRegistrationStopsJob() async {
        let coordinator = AnalysisCoordinator()
        await coordinator.cancel("job-1")
        do { _ = try await coordinator.analyze("job-1",json:"{}"); Issue.record("Expected cancellation") } catch is CancellationError {} catch { Issue.record("Unexpected error: \(error)") }
    }
    @Test func testInvalidRequestFailsInsteadOfReturningExampleData() async {
        let coordinator = AnalysisCoordinator()
        do { _ = try await coordinator.analyze("job-2",json:"{}"); Issue.record("Expected invalid input") } catch is DecodingError {} catch { Issue.record("Unexpected error: \(error)") }
    }
}
