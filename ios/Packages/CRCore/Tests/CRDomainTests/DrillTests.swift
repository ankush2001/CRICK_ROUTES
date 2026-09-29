import Testing
import Foundation
@testable import CRContract
@testable import CRDomain

@Suite("Drill library")
struct DrillTests {
    func library() throws -> DrillLibrary {
        try DrillLibrary.decode(from: Data(contentsOf: contractDir.appendingPathComponent("config/drills.v1.json")))
    }

    @Test func configsDecode() throws {
        let drills = try library()
        #expect(drills.configVersion == "1.0")
        #expect(drills.drills.count >= 8)
        let metrics = try MetricsConfig.decode(from: Data(contentsOf: contractDir.appendingPathComponent("config/metrics.v1.json")))
        #expect(metrics.configVersion == "1.0")
        #expect(metrics.metrics.allSatisfy { $0.kind != .unknown })
    }

    @Test func idsAreUnique() throws {
        let ids = try library().drills.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func everyReferencedDrillResolves() throws {
        let drills = try library()
        let patterns = try loadJSON(PatternConfig.self, "config/patterns.v1.json")
        let metrics = try metricsConfig()
        #expect(drills.unresolvedIds(patterns: patterns, metrics: metrics) == [])
        for rule in patterns.rules { #expect(drills.drill(rule.drillId) != nil, "pattern \(rule.id) → \(rule.drillId)") }
        for m in metrics.metrics {
            #expect(!m.drillIds.isEmpty, "metric \(m.id) has no drill")
            #expect(drills.drills(m.drillIds).count == m.drillIds.count, "metric \(m.id)")
        }
    }

    @Test func unresolvedIdsAreReported() throws {
        var drills = try library()
        drills.drills.removeAll { $0.id == "drill_leave_decision" }
        let patterns = try loadJSON(PatternConfig.self, "config/patterns.v1.json")
        #expect(drills.unresolvedIds(patterns: patterns, metrics: try metricsConfig()) == ["drill_leave_decision"])
    }

    @Test func drillsLinkBackToRealMetrics() throws {
        let metricIds = Set(try metricsConfig().metrics.map(\.id))
        for d in try library().drills {
            #expect(!d.improvesMetricIds.isEmpty, "\(d.id)")
            #expect(Set(d.improvesMetricIds).isSubset(of: metricIds), "\(d.id) names an unknown metric")
        }
    }

    @Test func everyDrillIsComplete() throws {
        for d in try library().drills {
            #expect(!d.title.isEmpty && !d.focus.isEmpty && !d.why.isEmpty && !d.setup.isEmpty && !d.target.isEmpty, "\(d.id)")
            #expect(d.steps.count >= 3, "\(d.id) needs real steps")
            #expect(!d.track.isEmpty && !d.equipment.isEmpty, "\(d.id)")
        }
    }
}
