import Testing
import Foundation
@testable import CRContract
@testable import CRDomain

func metricsConfig() throws -> MetricsConfig {
    try loadJSON(MetricsConfig.self, "config/metrics.v1.json")
}

func metricsEvaluator(_ edit: (inout MetricsConfig) -> Void = { _ in }) throws -> SkillMetricEvaluator {
    var config = try metricsConfig()
    edit(&config)
    return SkillMetricEvaluator(config: config, zones: try defaultClassifier())
}

/// A synthetic ball with every input the metrics read. Pass `nil` to leave a field out.
func ball(_ i: Int, x: Double = 0.0, y: Double = 3.0, pitchConf: Double? = 0.9,
          move: InitialMovement? = .forward, head: Double? = 0.8, balance: Double? = 0.8, poseConf: Double = 0.8,
          shot: ShotType? = .coverDrive, shotConf: Double = 0.8, timing: ContactTiming? = .onTime,
          quality: ContactQuality? = .middled, contactConf: Double = 0.8, direction: Double? = nil,
          runs: Int? = nil, runsSource: MeasurementSource = .userLabeled,
          review: ReviewState = .unreviewed) -> Delivery {
    func m<V>(_ v: V?, _ c: Double) -> Measured<V>? { v.map { Measured($0, confidence: c, source: .simulated) } }
    return Delivery(
        id: "d\(i)", index: i, bowlerId: "b1",
        timing: .init(start: Double(i) * 30, release: nil, bounce: nil, contact: nil, end: Double(i) * 30 + 5),
        ball: .init(pitch: pitchConf.map { Measured(PitchPoint(x: x, y: y), confidence: $0, source: .simulated) }, speedKph: nil),
        movement: .init(initial: m(move, poseConf), frontFootStrideM: nil, headStability: m(head, poseConf),
                        headOverBall: nil, balanceAtContact: m(balance, poseConf)),
        contact: .init(timing: m(timing, contactConf), point: nil, quality: m(quality, contactConf)),
        shot: .init(type: m(shot, shotConf), directionDeg: m(direction, 0.8)),
        outcome: runs.map { .init(runs: Measured($0, confidence: 1, source: runsSource), dismissal: nil) },
        overallConfidence: 0.8, reviewState: review)
}

@Suite("Skill metrics")
struct MetricsTests {
    func outcome(_ id: String, _ deliveries: [Delivery],
                 edit: (inout MetricsConfig) -> Void = { _ in }) throws -> SkillMetricOutcome {
        let e = try metricsEvaluator(edit)
        let def = try #require(e.config.definition(id))
        let r = try makeResult(deliveries)
        return try #require(e.evaluate(def, deliveries: r.deliveries.filter { $0.reviewState != .rejected }, in: r))
    }

    func measured(_ id: String, _ deliveries: [Delivery],
                  edit: (inout MetricsConfig) -> Void = { _ in }) throws -> SkillMetricResult {
        let o = try outcome(id, deliveries, edit: edit)
        guard case .measured(let r) = o else {
            Issue.record("expected \(id) to be measured, got \(o)")
            throw CancellationError()
        }
        return r
    }

    func score(_ r: SkillMetricResult) -> Int? {
        if case .score(let s) = r.value { s } else { nil }
    }

    // MARK: Golden fixtures

    @Test func netsSessionMeasuresEverySkillWithSensibleValues() throws {
        let config = try metricsConfig()
        let outcomes = try metricsEvaluator().evaluate(fixture("session-nets-pace-rhb"))
        #expect(outcomes.count == config.metrics.count)
        for o in outcomes {
            guard case .measured(let r) = o else { Issue.record("not measured: \(o)"); continue }
            #expect(r.sampleSize >= config.defaultMinSamples)
            #expect(Set(r.evidenceDeliveryIds).isSubset(of: Set(r.sampleDeliveryIds)))
            #expect(r.sampleDeliveryIds.count == r.sampleSize)
            #expect(!r.howCalculated.contains("{") && !r.observation.contains("{"), "unfilled template in \(r.metricId)")
            #expect(r.howCalculated.contains("\(r.sampleSize)"), "method should quote the real n")
            #expect(!r.drillIds.isEmpty)
            switch r.value {
            case .score(let s):
                #expect((0...100).contains(s))
                #expect(r.howCalculated.contains("\(s)/100"))
                #expect(r.band != nil)
            case .distribution(let buckets):
                #expect(buckets.map(\.percent).reduce(0, +) == 100)
                #expect(buckets.map(\.count).reduce(0, +) == r.sampleSize)
                #expect(r.band == nil)
            }
        }
    }

    @Test func netsSessionGoldenNumbers() throws {
        let results = try metricsEvaluator().measured(fixture("session-nets-pace-rhb"))
        let byId = Dictionary(uniqueKeysWithValues: results.map { ($0.metricId, $0) })
        let footwork = try #require(byId["footwork"])
        // The simulated batter commits forward to back-of-length balls, so footwork isn't perfect.
        #expect(footwork.sampleSize == 84)
        #expect(score(footwork) == 73)
        #expect(footwork.evidenceDeliveryIds.count == 23)
        #expect(footwork.confidence == .medium)

        let selection = try #require(byId["shot_selection"])
        #expect(selection.howCalculated.contains("you left 7 of 23 outside off"))
        #expect(selection.howCalculated.contains("you played at 34 of 34 on the stumps"))

        // Runs: the fixture has user-labelled runs on its confirmed balls.
        let attack = try #require(byId["attack"])
        #expect(attack.labelledRuns != nil)
        #expect(attack.observation.contains("You labelled runs on"))
    }

    @Test func broadcastClipsReportPitchMetricsAsNotMeasurable() throws {
        let outcomes = try metricsEvaluator().evaluate(fixture("session-broadcast-partial"))
        let byId = Dictionary(uniqueKeysWithValues: outcomes.compactMap { o in o.metricId.map { ($0, o) } })
        for id in ["footwork", "shot_selection"] {
            guard case .notMeasurable(_, let missing) = byId[id] else { Issue.record("\(id): \(String(describing: byId[id]))"); continue }
            #expect(missing.contains(.pitchLocation))
        }
        // Pose-based metrics don't need the pitch and are still reported.
        for id in ["head_stability", "balance", "contact_quality"] {
            guard case .measured = byId[id] else { Issue.record("\(id) should be measured"); continue }
        }
    }

    @Test func insufficientSessionReportsNothing() throws {
        let outcomes = try metricsEvaluator().evaluate(fixture("session-insufficient-data"))
        #expect(outcomes == [.insufficientSession(have: 4, need: 12)])
    }

    @Test func lowConfidenceFootageDoesNotInventScores() throws {
        // Pitch confidence here is 0.25–0.55 and most pose values are below 0.6.
        let outcomes = try metricsEvaluator().evaluate(fixture("session-handheld-low-confidence"))
        for o in outcomes {
            if case .measured(let r) = o {
                #expect(r.metricId != "footwork" && r.metricId != "shot_selection")
                #expect(r.excludedCount > 0)
                #expect(r.howCalculated.contains("left out"))
                #expect(r.confidence == .low)
            }
        }
        #expect(outcomes.contains { if case .notMeasurable("footwork", let m) = $0 { m.contains(.pitchLocation) } else { false } })
    }

    @Test func thereIsNoOverallScore() throws {
        let config = try metricsConfig()
        let ids = config.metrics.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(!ids.contains { $0.contains("overall") || $0.contains("total") })
    }

    // MARK: Synthetic

    /// 6 full balls met going forward, 4 short balls also met going forward.
    func footworkSession() -> [Delivery] {
        (1...6).map { ball($0, y: 3.0, move: .forward) } + (7...10).map { ball($0, y: 10.0, move: .forward) }
    }

    @Test func footworkScoresMovementAgainstLength() throws {
        let r = try measured("footwork", footworkSession())
        #expect(score(r) == 60)
        #expect(r.sampleSize == 10)
        #expect(r.evidenceDeliveryIds == ["d7", "d8", "d9", "d10"])
        #expect(r.evidenceTitle == "Feet didn't suit the length")
        #expect(r.howCalculated.contains("6 ÷ 10 = 60/100"))
        #expect(r.band == .steady)
        #expect(r.confidence == .medium)
    }

    @Test func goingBackToShortBallsCounts() throws {
        let ds = (1...6).map { ball($0, y: 3.0, move: .forward) } + (7...10).map { ball($0, y: 10.0, move: .back) }
        let r = try measured("footwork", ds)
        #expect(score(r) == 100)
        #expect(r.band == .strong)
        // Nothing fell short, so the reel plays every counted ball.
        #expect(r.evidenceDeliveryIds.count == 10)
    }

    @Test func minimumSampleIsEnforced() throws {
        let ds = Array(footworkSession().prefix(7))
        #expect(try outcome("footwork", ds) == .insufficientSample(metricId: "footwork", have: 7, need: 8, missing: []))
    }

    @Test func minimumSampleIsConfigurable() throws {
        let ds = Array(footworkSession().prefix(5))
        let r = try measured("footwork", ds) { $0.defaultMinSamples = 5 }
        #expect(r.sampleSize == 5)
        let perMetric = try outcome("footwork", footworkSession()) { c in
            c.metrics = c.metrics.map { var d = $0; if d.id == "footwork" { d.minSamples = 11 }; return d }
        }
        #expect(perMetric == .insufficientSample(metricId: "footwork", have: 10, need: 11, missing: []))
    }

    @Test func lowConfidenceMeasurementsAreExcluded() throws {
        var ds = footworkSession()
        for i in 0..<2 { ds[i] = ball(i + 1, y: 3.0, pitchConf: 0.4) }
        ds.append(ball(11, move: .forward, poseConf: 0.3))
        let r = try measured("footwork", ds)
        #expect(r.sampleSize == 8)
        #expect(!r.sampleDeliveryIds.contains("d1") && !r.sampleDeliveryIds.contains("d11"))
        #expect(r.excludedCount == 3)
        #expect(r.howCalculated.contains("3 other balls were left out"))
    }

    @Test func confidenceFloorIsConfigurable() throws {
        var ds = footworkSession()
        for i in 0..<2 { ds[i] = ball(i + 1, y: 3.0, pitchConf: 0.4) }
        let r = try measured("footwork", ds) { $0.defaultMinConfidence = 0.3 }
        #expect(r.sampleSize == 10)
        #expect(r.howCalculated.contains("at least 30% confidence"))
    }

    @Test func rejectedDeliveriesNeverCount() throws {
        var ds = (1...14).map { ball($0, y: 3.0, move: .forward) }
        ds[0].reviewState = .rejected
        ds[1].reviewState = .rejected
        let results = try metricsEvaluator().measured(makeResult(ds))
        let footwork = try #require(results.first { $0.metricId == "footwork" })
        #expect(footwork.sampleSize == 12)
        #expect(!footwork.sampleDeliveryIds.contains("d1"))

        ds[2].reviewState = .rejected
        #expect(try metricsEvaluator().evaluate(makeResult(ds)) == [.insufficientSession(have: 11, need: 12)])
    }

    @Test func missingInputsAreNamed() throws {
        let ds = (1...10).map { ball($0, pitchConf: nil, move: nil) }
        #expect(try outcome("footwork", ds) == .notMeasurable(metricId: "footwork", missing: [.pitchLocation, .initialMovement]))
        #expect(try outcome("scoring_zones", ds) == .notMeasurable(metricId: "scoring_zones", missing: [.shotDirection]))
        // Head stability doesn't need the pitch.
        #expect(score(try measured("head_stability", ds)) == 100)
    }

    @Test func everyRequirementHasAFixHint() throws {
        let config = try metricsConfig()
        for r in AnalysisRequirement.allCases {
            #expect(config.hint(for: r)?.isEmpty == false, "no fix hint for \(r)")
        }
    }

    @Test func headAndBalanceThresholdsComeFromConfig() throws {
        let ds = (1...10).map { ball($0, head: $0 <= 4 ? 0.9 : 0.6, balance: 0.7) }
        let head = try measured("head_stability", ds)
        #expect(score(head) == 40)
        #expect(head.howCalculated.contains("(0.75 or more)"))
        let lenient = try measured("head_stability", ds) { c in
            c.metrics = c.metrics.map { var d = $0; if d.id == "head_stability" { d.params.threshold = 0.5 }; return d }
        }
        #expect(score(lenient) == 100)
        #expect(score(try measured("balance", ds)) == 0)
    }

    @Test func contactQualityIgnoresLeavesAndNeedsOnTimeAndMiddled() throws {
        let played = (1...8).map { ball($0, timing: $0 <= 6 ? .onTime : .late, quality: .middled) }
        let leaves = (9...12).map { ball($0, shot: .leave, timing: nil, quality: .noContact) }
        let r = try measured("contact_quality", played + leaves)
        #expect(r.sampleSize == 8)
        #expect(score(r) == 75)
        #expect(r.excludedCount == 0)
    }

    @Test func shotSelectionRewardsLeavesOutsideOffAndPlaysAtTheStumps() throws {
        let outsideOff = (1...6).map { ball($0, x: 0.4, y: 5.5, shot: $0 <= 4 ? .leave : .coverDrive) }
        let onStumps = (7...10).map { ball($0, x: 0.0, y: 5.5, shot: $0 == 7 ? .leave : .forwardDefence) }
        let downLeg = [ball(11, x: -0.4, y: 5.5, shot: .glance)]
        let r = try measured("shot_selection", outsideOff + onStumps + downLeg)
        #expect(r.sampleSize == 10)          // the ball down leg isn't a clear decision
        #expect(score(r) == 70)
        #expect(Set(r.evidenceDeliveryIds) == ["d5", "d6", "d7"])
        #expect(r.howCalculated.contains("you left 4 of 6 outside off; you played at 3 of 4 on the stumps"))
    }

    @Test func shotSelectionOnlyMentionsGroupsWithBalls() throws {
        let onStumps = (1...8).map { ball($0, x: 0.0, y: 5.5, shot: .forwardDefence) }
        let r = try measured("shot_selection", onStumps)
        #expect(!r.howCalculated.contains("outside off;"))
        #expect(r.howCalculated.contains("you played at 8 of 8 on the stumps"))
    }

    @Test func defenceCountsOnlyDefensiveShots() throws {
        let defence = (1...8).map { ball($0, shot: $0 <= 4 ? .forwardDefence : .backDefence,
                                        quality: $0 <= 6 ? .middled : ($0 == 7 ? .thinEdge : .pads)) }
        let drives = (9...12).map { ball($0, shot: .coverDrive, quality: .beaten) }
        let r = try measured("defence", defence + drives)
        #expect(r.sampleSize == 8)
        #expect(score(r) == 75)
        #expect(r.evidenceDeliveryIds == ["d7", "d8"])
    }

    @Test func attackUsesOnlyUserLabelledRuns() throws {
        let labelled = (1...5).map { ball($0, shot: .coverDrive, runs: 4) }
        let simulatedRuns = (6...8).map { ball($0, shot: .pull, runs: 6, runsSource: .simulated) }
        let r = try measured("attack", labelled + simulatedRuns)
        #expect(r.labelledRuns == LabelledRuns(balls: 5, runs: 20))
        #expect(r.observation.contains("You labelled runs on 5 of these shots: 20 in all."))
        #expect(score(r) == 100)   // runs never change the score

        let unlabelled = try measured("attack", simulatedRuns + (9...13).map { ball($0) })
        #expect(unlabelled.labelledRuns == nil)
        #expect(unlabelled.observation.contains("Label runs in the Review Deck"))
    }

    @Test func scoringZonesIsADistributionNotAScore() throws {
        let dirs: [Double] = [60, 80, 95, 45, 10, -5, -70, -40, 30, 0]
        let ds = dirs.enumerated().map { ball($0.offset + 1, shot: .coverDrive, direction: $0.element, runs: 2) }
            + [ball(11, shot: .forwardDefence, direction: 0)]   // defensive shots aren't scoring shots
        let r = try measured("scoring_zones", ds)
        guard case .distribution(let b) = r.value else { Issue.record("expected distribution"); return }
        #expect(r.band == nil)
        #expect(r.sampleSize == 10)
        #expect(b.map(\.direction) == [.off, .straight, .leg])
        #expect(b.map(\.count) == [5, 3, 2])
        #expect(b.map(\.percent) == [50, 30, 20])
        #expect(b.map(\.labelledRuns) == [10, 6, 4])
        #expect(r.observation.contains("spread around"))
        #expect(r.evidenceDeliveryIds.count == 10)
        #expect(!r.howCalculated.contains("/100"))
    }

    @Test func concentratedScoringIsCalledOut() throws {
        let ds = (1...10).map { ball($0, shot: .cut, direction: $0 <= 7 ? 80 : -60) }
        let r = try measured("scoring_zones", ds)
        #expect(r.observation.contains("Most of your attacking shots went to the off side (70%)"))
    }

    @Test func distributionPercentagesAlwaysAddUpTo100() {
        for (a, b, c) in [(1, 1, 1), (2, 2, 3), (5, 0, 0), (7, 3, 1)] {
            let dirs = Array(repeating: 60.0, count: a) + Array(repeating: 0.0, count: b) + Array(repeating: -60.0, count: c)
            let ds = dirs.enumerated().map { ball($0.offset + 1, direction: $0.element) }
            let r = try? measured("scoring_zones", ds) { $0.defaultMinSamples = 1 }
            if case .distribution(let buckets)? = r?.value {
                #expect(buckets.map(\.percent).reduce(0, +) == 100)
            } else {
                Issue.record("expected distribution for \(a),\(b),\(c)")
            }
        }
    }

    @Test func unknownMetricKindsAreSkipped() throws {
        var config = try metricsConfig()
        let json = """
        {"id":"future","title":"Future","category":"X","kind":"SOMETHING_NEW","params":{},"drillIds":[],
         "copy":{"howCalculated":"","observation":{},"evidence":""}}
        """
        config.metrics.append(try JSONDecoder().decode(MetricDefinition.self, from: Data(json.utf8)))
        #expect(config.metrics.last?.kind == .unknown)
        let e = SkillMetricEvaluator(config: config, zones: try defaultClassifier())
        let outcomes = e.evaluate(try fixture("session-nets-pace-rhb"))
        #expect(outcomes.count == config.metrics.count - 1)
        #expect(!outcomes.contains { $0.metricId == "future" })
    }
}
