import Foundation
import CRContract

/// User-visible processing stages, in order.
public enum AnalysisStage: Int, CaseIterable, Sendable, Comparable {
    case preparingVideo
    case detectingDeliveries
    case mappingPitch
    case analysingMovement
    case generatingInsights

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var message: String {
        switch self {
        case .preparingVideo: "Preparing video…"
        case .detectingDeliveries: "Detecting deliveries…"
        case .mappingPitch: "Mapping the pitch…"
        case .analysingMovement: "Analysing batting movement…"
        case .generatingInsights: "Generating insights…"
        }
    }
}

public struct AnalysisProgress: Sendable, Equatable {
    public var status: AnalysisStatus
    public var stage: AnalysisStage?
    /// 0...1 across the whole job.
    public var fraction: Double

    public init(status: AnalysisStatus, stage: AnalysisStage? = nil, fraction: Double) {
        self.status = status
        self.stage = stage
        self.fraction = min(1, max(0, fraction))
    }

    public var message: String {
        switch status {
        case .uploaded: "Video ready"
        case .queued: "Waiting to start…"
        case .processing: stage?.message ?? "Processing…"
        case .completed: "Analysis complete"
        case .partiallyAnalyzed: "Analysis complete — some parts couldn't be measured"
        case .lowConfidence: "Analysis complete — low confidence"
        case .insufficientData: "Not enough deliveries to analyse"
        case .failed: "Analysis failed"
        case .unknown: "Unknown state"
        }
    }
}

public enum AnalysisTransitionError: Error, Equatable, Sendable {
    case illegal(from: AnalysisStatus, to: AnalysisStatus)
}

/// The legal lifecycle of an analysis job. Every engine and repository goes through this,
/// so the UI can never show e.g. "Completed" for a job that was never queued.
public enum AnalysisLifecycle {
    public static let terminal: Set<AnalysisStatus> = [.completed, .partiallyAnalyzed, .lowConfidence, .insufficientData, .failed]

    public static func canTransition(from: AnalysisStatus, to: AnalysisStatus) -> Bool {
        switch (from, to) {
        case (.uploaded, .queued), (.uploaded, .failed): true
        case (.queued, .processing), (.queued, .failed): true
        case (.processing, .processing): true                // stage/progress updates
        case (.processing, let next) where terminal.contains(next): true
        case (let current, .queued) where terminal.contains(current): true   // retry / re-analyse with a newer engine
        default: false
        }
    }

    public static func transition(from: AnalysisStatus, to: AnalysisStatus) throws -> AnalysisStatus {
        guard canTransition(from: from, to: to) else { throw AnalysisTransitionError.illegal(from: from, to: to) }
        return to
    }

    /// Whether the result has deliveries worth showing on the analysis screen.
    public static func hasViewableResult(_ status: AnalysisStatus) -> Bool {
        [.completed, .partiallyAnalyzed, .lowConfidence, .insufficientData].contains(status)
    }
}
