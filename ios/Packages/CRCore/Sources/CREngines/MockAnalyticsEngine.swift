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
        var submittedAt = Date()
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
        if let video = job.context.video {
            result = Self.fitted(result, to: video, context: job.context)
            result.createdAt = job.submittedAt   // a real job is dated when it ran, not by the fixture
        }
        return result
    }

    /// Minimum simulated spacing between balls when fitting to a real clip.
    static let secondsPerBall = 12.0
    static let sessionMinimumDeliveries = 12

    /// Adapts a fixture to the user's actual clip so timestamps land inside their video:
    /// keeps as many balls as fit at a realistic pace, re-spaces them across the clip
    /// (each ball keeps its own run-up/flight/contact timing), and uses the user's bowlers.
    /// The result is still simulated and says so.
    static func fitted(_ fixture: AnalysisResult, to video: VideoMetadata, context: AnalysisContext) -> AnalysisResult {
        var r = fixture
        r.input.durationSeconds = video.durationSeconds
        r.input.fps = video.fps
        r.input.width = video.width
        r.input.height = video.height
        r.input.captureProfile = context.captureProfile
        r.input.cameraPosition = context.cameraPosition
        r.input.calibration = context.calibration
        // The user's clip, not the fixture's camera. Capture is a 1.3 field.
        r.input.capture = context.capture
        if context.capture != nil { r.analysisVersion = AnalysisResult.currentVersion }
        r.context.mode = context.mode

        // Map fixture bowlers onto the user's bowlers, in order.
        if !context.bowlers.isEmpty {
            var mapping: [String: String] = [:]
            for (i, b) in fixture.context.bowlers.enumerated() {
                mapping[b.id] = context.bowlers[i % context.bowlers.count].id
            }
            r.context.bowlers = context.bowlers
            for i in r.deliveries.indices {
                r.deliveries[i].bowlerId = r.deliveries[i].bowlerId.flatMap { mapping[$0] }
            }
        }

        guard !fixture.deliveries.isEmpty else { return r }

        let margin = min(3.0, video.durationSeconds * 0.05)
        let usable = max(0, video.durationSeconds - 2 * margin)
        let count = min(fixture.deliveries.count, max(1, Int(usable / secondsPerBall)))
        let slot = usable / Double(count)

        r.deliveries = fixture.deliveries.prefix(count).enumerated().map { i, original in
            var d = original
            // Re-map bowler (already done above on r.deliveries, redo on the copy).
            d.bowlerId = r.deliveries[i].bowlerId
            let shift = (margin + Double(i) * slot) - original.timing.start
            d.timing.start += shift
            d.timing.release = d.timing.release.map { $0 + shift }
            d.timing.bounce = d.timing.bounce.map { $0 + shift }
            d.timing.contact = d.timing.contact.map { $0 + shift }
            // Never run past the slot or the end of the clip.
            d.timing.end = min(original.timing.end + shift, margin + Double(i + 1) * slot, video.durationSeconds)
            return d
        }
        r.overallConfidence = (r.deliveries.map(\.overallConfidence).reduce(0, +) / Double(count) * 1000).rounded() / 1000

        if count < sessionMinimumDeliveries && [.completed, .lowConfidence, .partiallyAnalyzed].contains(r.status) {
            r.status = .insufficientData
            r.warnings.append(AnalysisWarning(
                code: .insufficientDeliveries,
                message: "Only \(count) deliveries fit in this \(Int(video.durationSeconds))-second clip. Patterns need at least \(sessionMinimumDeliveries) — record a longer session.",
                affects: []))
        }
        return r
    }
}
