import Foundation
import Testing
import CRContract
import CRDomain
import CREngines
import CRPoseVision
@testable import CrickRoutes

/// Me › Settings › Analysis engine (stream N): on-device by default on a real iPhone; simulated on
/// the simulator and in test launches, unless chosen.
@Suite("Analysis engine choice")
struct EngineChoiceTests {
    @Test func simulatedUntilTheUserChoosesOnDevice() {
        withSandbox { sb in
            #expect(AnalysisEngineChoice.current(in: sb.defaults) == .simulated)
            sb.defaults.set("onDevice", forKey: AnalysisEngineChoice.key)
            #expect(AnalysisEngineChoice.current(in: sb.defaults) == .onDevice)
            sb.defaults.set("something-newer", forKey: AnalysisEngineChoice.key)
            #expect(AnalysisEngineChoice.current(in: sb.defaults) == .simulated)
        }
    }

    @Test func realIPhonesDefaultToOnDevice() {
        #expect(AnalysisEngineChoice.defaultChoice(isTestLaunch: false, isSimulator: false) == .onDevice)
        #expect(AnalysisEngineChoice.defaultChoice(isTestLaunch: false, isSimulator: true) == .simulated)
        #expect(AnalysisEngineChoice.defaultChoice(isTestLaunch: true, isSimulator: false) == .simulated)
        #expect(AnalysisEngineChoice.defaultChoice(isTestLaunch: true, isSimulator: true) == .simulated)
    }

    @Test func onlyThePoseEngineIsLabelledOnDevice() {
        #expect(AnalysisEngineChoice.isOnDevice(PoseAnalysis.engineInfo))
        #expect(!AnalysisEngineChoice.isOnDevice(EngineInfo(id: "mock", version: "0.1.0", isSimulated: true, capabilities: [])))
        #expect(AnalysisEngineChoice.onDevice.title == "On-device (beta)")
    }

    /// The live composition, end to end on this simulator: the chosen engine reads a real movie
    /// with Apple Vision. The movie has no person in it, so the only honest outcomes are
    /// "no batter" or "body tracking isn't available here", never deliveries.
    @Test func onDeviceEngineRunsOnARealMovie() async throws {
        try await withSandbox { sb in
            let url = sb.file("clip.mov")
            try await TestVideo.make(at: url, seconds: 3, size: 160)
            sb.defaults.set(AnalysisEngineChoice.onDevice.rawValue, forKey: AnalysisEngineChoice.key)
            let suite = TestSandbox.suiteName
            let engine = SelectableAnalyticsEngine(
                simulated: MockAnalyticsEngine(stageDelay: .milliseconds(1)) { try BundledContract.fixture($0) },
                onDevice: PoseAnalyticsEngine(source: VisionPoseSource(), sampleRate: 5),
                useOnDevice: { await MainActor.run { AnalysisEngineChoice.current(in: UserDefaults(suiteName: suite)!) == .onDevice } })
            let context = AnalysisContext(sessionId: "ses_app", mode: .nets, battingHand: .right, captureProfile: .tripodNets,
                                          cameraPosition: .sideOnOff, bowlers: [])
            let job = try await engine.submit(videoURL: url, context: context)
            for try await _ in engine.progress(of: job) {}
            let result = try await engine.result(of: job)
            #expect(result.engine.id == PoseAnalysis.engineID)
            #expect(result.engine.isSimulated == false)
            #expect(result.status == .failed)
            #expect([.noBatterDetected, .processingError].contains(result.failure?.code))
            #expect(result.deliveries.isEmpty)
        }
    }
}

/// What the unchanged analysis screen makes of an on-device result (the pose engine's golden
/// fixture): movement skills are measured, anything that needs the ball is "not measurable".
@Suite("On-device results on the analysis screen")
struct OnDeviceResultTests {
    @Test func movementIsMeasuredAndBallMetricsAreNotMeasurable() throws {
        let result = try Contract.result("session-ondevice-pose")
        #expect(AnalysisEngineChoice.isOnDevice(result.engine))
        let zones = try Contract.zones()
        let model = AnalysisModel(result: result, zones: zones, patterns: try Contract.patterns(),
                                  playback: FakePlayback(duration: result.input.durationSeconds),
                                  catalog: SkillsCatalog.bundled(zones: zones))
        #expect(model.insights.isEmpty)   // pattern rules need where the ball pitched
        #expect(model.deliveries.count == result.deliveries.count)
        #expect(!model.hasPitchData)

        func outcome(_ id: String) -> SkillMetricOutcome? { model.skills.first { $0.metricId == id } }
        if case .measured(let head) = outcome("head_stability") {
            #expect(head.sampleSize > 0)
        } else {
            Issue.record("head stability should be measured from pose: \(String(describing: outcome("head_stability")))")
        }
        if case .measured = outcome("balance") {} else { Issue.record("balance should be measured from pose") }
        // Footwork needs the length of each ball, which pose can't see.
        if case .measured = outcome("footwork") { Issue.record("footwork needs ball length: must not be measured") }
        if case .measured = outcome("shot_selection") { Issue.record("shot selection needs the pitch: must not be measured") }
    }
}
