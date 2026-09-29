import Foundation

// MARK: - Drill library (mirror of contract/config/drills.v1.json)

/// One practice drill, written for a club or academy batter.
public struct Drill: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var title: String
    /// The skill the drill works on, in plain words ("Timing in the off-stump channel").
    public var focus: String
    /// One or two sentences on why it helps.
    public var why: String
    public var setup: String
    public var steps: [String]
    /// Volume, e.g. "20 balls × 3 sets".
    public var target: String
    /// What to watch or count while doing it.
    public var track: [String]
    /// Skill metrics (`metrics.v1.json` ids) this drill is meant to move.
    public var improvesMetricIds: [String]
    public var equipment: [String]
    public var durationMinutes: Int?

    public init(id: String, title: String, focus: String, why: String, setup: String, steps: [String],
                target: String, track: [String], improvesMetricIds: [String], equipment: [String],
                durationMinutes: Int? = nil) {
        self.id = id
        self.title = title
        self.focus = focus
        self.why = why
        self.setup = setup
        self.steps = steps
        self.target = target
        self.track = track
        self.improvesMetricIds = improvesMetricIds
        self.equipment = equipment
        self.durationMinutes = durationMinutes
    }
}

public struct DrillLibrary: Codable, Sendable, Equatable {
    public var configVersion: String
    public var id: String
    public var drills: [Drill]

    public init(configVersion: String, id: String, drills: [Drill]) {
        self.configVersion = configVersion
        self.id = id
        self.drills = drills
    }

    public static func decode(from data: Data) throws -> DrillLibrary {
        try JSONDecoder().decode(DrillLibrary.self, from: data)
    }

    public func drill(_ id: String) -> Drill? {
        drills.first { $0.id == id }
    }

    /// Drills for a list of ids, in that order, skipping any that don't exist.
    public func drills(_ ids: [String]) -> [Drill] {
        ids.compactMap(drill)
    }

    /// Drill ids referenced by the pattern rules and skill metrics that aren't in this library.
    /// Empty when everything resolves; the tests and the contract validator both check this.
    public func unresolvedIds(patterns: PatternConfig?, metrics: MetricsConfig?) -> [String] {
        let referenced = (patterns?.rules.map(\.drillId) ?? []) + (metrics?.metrics.flatMap(\.drillIds) ?? [])
        let known = Set(drills.map(\.id))
        var seen = Set<String>()
        return referenced.filter { !known.contains($0) && seen.insert($0).inserted }
    }
}
