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
}

/// Where the app gets stored sessions. V1: bundled fixtures. Later: local store + API.
protocol SessionRepository {
    func sessions() async throws -> [SessionSummary]
    func result(for sessionId: String) async throws -> AnalysisResult
}

/// Serves the shared contract fixtures as if they were the user's past sessions.
final class FixtureSessionRepository: SessionRepository {
    private var cache: [String: AnalysisResult] = [:]

    func sessions() async throws -> [SessionSummary] {
        try MockAnalyticsEngine.Scenario.allCases.map { scenario in
            let r = try load(scenario)
            return SessionSummary(
                id: r.sessionId, title: Self.title(for: r), date: r.createdAt, status: r.status,
                deliveryCount: r.deliveries.count, captureProfile: r.input.captureProfile,
                isSimulated: r.engine.isSimulated)
        }
        .sorted { $0.date > $1.date }
    }

    func result(for sessionId: String) async throws -> AnalysisResult {
        if let cached = cache[sessionId] { return cached }
        for scenario in MockAnalyticsEngine.Scenario.allCases {
            let r = try load(scenario)
            if r.sessionId == sessionId { return r }
        }
        throw CocoaError(.fileNoSuchFile)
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
