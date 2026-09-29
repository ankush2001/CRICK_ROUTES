import Testing
@testable import CRContract
@testable import CRDomain

@Suite("Video quality")
struct VideoQualityTests {
    func meta(duration: Double = 600, w: Int = 1920, h: Int = 1080, fps: Double = 30, track: Bool = true) -> VideoMetadata {
        VideoMetadata(durationSeconds: duration, width: w, height: h, fps: fps, fileSizeBytes: 100_000_000, hasVideoTrack: track)
    }

    func codes(_ m: VideoMetadata) -> [VideoQualityIssue.Code] { VideoQualityChecker.check(m).issues.map(\.code) }

    @Test func standardPhoneVideoIsAnalysableButWarnsAboutPitchMap() {
        let r = VideoQualityChecker.check(meta())
        #expect(r.canAnalyse)
        #expect(r.worstSeverity == .warning)
        let fps = r.issues.first { $0.code == .standardFPS }
        #expect(fps?.affects.contains(.pitchLocation) == true)
        #expect(fps?.affects.contains(.pose) == false)   // pose still fine at 30 fps
    }

    @Test func slowMoIsPraised() {
        let r = VideoQualityChecker.check(meta(fps: 240))
        #expect(r.canAnalyse)
        #expect(r.worstSeverity == .info)
        #expect(codes(meta(fps: 240)) == [.highFPS])
    }

    @Test(arguments: [
        (10.0, VideoQualityIssue.Code.tooShort),
        (91 * 60.0, .tooLong),
    ])
    func durationLimitsBlock(duration: Double, code: VideoQualityIssue.Code) {
        let r = VideoQualityChecker.check(meta(duration: duration))
        #expect(!r.canAnalyse)
        #expect(r.issues.first?.code == code)   // blocking issues sort first
    }

    @Test func veryLowFrameRateBlocks() {
        #expect(!VideoQualityChecker.check(meta(fps: 15)).canAnalyse)
    }

    @Test func missingVideoTrackBlocksAndStops() {
        #expect(codes(meta(track: false)) == [.noVideoTrack])
    }

    @Test func lowResolutionAndPortraitAreFlagged() {
        let c = codes(meta(w: 480, h: 640))
        #expect(c.contains(.lowResolution))
        #expect(c.contains(.portrait))
        #expect(VideoQualityChecker.check(meta(w: 480, h: 640)).canAnalyse)
    }

    @Test func captureProfileInference() {
        #expect(VideoQualityChecker.captureProfile(for: meta(fps: 240), onTripod: true) == .highFPS)
        #expect(VideoQualityChecker.captureProfile(for: meta(fps: 240), onTripod: false) == .handheld)
        #expect(VideoQualityChecker.captureProfile(for: meta(fps: 30), onTripod: true) == .tripodNets)
    }
}
