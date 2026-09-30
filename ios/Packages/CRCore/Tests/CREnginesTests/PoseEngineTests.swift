import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

/// A `PoseSource` that returns a prepared sequence (or fails), reporting progress in steps.
struct FakePoseSource: PoseSource {
    var sequence: PoseSequence?
    var error: PoseSourceError?

    func poses(in url: URL, sampleRate: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> PoseSequence {
        for f in [0.25, 0.5, 0.75, 1.0] { progress(f) }
        if let error { throw error }
        return sequence ?? SyntheticBatter.empty(seconds: 1)
    }
}

private func collect(_ e: some AnalyticsEngine, _ job: AnalysisJobID) async throws -> [AnalysisProgress] {
    var updates: [AnalysisProgress] = []
    for try await p in e.progress(of: job) { updates.append(p) }
    return updates
}

private let contractDir: URL = {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/schema").path) {
        dir = dir.deletingLastPathComponent()
    }
    return dir.appendingPathComponent("contract")
}()

@Suite("Pose engine: lifecycle")
struct PoseEngineLifecycleTests {
    @Test func runsTheLifecycleAndReturnsAMeasuredResult() async throws {
        let seq = SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 12))
        let engine = PoseAnalyticsEngine(source: FakePoseSource(sequence: seq), now: { poseDate })
        #expect(engine.descriptor.isSimulated == false)
        #expect(engine.descriptor.capabilities == [.pose, .deliverySegmentation])

        let job = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: poseContext())
        await #expect(throws: PoseEngineError.notReady) { try await engine.result(of: job) }
        let updates = try await collect(engine, job)
        #expect(updates.first?.status == .queued)
        #expect(updates.last?.status == .partiallyAnalyzed)
        #expect(updates.last?.fraction == 1)
        #expect(zip(updates, updates.dropFirst()).allSatisfy { $0.fraction <= $1.fraction })
        #expect(updates.contains { $0.stage == .preparingVideo })
        #expect(updates.contains { $0.stage == .detectingDeliveries })

        let result = try await engine.result(of: job)
        #expect(result.sessionId == "ses_pose")
        #expect(result.deliveries.count == 12)
        #expect(result.createdAt == poseDate)
    }

    @Test func anEmptyVideoFailsHonestly() async throws {
        let engine = PoseAnalyticsEngine(source: FakePoseSource(sequence: SyntheticBatter.empty(seconds: 30)))
        let job = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: poseContext())
        let updates = try await collect(engine, job)
        #expect(updates.last?.status == .failed)
        let r = try await engine.result(of: job)
        #expect(r.failure?.code == .noBatterDetected)
        #expect(r.deliveries.isEmpty)
    }

    @Test func anUnreadableVideoFailsWithRecovery() async throws {
        let engine = PoseAnalyticsEngine(source: FakePoseSource(error: .unreadableVideo))
        let job = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: poseContext())
        _ = try await collect(engine, job)
        let r = try await engine.result(of: job)
        #expect(r.status == .failed)
        #expect(r.failure?.code == .corruptVideo)
        #expect(r.failure?.recovery.isEmpty == false)

        let broken = PoseAnalyticsEngine(source: FakePoseSource(error: .detectorFailed("no model")))
        let job2 = try await broken.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: poseContext())
        _ = try await collect(broken, job2)
        #expect(try await broken.result(of: job2).failure?.code == .processingError)
    }

    @Test func unknownJobsThrow() async {
        let engine = PoseAnalyticsEngine(source: FakePoseSource())
        await #expect(throws: PoseEngineError.unknownJob) { try await engine.result(of: AnalysisJobID(rawValue: "nope")) }
    }
}

@Suite("Engine choice")
struct SelectableEngineTests {
    private func mock() -> MockAnalyticsEngine {
        MockAnalyticsEngine(stageDelay: .milliseconds(1)) { name in
            try Data(contentsOf: contractDir.appendingPathComponent("fixtures/\(name).json"))
        }
    }

    @Test func routesEachJobToTheEngineChosenAtSubmit() async throws {
        let choice = Choice()
        let seq = SyntheticBatter().sequence(Array(repeating: .forwardPress, count: 3))
        let engine = SelectableAnalyticsEngine(simulated: mock(), onDevice: PoseAnalyticsEngine(source: FakePoseSource(sequence: seq)),
                                               useOnDevice: { await choice.onDevice })
        #expect(engine.descriptor.isSimulated)

        let simJob = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: poseContext())
        await choice.set(true)
        let poseJob = try await engine.submit(videoURL: URL(fileURLWithPath: "/dev/null"), context: poseContext())
        #expect(engine.descriptor.id == "ondevice-pose")

        _ = try await collect(engine, simJob)
        _ = try await collect(engine, poseJob)
        #expect(try await engine.result(of: simJob).engine.isSimulated)
        let pose = try await engine.result(of: poseJob)
        #expect(pose.engine.id == "ondevice-pose")
        #expect(pose.engine.isSimulated == false)
    }

    actor Choice {
        var onDevice = false
        func set(_ v: Bool) { onDevice = v }
    }
}

/// `contract/fixtures/session-ondevice-pose.json` is the pose engine's real output for a fixed
/// synthetic sequence, so the contract validator (Python, CI) checks what the engine writes.
/// Regenerate after an intended change: `CR_WRITE_POSE_FIXTURE=1 swift test --filter goldenFixture`.
@Suite("Pose engine: golden fixture")
struct PoseGoldenFixtureTests {
    static let responses: [SyntheticBatter.Response] = [
        .forwardPress, .forwardPress, .backFoot, .forwardPress, .stillFeet, .forwardPress, .backFoot,
        SyntheticBatter.Response(front: 0.3, headSway: 0.4), .forwardPress, .backFoot,
        SyntheticBatter.Response(front: 0.1, lean: 0.6), .forwardPress, .forwardPress, .backFoot,
    ]

    static func goldenResult() -> AnalysisResult {
        var batter = SyntheticBatter()
        batter.keeperX = 0.88
        let context = AnalysisContext(sessionId: "ses_ondevice_pose", mode: .nets, battingHand: .right,
                                      captureProfile: .tripodNets, cameraPosition: .sideOnOff,
                                      bowlers: [Bowler(id: "bwl_1", name: "Net bowler", type: .pace)])
        return PoseAnalysis.result(for: batter.sequence(responses), context: context,
                                   createdAt: Date(timeIntervalSince1970: 1_790_000_000))
    }

    @Test func goldenFixtureMatchesTheEngine() throws {
        let url = contractDir.appendingPathComponent("fixtures/session-ondevice-pose.json")
        let encoder = AnalysisResult.makeEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Self.goldenResult())
        if ProcessInfo.processInfo.environment["CR_WRITE_POSE_FIXTURE"] == "1" {
            try (data + Data("\n".utf8)).write(to: url)
        }
        let onDisk = try AnalysisResult.decode(from: Data(contentsOf: url))
        #expect(onDisk == Self.goldenResult())
        #expect(onDisk.deliveries.count == Self.responses.count)
    }
}
