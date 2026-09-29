import Testing
@testable import CRContract
@testable import CRDomain

@Suite("Pattern detection")
struct PatternTests {
    // MARK: Against the golden fixtures

    @Test func findsTheSimulatedBattersBuiltInFocusAreas() throws {
        let insights = try defaultEvaluator().insights(for: fixture("session-nets-pace-rhb"))
        let ids = Set(insights.map(\.ruleId))
        #expect(ids.contains("back_of_length_forward_commitment"))
        for insight in insights {
            #expect(insight.stats.sampleSize >= 8)
            #expect(insight.evidenceDeliveryIds.count == insight.stats.hits)
            #expect(Set(insight.evidenceDeliveryIds).isSubset(of: Set(insight.scopeDeliveryIds)))
            #expect(!insight.observation.contains("{"), "unfilled template: \(insight.observation)")
        }
    }

    @Test func focusAreasSortBeforeStrengths() throws {
        let insights = try defaultEvaluator().insights(for: fixture("session-nets-mixed-rhb"))
        if let firstStrength = insights.firstIndex(where: { $0.kind == .strength }) {
            #expect(insights[firstStrength...].allSatisfy { $0.kind == .strength })
        }
    }

    @Test func broadcastSessionReportsPitchRulesAsNotMeasurable() throws {
        let outcomes = try defaultEvaluator().evaluate(fixture("session-broadcast-partial"))
        let notMeasurable = outcomes.compactMap { o -> Set<AnalysisRequirement>? in
            if case .notMeasurable(_, let missing) = o { missing } else { nil }
        }
        // 24 balls ≥ session minimum, but every zone-scoped rule lacks pitch data.
        #expect(!notMeasurable.isEmpty)
        #expect(notMeasurable.allSatisfy { $0.contains(.pitchLocation) })
        #expect(outcomes.allSatisfy { if case .detected = $0 { false } else { true } })
    }

    @Test func insufficientSessionReportsNothing() throws {
        let outcomes = try defaultEvaluator().evaluate(fixture("session-insufficient-data"))
        #expect(outcomes == [.insufficientSession(have: 4, need: 12)])
    }

    @Test func lowConfidenceSessionDoesNotInventPatterns() throws {
        // Pitch confidence in this fixture is 0.25–0.55, below every rule's 0.6 floor.
        let outcomes = try defaultEvaluator().evaluate(fixture("session-handheld-low-confidence"))
        #expect(outcomes.allSatisfy { if case .detected = $0 { false } else { true } })
        #expect(outcomes.contains { if case .notMeasurable(_, let m) = $0 { m.contains(.pitchLocation) } else { false } })
    }

    // MARK: Rule mechanics on synthetic data

    /// 10 good-length off-stump balls, 6 of them late; 10 full balls, 1 late.
    func channelSession(lateInChannel: Int = 6, channelCount: Int = 10) -> [Delivery] {
        let channel = (0..<channelCount).map { i in
            makeDelivery(i + 1, x: 0.3, y: 5.5, timing: i < lateInChannel ? .late : .onTime)
        }
        let other = (0..<10).map { i in
            makeDelivery(channelCount + i + 1, x: 0.0, y: 3.0, timing: i == 0 ? .late : .onTime)
        }
        return channel + other
    }

    func outcome(_ ruleId: String, _ deliveries: [Delivery]) throws -> PatternOutcome {
        let e = try defaultEvaluator()
        let rule = try #require(e.config.rules.first { $0.id == ruleId })
        let r = try makeResult(deliveries)
        return e.evaluate(rule, deliveries: r.deliveries, in: r)
    }

    @Test func detectsLateContactWithBaselineLift() throws {
        guard case .detected(let i) = try outcome("offstump_good_length_late_contact", channelSession()) else {
            Issue.record("expected detection"); return
        }
        #expect(i.stats.sampleSize == 10)
        #expect(i.stats.hits == 6)
        #expect(i.stats.baselineRate == 0.1)
        #expect(i.observation.contains("Across 10 good-length balls"))
        #expect(i.observation.contains("6 (60%)"))
        #expect(i.observation.contains("10% on other balls"))
        #expect(i.confidence == .medium)
    }

    @Test func neverDetectsFromTooFewBalls() throws {
        let o = try outcome("offstump_good_length_late_contact", channelSession(lateInChannel: 5, channelCount: 5))
        #expect(o == .insufficientSample(ruleId: "offstump_good_length_late_contact", have: 5, need: 8))
    }

    @Test func noDetectionWhenPatternIsEverywhere() throws {
        // Late 60% in channel but also 60% elsewhere → not specific to the channel.
        var ds = channelSession()
        for i in 10..<16 { ds[i] = makeDelivery(i + 1, x: 0.0, y: 3.0, timing: .late) }
        guard case .notDetected(_, let s) = try outcome("offstump_good_length_late_contact", ds) else {
            Issue.record("expected notDetected"); return
        }
        #expect(s.baselineRate == 0.6)
    }

    @Test func lowConfidenceBallsAreExcluded() throws {
        var ds = channelSession()
        for i in 0..<6 { ds[i] = makeDelivery(i + 1, x: 0.3, y: 5.5, pitchConf: 0.4, timing: .late) }
        // Only 4 confident channel balls remain.
        #expect(try outcome("offstump_good_length_late_contact", ds)
                == .insufficientSample(ruleId: "offstump_good_length_late_contact", have: 4, need: 8))
    }

    @Test func rejectedBallsAreIgnored() throws {
        let ds = (1...12).map { makeDelivery($0, review: $0 <= 3 ? .rejected : .unreviewed) }
        let outcomes = try defaultEvaluator().evaluate(makeResult(ds))
        #expect(outcomes == [.insufficientSession(have: 9, need: 12)])
    }

    @Test func leavesAreNotCountedAsLateContact() throws {
        // Leaves have no contact timing, so they drop out of the "balls you played" population.
        var ds = channelSession()
        for i in 0..<4 { ds[i] = makeDelivery(i + 1, x: 0.3, y: 5.5, timing: nil, shot: .leave) }
        guard case .insufficientSample(_, let have, _) = try outcome("offstump_good_length_late_contact", ds) else {
            Issue.record("expected insufficientSample"); return
        }
        #expect(have == 6)
    }

    @Test func templateFill() {
        let s = PatternStats(sampleSize: 18, hits: 7, rate: 7.0 / 18, baselineSampleSize: 30, baselineRate: 0.2, meanConfidence: 0.8)
        #expect(PatternEvaluator.fill("{hits}/{n} = {rate}% vs {baseline}%", s) == "7/18 = 39% vs 20%")
    }

    @Test func shotIntentMapping() {
        #expect(ShotType.leave.intent == .leave)
        #expect(ShotType.backDefence.intent == .defend)
        #expect(ShotType.pull.intent == .attack)
        #expect(ShotType.unknown.intent == nil)
    }
}
