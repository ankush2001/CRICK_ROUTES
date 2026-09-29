import Foundation
import CRContract
import CRDomain

/// Skill-metric definitions and the drill library from the bundled contract.
///
/// Loaded here rather than in `AppEnvironment` so this feature stays self-contained;
/// moving it into the composition root later is a one-line change.
struct SkillsCatalog {
    let metrics: SkillMetricEvaluator
    let drills: DrillLibrary

    var config: MetricsConfig { metrics.config }

    /// `nil` if the bundled configs are missing or unreadable. The Skills section then hides itself
    /// rather than showing made-up numbers.
    static func bundled(zones: ZoneClassifier) -> SkillsCatalog? {
        guard let config = bundledConfig, let drills = bundledDrills else { return nil }
        return SkillsCatalog(metrics: SkillMetricEvaluator(config: config, zones: zones), drills: drills)
    }

    private static let bundledConfig: MetricsConfig? = {
        do { return try BundledContract.decode(MetricsConfig.self, config: "metrics.v1") } catch {
            assertionFailure("metrics.v1.json: \(error)"); return nil
        }
    }()

    private static let bundledDrills: DrillLibrary? = {
        do { return try BundledContract.decode(DrillLibrary.self, config: "drills.v1") } catch {
            assertionFailure("drills.v1.json: \(error)"); return nil
        }
    }()

    func drill(_ id: String) -> Drill? { drills.drill(id) }

    func metricTitle(_ id: String) -> String? { config.definition(id)?.title }
}
