import Testing
@testable import CRContract
@testable import CRDomain

@Suite("Analysis lifecycle")
struct AnalysisLifecycleTests {
    @Test func happyPath() throws {
        var s = AnalysisStatus.uploaded
        for next in [AnalysisStatus.queued, .processing, .processing, .completed] {
            s = try AnalysisLifecycle.transition(from: s, to: next)
        }
        #expect(s == .completed)
    }

    @Test(arguments: [
        (AnalysisStatus.uploaded, AnalysisStatus.completed),
        (.queued, .completed),
        (.completed, .processing),
        (.failed, .completed),
        (.uploaded, .processing),
    ])
    func illegalTransitionsThrow(from: AnalysisStatus, to: AnalysisStatus) {
        #expect(throws: AnalysisTransitionError.illegal(from: from, to: to)) {
            try AnalysisLifecycle.transition(from: from, to: to)
        }
    }

    @Test(arguments: [AnalysisStatus.completed, .partiallyAnalyzed, .lowConfidence, .insufficientData, .failed])
    func everyProcessingOutcomeIsReachableAndRetryable(terminal: AnalysisStatus) {
        #expect(AnalysisLifecycle.canTransition(from: .processing, to: terminal))
        #expect(AnalysisLifecycle.canTransition(from: terminal, to: .queued))
    }

    @Test func failedHasNoViewableResult() {
        #expect(!AnalysisLifecycle.hasViewableResult(.failed))
        #expect(AnalysisLifecycle.hasViewableResult(.lowConfidence))
    }

    @Test func progressIsClamped() {
        #expect(AnalysisProgress(status: .processing, stage: .mappingPitch, fraction: 1.7).fraction == 1)
        #expect(AnalysisProgress(status: .processing, stage: .mappingPitch, fraction: 0.4).message == "Mapping the pitch…")
    }

    @Test func stagesAreOrdered() {
        #expect(AnalysisStage.allCases.sorted() == AnalysisStage.allCases)
    }
}
