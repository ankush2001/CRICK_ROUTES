import Foundation
import CRContract
import CRDomain

public enum MockEngineError: Error, Equatable, Sendable {
    case unknownJob
    case notReady
}

/// V1 engine: walks a job through the real lifecycle and stages, then returns one of the
/// shared contract fixtures. It never looks at the video — results are clearly simulated
/// (`engine.isSimulated`, `SIMULATED_DATA` warning, `source: SIMULATED`).
///
/// Android's mock engine replays the same fixture files, so both apps show identical data.
public actor MockAnalyticsEngine: AnalyticsEngine {
    /// Each scenario is a fixture file name in `contract/fixtures`.
    public enum Scenario: String, CaseIterable, Sendable {
        case netsPace = "session-nets-pace-rhb"
        case netsMixed = "session-nets-mixed-rhb"
        case machineLeftHander = "session-machine-lhb"
        case handheldLowConfidence = "session-handheld-low-confidence"
        case broadcastPartial = "session-broadcast-partial"
        case insufficientData = "session-insufficient-data"
        case failed = "session-failed-unsupported"

        /// Picks the fixture that best matches what the user told us about the session.
        public static func automatic(for context: AnalysisContext) -> Scenario {
            switch context.captureProfile {
            case .broadcast: return .broadcastPartial
            case .handheld: return .handheldLowConfidence
            default: break
            }
            if context.battingHand == .left { return .machineLeftHander }
            if context.bowlers.contains(where: { $0.type == .spin }) { return .netsMixed }
            return .netsPace
        }
    }

    public nonisolated let descriptor = EngineDescriptor(
        id: "mock", version: "0.1.0", isSimulated: true,
        capabilities: [.deliverySegmentation, .pitchLocation, .ballSpeed, .pose, .shotClassification, .contactAnalysis])

    private struct Job {
        var context: AnalysisContext
        var scenario: Scenario
        var status: AnalysisStatus = .uploaded
        var cancelled = false
    }

    private let loadFixture: @Sendable (String) throws -> Data
    private let stageDelay: Duration
    private let forcedScenario: Scenario?
    private var jobs: [AnalysisJobID: Job] = [:]

    /// - Parameters:
    ///   - loadFixture: returns the JSON for a fixture name (app: bundle resource; tests: `contract/` on disk).
    ///   - stageDelay: time spent per stage, so progress UI is exercised realistically.
    ///   - scenario: force a specific outcome (demo/error-state screens); `nil` = pick from context.
    public init(stageDelay: Duration = .milliseconds(700), scenario: Scenario? = nil,
                loadFixture: @escaping @Sendable (String) throws -> Data) {
        self.loadFixture = loadFixture
        self.stageDelay = stageDelay
        self.forcedScenario = scenario
    }

    public func submit(videoURL: URL, context: AnalysisContext) async throws -> AnalysisJobID {
        let id = AnalysisJobID(rawValue: "job_\(context.sessionId)_\(jobs.count + 1)")
        jobs[id] = Job(context: context, scenario: forcedScenario ?? .automatic(for: context))
        return id
    }

    public nonisolated func progress(of job: AnalysisJobID) -> AsyncThrowingStream<AnalysisProgress, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { await self.run(job, continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func result(of job: AnalysisJobID) async throws -> AnalysisResult {
        guard let state = jobs[job] else { throw MockEngineError.unknownJob }
        guard AnalysisLifecycle.terminal.contains(state.status) else { throw MockEngineError.notReady }
        return try loadResult(for: state)
    }

    public func cancel(_ job: AnalysisJobID) async {
        jobs[job]?.cancelled = true
    }

    // MARK: - Simulation

    private func run(_ id: AnalysisJobID, _ out: AsyncThrowingStream<AnalysisProgress, Error>.Continuation) async {
        do {
            guard let job = jobs[id] else { throw MockEngineError.unknownJob }
            let final = try loadResult(for: job)   // fail fast on a missing/corrupt fixture

            try advance(id, to: .queued)
            out.yield(AnalysisProgress(status: .queued, fraction: 0))
            try await pause(id)

            let stages = AnalysisStage.allCases
            for (i, stage) in stages.enumerated() {
                // A failed video fails after delivery detection, like a real pipeline would.
                if final.status == .failed && stage > .detectingDeliveries { break }
                try advance(id, to: .processing)
                out.yield(AnalysisProgress(status: .processing, stage: stage, fraction: Double(i) / Double(stages.count)))
                try await pause(id)
            }

            try advance(id, to: final.status)
            out.yield(AnalysisProgress(status: final.status, fraction: 1))
            out.finish()
        } catch {
            out.finish(throwing: error)
        }
    }

    private func pause(_ id: AnalysisJobID) async throws {
        try await Task.sleep(for: stageDelay)
        if jobs[id]?.cancelled == true { throw CancellationError() }
    }

    private func advance(_ id: AnalysisJobID, to next: AnalysisStatus) throws {
        guard let current = jobs[id]?.status else { throw MockEngineError.unknownJob }
        jobs[id]?.status = try AnalysisLifecycle.transition(from: current, to: next)
    }

    private func loadResult(for job: Job) throws -> AnalysisResult {
        var result = try AnalysisResult.decode(from: loadFixture(job.scenario.rawValue))
        result.sessionId = job.context.sessionId
        return result
    }
}
