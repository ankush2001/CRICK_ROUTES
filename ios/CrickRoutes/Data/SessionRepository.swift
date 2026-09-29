import Foundation
import CRContract
import CREngines

struct SessionSummary: Identifiable, Hashable {
    let id: String
    let title: String
    let date: Date
    let status: AnalysisStatus
    let deliveryCount: Int
    let captureProfile: CaptureProfile
    let isSimulated: Bool
    /// Bundled example session rather than one the user recorded.
    let isDemo: Bool
    /// The roster player batting in the video (`PlayerID` raw value), when the user said.
    var batterID: String? = nil
}

/// Where the app gets stored sessions. V1: the user's local sessions + bundled demos.
/// Later: an API-backed implementation with the same shape.
protocol SessionRepository {
    func sessions() async throws -> [SessionSummary]
    func result(for sessionId: String) async throws -> AnalysisResult
    /// Local file for the session's footage, when there is one.
    func videoURL(for sessionId: String) -> URL?
    /// Whether `save(_:)` writes to disk. Bundled demos keep edits in memory only.
    func persistsEdits(for sessionId: String) -> Bool
    /// Stores a result after the user reviewed or corrected deliveries.
    func save(_ result: AnalysisResult) async throws
}

/// Serves the shared contract fixtures as example sessions.
final class FixtureSessionRepository: SessionRepository {
    private var cache: [String: AnalysisResult] = [:]
    /// Review edits to demo sessions: kept for this app run only, never written to disk.
    private var edited: [String: AnalysisResult] = [:]

    func sessions() async throws -> [SessionSummary] {
        try MockAnalyticsEngine.Scenario.allCases.map { scenario in
            let r = try load(scenario)
            return SessionSummary(
                id: r.sessionId, title: Self.title(for: r), date: r.createdAt, status: r.status,
                deliveryCount: r.deliveries.count, captureProfile: r.input.captureProfile,
                isSimulated: r.engine.isSimulated, isDemo: true)
        }
        .sorted { $0.date > $1.date }
    }

    func result(for sessionId: String) async throws -> AnalysisResult {
        if let edit = edited[sessionId] { return edit }
        if let cached = cache[sessionId] { return cached }
        for scenario in MockAnalyticsEngine.Scenario.allCases {
            let r = try load(scenario)
            if r.sessionId == sessionId { return r }
        }
        throw CocoaError(.fileNoSuchFile)
    }

    func videoURL(for sessionId: String) -> URL? { nil }

    func persistsEdits(for sessionId: String) -> Bool { false }

    func save(_ result: AnalysisResult) async throws {
        edited[result.sessionId] = result
    }

    private func load(_ scenario: MockAnalyticsEngine.Scenario) throws -> AnalysisResult {
        let r = try AnalysisResult.decode(from: BundledContract.fixture(scenario.rawValue))
        cache[r.sessionId] = r
        return r
    }

    static func title(for r: AnalysisResult) -> String {
        if r.status == .failed { return "Unanalysed video" }
        switch r.context.mode {
        case .bowlingMachine: return "Bowling machine"
        case .match: return "Match clips"
        default:
            let types = Set(r.context.bowlers.map(\.type))
            if r.input.captureProfile == .handheld { return "Nets · handheld" }
            if types.contains(.spin) && types.contains(.pace) { return "Nets · pace & spin" }
            if types.contains(.spin) { return "Nets · spin" }
            return "Nets · pace"
        }
    }
}

/// The user's own sessions first, then the bundled demos.
final class CombinedSessionRepository: SessionRepository {
    let local: LocalSessionStore
    let demos: FixtureSessionRepository

    init(local: LocalSessionStore, demos: FixtureSessionRepository) {
        self.local = local
        self.demos = demos
    }

    func sessions() async throws -> [SessionSummary] {
        let mine = local.all().map { rec -> SessionSummary in
            let status: AnalysisStatus = switch rec.stage {
            case .uploading: .uploaded
            case .analysing: .processing
            case .failed: .failed
            case .done: rec.result?.status ?? .failed
            }
            return SessionSummary(
                id: rec.id,
                title: rec.result.map(FixtureSessionRepository.title(for:)) ?? "Your video",
                date: rec.createdAt, status: status, deliveryCount: rec.result?.deliveries.count ?? 0,
                captureProfile: rec.result?.input.captureProfile ?? .unknown,
                isSimulated: rec.result?.engine.isSimulated ?? true, isDemo: false,
                batterID: rec.setup.batterID)
        }
        return mine + (try await demos.sessions())
    }

    func result(for sessionId: String) async throws -> AnalysisResult {
        if let rec = local.record(sessionId) {
            guard let result = rec.result else { throw CocoaError(.fileReadNoSuchFile) }
            return result
        }
        return try await demos.result(for: sessionId)
    }

    func videoURL(for sessionId: String) -> URL? {
        guard let rec = local.record(sessionId) else { return nil }
        let url = local.videoURL(for: rec)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func persistsEdits(for sessionId: String) -> Bool {
        local.record(sessionId) != nil
    }

    func save(_ result: AnalysisResult) async throws {
        if local.record(result.sessionId) != nil {
            try local.saveResult(result)
        } else {
            try await demos.save(result)
        }
    }
}
