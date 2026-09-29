import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

private func tempFile(bytes: Int) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("cr-upload-\(UUID().uuidString).mov")
    try Data(count: bytes).write(to: url)
    return url
}

private func collect(_ s: AsyncThrowingStream<UploadProgress, Error>) async throws -> [UploadProgress] {
    var out: [UploadProgress] = []
    for try await p in s { out.append(p) }
    return out
}

@Suite("Simulated upload")
struct SimulatedUploadTests {
    let fast = SimulatedVideoUploader(bytesPerSecond: 1_000_000, tick: .milliseconds(2))

    @Test func reportsMonotonicProgressThenDone() async throws {
        let url = try tempFile(bytes: 50_000)
        defer { try? FileManager.default.removeItem(at: url) }
        let updates = try await collect(fast.upload(fileURL: url, sessionId: "s"))
        #expect(updates.first?.phase == .preparing)
        #expect(updates.last?.phase == .done)
        #expect(updates.last?.bytesSent == 50_000)
        #expect(zip(updates, updates.dropFirst()).allSatisfy { $0.bytesSent <= $1.bytesSent })
    }

    @Test func injectedFailureThrowsNetworkUnavailable() async throws {
        let url = try tempFile(bytes: 50_000)
        defer { try? FileManager.default.removeItem(at: url) }
        var failing = fast
        failing.failAtFraction = 0.5
        await #expect(throws: UploadError.networkUnavailable) { _ = try await collect(failing.upload(fileURL: url, sessionId: "s")) }
    }

    @Test func missingFileFails() async {
        await #expect(throws: UploadError.fileMissing) {
            _ = try await collect(fast.upload(fileURL: URL(fileURLWithPath: "/nope/missing.mov"), sessionId: "s"))
        }
    }
}

@Suite("Mock engine fits real clips")
struct MockFittingTests {
    private func fixture() throws -> AnalysisResult {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/schema").path) { dir = dir.deletingLastPathComponent() }
        return try AnalysisResult.decode(from: Data(contentsOf: dir.appendingPathComponent("contract/fixtures/session-nets-pace-rhb.json")))
    }

    private func context(_ video: VideoMetadata, bowlers: [Bowler] = []) -> AnalysisContext {
        AnalysisContext(sessionId: "ses_user", mode: .nets, battingHand: .right, captureProfile: .tripodNets,
                        cameraPosition: .sideOnOff, bowlers: bowlers, video: video)
    }

    private func video(_ seconds: Double) -> VideoMetadata {
        VideoMetadata(durationSeconds: seconds, width: 1920, height: 1080, fps: 60, fileSizeBytes: 1)
    }

    @Test func everyBallLandsInsideTheClipInOrder() throws {
        let r = MockAnalyticsEngine.fitted(try fixture(), to: video(600), context: context(video(600)))
        #expect(r.deliveries.count == 49)          // (600 - 6) / 12
        #expect(r.input.durationSeconds == 600)
        #expect(r.input.fps == 60)
        for (a, b) in zip(r.deliveries, r.deliveries.dropFirst()) { #expect(a.timing.end <= b.timing.start) }
        for d in r.deliveries {
            let t = [d.timing.start, d.timing.release, d.timing.bounce, d.timing.contact, d.timing.end].compactMap { $0 }
            #expect(t == t.sorted())
            #expect(d.timing.end <= 600)
        }
        #expect(r.status == .completed)
    }

    @Test func shortClipBecomesInsufficientData() throws {
        let r = MockAnalyticsEngine.fitted(try fixture(), to: video(90), context: context(video(90)))
        #expect(r.deliveries.count == 7)
        #expect(r.status == .insufficientData)
        #expect(r.warnings.contains { $0.code == .insufficientDeliveries })
        #expect(r.warnings.contains { $0.code == .simulatedData })   // still labelled simulated
    }

    @Test func usesTheUsersBowlers() throws {
        let mine = [Bowler(id: "me_1", name: "Sam", type: .pace)]
        let r = MockAnalyticsEngine.fitted(try fixture(), to: video(600), context: context(video(600), bowlers: mine))
        #expect(r.context.bowlers == mine)
        #expect(r.deliveries.allSatisfy { $0.bowlerId == "me_1" })
    }
}
