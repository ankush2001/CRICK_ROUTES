import Foundation
import CRContract
import CRDomain

/// Reads body poses from a video. The app's implementation uses Apple Vision (`CRPoseVision`);
/// tests pass synthetic sequences. Kept as a protocol so this module stays Foundation-only.
public protocol PoseSource: Sendable {
    /// Samples the video at about `sampleRate` frames a second. `progress` gets 0...1.
    func poses(in url: URL, sampleRate: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> PoseSequence
}

public enum PoseSourceError: Error, Equatable, Sendable {
    /// The file couldn't be opened or decoded.
    case unreadableVideo
    /// The file has no video track.
    case noVideoTrack
    /// The body-pose detector itself failed (for example, unavailable on this device).
    case detectorFailed(String)
}

public enum PoseEngineError: Error, Equatable, Sendable {
    case unknownJob
    case notReady
}

/// The first real engine: Apple Vision body pose on the user's own video, on the phone.
/// Measures only what pose supports (see `PoseAnalysis`); declares `POSE` and
/// `DELIVERY_SEGMENTATION`; `isSimulated` is false because nothing it returns is made up.
public actor PoseAnalyticsEngine: AnalyticsEngine {
    public nonisolated let descriptor = EngineDescriptor(
        id: PoseAnalysis.engineID, version: PoseAnalysis.engineVersion, isSimulated: false,
        capabilities: Set(PoseAnalysis.capabilities))

    private struct Job {
        var url: URL
        var context: AnalysisContext
        var status: AnalysisStatus = .uploaded
        var result: AnalysisResult?
        var submittedAt: Date
    }

    private let source: any PoseSource
    private let sampleRate: Double
    private let thresholds: PoseThresholds
    private let now: @Sendable () -> Date
    private var jobs: [AnalysisJobID: Job] = [:]

    /// - Parameters:
    ///   - sampleRate: frames analysed per second of video. 15 is enough to see a stride and
    ///     keeps a 3-minute clip to about 2,700 pose detections.
    public init(source: any PoseSource, sampleRate: Double = 15, thresholds: PoseThresholds = .standard,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.source = source
        self.sampleRate = sampleRate
        self.thresholds = thresholds
        self.now = now
    }

    public func submit(videoURL: URL, context: AnalysisContext) async throws -> AnalysisJobID {
        let id = AnalysisJobID(rawValue: "pose_\(context.sessionId)_\(jobs.count + 1)")
        jobs[id] = Job(url: videoURL, context: context, submittedAt: now())
        return id
    }

    public nonisolated func progress(of job: AnalysisJobID) -> AsyncThrowingStream<AnalysisProgress, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { await self.run(job, continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func result(of job: AnalysisJobID) async throws -> AnalysisResult {
        guard let state = jobs[job] else { throw PoseEngineError.unknownJob }
        guard AnalysisLifecycle.terminal.contains(state.status), let result = state.result else { throw PoseEngineError.notReady }
        return result
    }

    public func cancel(_ job: AnalysisJobID) async {
        // Cancelling the progress stream's task stops pose extraction; nothing else to undo.
    }

    // MARK: - Pipeline

    /// Share of the progress bar spent reading poses (by far the slowest part).
    private static let extractionShare = 0.85

    private func run(_ id: AnalysisJobID, _ out: AsyncThrowingStream<AnalysisProgress, Error>.Continuation) async {
        do {
            guard let job = jobs[id] else { throw PoseEngineError.unknownJob }
            try advance(id, to: .queued)
            out.yield(AnalysisProgress(status: .queued, fraction: 0))

            try advance(id, to: .processing)
            out.yield(AnalysisProgress(status: .processing, stage: .preparingVideo, fraction: 0))
            let result: AnalysisResult
            do {
                let sequence = try await source.poses(in: job.url, sampleRate: sampleRate) { f in
                    out.yield(AnalysisProgress(status: .processing, stage: .preparingVideo, fraction: f * Self.extractionShare))
                }
                try Task.checkCancellation()
                for (stage, f) in [(AnalysisStage.detectingDeliveries, 0.88), (.analysingMovement, 0.92), (.generatingInsights, 0.96)] {
                    try advance(id, to: .processing)
                    out.yield(AnalysisProgress(status: .processing, stage: stage, fraction: f))
                }
                result = PoseAnalysis.result(for: sequence, context: job.context, createdAt: job.submittedAt, thresholds: thresholds)
            } catch let error as PoseSourceError {
                result = Self.failed(job, error)
            }
            jobs[id]?.result = result
            try advance(id, to: result.status)
            out.yield(AnalysisProgress(status: result.status, fraction: 1))
            out.finish()
        } catch {
            out.finish(throwing: error)
        }
    }

    private func advance(_ id: AnalysisJobID, to next: AnalysisStatus) throws {
        guard let current = jobs[id]?.status else { throw PoseEngineError.unknownJob }
        jobs[id]?.status = try AnalysisLifecycle.transition(from: current, to: next)
    }

    private static func failed(_ job: Job, _ error: PoseSourceError) -> AnalysisResult {
        failed(context: job.context, createdAt: job.submittedAt, error)
    }

    /// The `FAILED` result for a video the pose source couldn't read (shared with the combined engine).
    static func failed(context: AnalysisContext, createdAt: Date, _ error: PoseSourceError) -> AnalysisResult {
        let failure: AnalysisFailure = switch error {
        case .unreadableVideo, .noVideoTrack:
            AnalysisFailure(code: .corruptVideo, message: "This video couldn't be read on the phone.",
                            recovery: "Try exporting it again from Photos, or record a new clip.")
        case .detectorFailed:
            AnalysisFailure(code: .processingError, message: "Body tracking isn't available right now, so nothing was measured.",
                            recovery: "Try again, or switch back to the simulated engine in Me › Settings.")
        }
        let video = context.video
        return AnalysisResult(
            analysisVersion: AnalysisResult.currentVersion, engine: PoseAnalysis.engineInfo, sessionId: context.sessionId,
            createdAt: createdAt, status: .failed,
            input: VideoInput(captureProfile: context.captureProfile, cameraPosition: context.cameraPosition,
                              fps: max(video?.fps ?? 30, 1), width: max(video?.width ?? 1, 1), height: max(video?.height ?? 1, 1),
                              durationSeconds: video?.durationSeconds ?? 0, battingHand: context.battingHand,
                              calibration: context.calibration),
            context: SessionContext(mode: context.mode, bowlers: context.bowlers),
            overallConfidence: 0, deliveries: [], warnings: [], failure: failure)
    }
}
