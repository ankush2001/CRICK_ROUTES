import Foundation
@testable import CRContract
@testable import CRDomain

/// Repo-root `contract/` directory, found by walking up from this source file.
let contractDir: URL = {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/schema").path) {
        let parent = dir.deletingLastPathComponent()
        precondition(parent != dir, "contract/ not found above \(#filePath)")
        dir = parent
    }
    return dir.appendingPathComponent("contract")
}()

func loadJSON<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(contentsOf: contractDir.appendingPathComponent(path)))
}

func fixture(_ name: String) throws -> AnalysisResult {
    try AnalysisResult.decode(from: Data(contentsOf: contractDir.appendingPathComponent("fixtures/\(name).json")))
}

func defaultClassifier() throws -> ZoneClassifier {
    ZoneClassifier(pace: try loadJSON(ZoneConfig.self, "config/zones.pace.json"),
                   spin: try loadJSON(ZoneConfig.self, "config/zones.spin.json"))
}

func defaultEvaluator() throws -> PatternEvaluator {
    PatternEvaluator(config: try loadJSON(PatternConfig.self, "config/patterns.v1.json"), zones: try defaultClassifier())
}

/// Builds a minimal delivery for rule tests.
func makeDelivery(_ i: Int, x: Double = 0.3, y: Double = 5.5, pitchConf: Double = 0.9,
                  timing: ContactTiming? = .onTime, shot: ShotType = .forwardDefence,
                  movement: InitialMovement = .forward, head: Double = 0.85,
                  review: ReviewState = .unreviewed) -> Delivery {
    Delivery(
        id: "d\(i)", index: i, bowlerId: "b1",
        timing: .init(start: Double(i) * 30, release: nil, bounce: nil, contact: nil, end: Double(i) * 30 + 5),
        ball: .init(pitch: Measured(PitchPoint(x: x, y: y), confidence: pitchConf, source: .simulated), speedKph: nil),
        movement: .init(initial: Measured(movement, confidence: 0.8, source: .simulated), frontFootStrideM: nil,
                        headStability: Measured(head, confidence: 0.8, source: .simulated), headOverBall: nil, balanceAtContact: nil),
        contact: .init(timing: timing.map { Measured($0, confidence: 0.8, source: .simulated) }, point: nil,
                       quality: Measured(.middled, confidence: 0.8, source: .simulated)),
        shot: .init(type: Measured(shot, confidence: 0.8, source: .simulated), directionDeg: nil),
        outcome: nil, overallConfidence: 0.8, reviewState: review)
}

func makeResult(_ deliveries: [Delivery]) throws -> AnalysisResult {
    var r = try fixture("session-nets-pace-rhb")
    r.deliveries = deliveries
    r.context.bowlers = [Bowler(id: "b1", name: nil, type: .pace, arm: .right, angle: .over, nominalSpeedKph: 125)]
    return r
}
