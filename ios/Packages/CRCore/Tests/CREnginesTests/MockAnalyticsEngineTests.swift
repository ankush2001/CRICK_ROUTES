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

private func engine(_ scenario: MockAnalyticsEngine.Scenario? = nil) -> MockAnalyticsEngine {
    MockAnalyticsEngine(stageDelay: .milliseconds(5), scenario: scenario) { name in
        try Data(contentsOf: contractDir.appendingPathComponent("fixtures/\(name).json"))
    }
}

private func context(hand: BattingHand = .right, profile: CaptureProfile = .tripodNets,
                     bowlers: [Bowler] = [Bowler(id: "b1", type: .pace)]) -> AnalysisContext {
    AnalysisContext(sessionId: "ses_test", mode: .nets, battingHand: hand, captureProfile: profile,
                    cameraPosition: .sideOnOff, bowlers: bowlers)
}

private func collect(_ e: MockAnalyticsEngine, _ job: AnalysisJobID) async throws -> [AnalysisProgress] {
    var updates: [AnalysisProgress] = []
    for try await p in e.progress(of: job) { updates.append(p) }
    return updates
}

extension Bowler {
    init(id: String, type: BowlerType) {
        self.init(id: id, name: nil, type: type, arm: nil, angle: nil, nominalSpeedKph: nil)
    }
}

@Suite("Mock analytics engine")
struct MockAnalyticsEngineTests {
    @Test func walksEveryStageThenCompletes() async throws {
        let e = engine()
        let job = try await e.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: context())
        let updates = try await collect(e, job)

        #expect(updates.first?.status == .queued)
        #expect(updates.compactMap(\.stage) == AnalysisStage.allCases)
        #expect(updates.last?.status == .completed)
        #expect(updates.last?.fraction == 1)
        // Fractions never go backwards.
        #expect(zip(updates, updates.dropFirst()).allSatisfy { $0.fraction <= $1.fraction })

        let result = try await e.result(of: job)
        #expect(result.sessionId == "ses_test")
        #expect(result.engine.isSimulated)
        #expect(result.deliveries.count == 84)
    }

    @Test func resultBeforeCompletionIsNotReady() async throws {
        let e = engine()
        let job = try await e.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: context())
        await #expect(throws: MockEngineError.notReady) { try await e.result(of: job) }
    }

    @Test func failedScenarioStopsAfterDetection() async throws {
        let e = engine(.failed)
        let job = try await e.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: context())
        let updates = try await collect(e, job)
        #expect(updates.compactMap(\.stage) == [.preparingVideo, .detectingDeliveries])
        #expect(updates.last?.status == .failed)
        #expect(try await e.result(of: job).failure?.recovery.isEmpty == false)
    }

    @Test(arguments: MockAnalyticsEngine.Scenario.allCases)
    func everyScenarioEndsInItsFixtureStatus(scenario: MockAnalyticsEngine.Scenario) async throws {
        let e = engine(scenario)
        let job = try await e.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: context())
        let last = try await collect(e, job).last
        #expect(last?.status == (try await e.result(of: job)).status)
    }

    @Test func cancelStopsTheStream() async throws {
        let e = MockAnalyticsEngine(stageDelay: .milliseconds(50)) { name in
            try Data(contentsOf: contractDir.appendingPathComponent("fixtures/\(name).json"))
        }
        let job = try await e.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: context())
        Task { try? await Task.sleep(for: .milliseconds(80)); await e.cancel(job) }
        await #expect(throws: CancellationError.self) { _ = try await collect(e, job) }
    }

    @Test func automaticScenarioFollowsContext() {
        typealias S = MockAnalyticsEngine.Scenario
        #expect(S.automatic(for: context()) == .netsPace)
        #expect(S.automatic(for: context(hand: .left)) == .machineLeftHander)
        #expect(S.automatic(for: context(profile: .handheld)) == .handheldLowConfidence)
        #expect(S.automatic(for: context(profile: .broadcast)) == .broadcastPartial)
        #expect(S.automatic(for: context(bowlers: [Bowler(id: "s", type: .spin)])) == .netsMixed)
    }

    @Test func unknownJobThrows() async {
        let e = engine()
        await #expect(throws: MockEngineError.unknownJob) { try await e.result(of: AnalysisJobID(rawValue: "nope")) }
    }
}
