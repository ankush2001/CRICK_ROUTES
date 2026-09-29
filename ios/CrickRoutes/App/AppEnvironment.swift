import Foundation
import Observation
import CRContract
import CRDomain
import CREngines

/// Composition root. The only place that knows which concrete engine/repository is used —
/// swapping `MockAnalyticsEngine` for a real engine happens here and nowhere else.
@Observable
final class AppEnvironment {
    let engine: any AnalyticsEngine
    let sessions: any SessionRepository
    let zones: ZoneClassifier
    let patterns: PatternEvaluator

    init(engine: any AnalyticsEngine, sessions: any SessionRepository, zones: ZoneClassifier, patterns: PatternEvaluator) {
        self.engine = engine
        self.sessions = sessions
        self.zones = zones
        self.patterns = patterns
    }

    static func live() throws -> AppEnvironment {
        let zones = ZoneClassifier(
            pace: try BundledContract.decode(ZoneConfig.self, config: "zones.pace"),
            spin: try BundledContract.decode(ZoneConfig.self, config: "zones.spin"))
        let patterns = PatternEvaluator(
            config: try BundledContract.decode(PatternConfig.self, config: "patterns.v1"), zones: zones)
        return AppEnvironment(
            engine: MockAnalyticsEngine { try BundledContract.fixture($0) },
            sessions: FixtureSessionRepository(),
            zones: zones,
            patterns: patterns)
    }
}
