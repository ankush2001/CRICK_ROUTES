import Testing
import Foundation
@testable import CRContract
@testable import CRDomain

@Suite("Session setup decoding")
struct SessionSetupCodingTests {
    /// A session file written before batter linking existed (field set of the first release).
    let legacyJSON = """
    {"mode":"NETS","battingHand":"LEFT","cameraPosition":"SIDE_ON_OFF","onTripod":true,
     "bowlers":[{"id":"bwl_1","type":"PACE","arm":"RIGHT","angle":"OVER"}]}
    """

    @Test func legacySessionWithoutBatterStillDecodes() throws {
        let setup = try JSONDecoder().decode(SessionSetup.self, from: Data(legacyJSON.utf8))
        #expect(setup.batterID == nil)
        #expect(setup.battingHand == .left)
        #expect(setup.mode == .nets)
        #expect(setup.cameraPosition == .sideOnOff)
        #expect(setup.onTripod)
        #expect(setup.bowlers.map(\.id) == ["bwl_1"])
    }

    @Test func batterRoundTrips() throws {
        var setup = SessionSetup(battingHand: .right)
        setup.batterID = "p_42"
        let data = try JSONEncoder().encode(setup)
        let back = try JSONDecoder().decode(SessionSetup.self, from: data)
        #expect(back == setup)
        #expect(back.batterID == "p_42")
    }

    @Test func unsetBatterIsOmittedFromJSON() throws {
        let json = String(decoding: try JSONEncoder().encode(SessionSetup(battingHand: .right)), as: UTF8.self)
        #expect(!json.contains("batterID"))
    }

    @Test func emptyOrNullBatterMeansNotSet() throws {
        for extra in [#","batterID":"""#, #","batterID":null"#] {
            let json = legacyJSON.replacingOccurrences(of: "}]}", with: "}]\(extra)}")
            let setup = try JSONDecoder().decode(SessionSetup.self, from: Data(json.utf8))
            #expect(setup.batterID == nil)
        }
    }

    @Test func defaultBattingHandComesFromTheStoredSetting() {
        #expect(SessionSetup.defaultBattingHand(stored: nil) == .right)
        #expect(SessionSetup.defaultBattingHand(stored: "LEFT") == .left)
        #expect(SessionSetup.defaultBattingHand(stored: "RIGHT") == .right)
        // "Unknown" or unreadable values fall back rather than start an analysis unset.
        #expect(SessionSetup.defaultBattingHand(stored: "UNKNOWN") == .right)
        #expect(SessionSetup.defaultBattingHand(stored: "sideways") == .right)
        #expect(SessionSetup().battingHand == .right)
    }

    @Test func missingFieldsFallBackInsteadOfFailing() throws {
        let setup = try JSONDecoder().decode(SessionSetup.self, from: Data("{}".utf8))
        #expect(setup.mode == .nets)
        #expect(setup.battingHand == .unknown)
        #expect(setup.bowlers.isEmpty)
        #expect(setup.batterID == nil)
    }
}

@Suite("Linking sessions to players")
struct SessionLinkTests {
    func s(_ id: String, day: Int, batter: String? = nil, example: Bool = false, analysed: Bool = true) -> LinkableSession {
        LinkableSession(id: id, date: Date(timeIntervalSince1970: Double(day) * 86_400), batterID: batter,
                        isExample: example, isAnalysed: analysed)
    }

    @Test func playerSessionsAreExplicitLinksOnlyNewestFirst() {
        let all = [
            s("a", day: 1, batter: "p1"),
            s("b", day: 3, batter: "p1"),
            s("c", day: 2, batter: "p2"),
            s("d", day: 4),                                  // unset: not guessed
            s("e", day: 5, batter: "p1", analysed: false),   // failed / unfinished
            s("f", day: 6, batter: "p1", example: true),     // examples never link
        ]
        #expect(SessionLinks.sessions(for: "p1", in: all).map(\.id) == ["b", "a"])
        #expect(SessionLinks.sessions(for: "p2", in: all).map(\.id) == ["c"])
        #expect(SessionLinks.sessions(for: "p3", in: all).isEmpty)
    }

    @Test func meScopeWithoutLinkKeepsAllOwnSessions() {
        #expect(SessionLinks.countsAsMine(s("a", day: 1), meLinkedPlayerID: nil))
        #expect(SessionLinks.countsAsMine(s("a", day: 1, batter: "p2"), meLinkedPlayerID: nil))
        #expect(!SessionLinks.countsAsMine(s("a", day: 1, example: true), meLinkedPlayerID: nil))
    }

    @Test func meScopeWithLinkKeepsMineAndUnsetDropsOthers() {
        #expect(SessionLinks.countsAsMine(s("a", day: 1, batter: "me"), meLinkedPlayerID: "me"))
        #expect(SessionLinks.countsAsMine(s("a", day: 1), meLinkedPlayerID: "me"))
        #expect(!SessionLinks.countsAsMine(s("a", day: 1, batter: "p2"), meLinkedPlayerID: "me"))
        #expect(!SessionLinks.countsAsMine(s("a", day: 1, batter: "me", example: true), meLinkedPlayerID: "me"))
    }

    @Test func defaultBatterIsMeOnlyWhileOnRoster() {
        #expect(SessionLinks.defaultBatter(meLinkedPlayerID: "me", roster: ["me", "p2"]) == "me")
        #expect(SessionLinks.defaultBatter(meLinkedPlayerID: "me", roster: ["p2"]) == nil)
        #expect(SessionLinks.defaultBatter(meLinkedPlayerID: nil, roster: ["p2"]) == nil)
    }

    @Test func searchMatchesAnyPartOfTheName() {
        let names = ["Sam Carter", "Aarav Shah", "Zoë Müller"]
        #expect(SessionLinks.search(names, query: "", name: { $0 }) == names)
        #expect(SessionLinks.search(names, query: "  ", name: { $0 }) == names)
        #expect(SessionLinks.search(names, query: "sha", name: { $0 }) == ["Aarav Shah"])
        #expect(SessionLinks.search(names, query: "zoe mu", name: { $0 }) == ["Zoë Müller"])
        #expect(SessionLinks.search(names, query: "xyz", name: { $0 }).isEmpty)
    }
}

@Suite("Skill highlights for a player profile")
struct SkillHighlightTests {
    func measured(_ id: String, _ score: Int, n: Int, _ c: ConfidenceLevel) -> SkillMetricOutcome {
        .measured(SkillMetricResult(
            metricId: id, title: id, category: "c", value: .score(score), band: nil, sampleSize: n,
            meanConfidence: 0.8, confidence: c, howCalculated: "", observation: "", sampleDeliveryIds: [],
            evidenceDeliveryIds: [], evidenceTitle: "", excludedCount: 0, labelledRuns: nil, drillIds: []))
    }

    @Test func trustedSkillsLeadThenScoreThenSample() {
        let outcomes: [SkillMetricOutcome] = [
            measured("low_but_high_score", 95, n: 30, .low),
            measured("medium_70", 70, n: 12, .medium),
            measured("high_80", 80, n: 20, .high),
            measured("medium_70_bigger", 70, n: 25, .medium),
            .notMeasurable(metricId: "head", missing: []),
            .insufficientSample(metricId: "leave", have: 2, need: 8, missing: []),
        ]
        let top = SkillHighlights.top(outcomes)
        #expect(top.map(\.metricId) == ["high_80", "medium_70_bigger", "medium_70"])
    }

    @Test func lowConfidenceFillsInWhenNothingElse() {
        let top = SkillHighlights.top([measured("a", 50, n: 9, .low)], limit: 3)
        #expect(top.map(\.metricId) == ["a"])
    }

    @Test func distributionsAndThinSessionsGiveNothing() {
        let dist = SkillMetricOutcome.measured(SkillMetricResult(
            metricId: "zones", title: "Zones", category: "c", value: .distribution([]), band: nil, sampleSize: 20,
            meanConfidence: 0.8, confidence: .high, howCalculated: "", observation: "", sampleDeliveryIds: [],
            evidenceDeliveryIds: [], evidenceTitle: "", excludedCount: 0, labelledRuns: nil, drillIds: []))
        #expect(SkillHighlights.top([dist]).isEmpty)
        #expect(SkillHighlights.top([.insufficientSession(have: 2, need: 6)]).isEmpty)
    }

    @Test func realFixtureGivesAtMostThreeMeasuredScores() throws {
        let config = try loadJSON(MetricsConfig.self, "config/metrics.v1.json")
        let evaluator = SkillMetricEvaluator(config: config, zones: try defaultClassifier())
        let top = SkillHighlights.top(evaluator.evaluate(try fixture("session-nets-pace-rhb")))
        #expect(!top.isEmpty && top.count <= 3)
        for r in top {
            guard case .score = r.value else { Issue.record("not a score"); continue }
            #expect(r.sampleSize > 0)
        }
    }
}

@Suite("Progress wording perspective")
struct ProgressPerspectiveTests {
    func snap(_ i: Int, example: Bool, score: Int) -> ProgressSnapshot {
        ProgressSnapshot(
            session: ProgressSession(id: "s\(i)", date: Date(timeIntervalSince1970: Double(i) * 86_400),
                                     title: "S\(i)", isSimulated: true, isExample: example),
            readings: [SkillReading(metricId: "footwork", score: score, sampleSize: 20, confidence: .high)],
            patterns: [])
    }

    func footwork() throws -> [MetricDefinition] {
        let config = try loadJSON(MetricsConfig.self, "config/metrics.v1.json")
        return [try #require(config.definition("footwork"))]
    }

    @Test func examplesSayTheFirstNotYourFirst() throws {
        let trends = ProgressBuilder.trends(from: [snap(1, example: true, score: 60), snap(2, example: true, score: 66)],
                                            metrics: try footwork())
        #expect(trends.first?.detail == "Up 6 points from the first to the latest measured session.")
    }

    @Test func ownSessionsKeepYour() throws {
        let trends = ProgressBuilder.trends(from: [snap(1, example: false, score: 60), snap(2, example: false, score: 60)],
                                            metrics: try footwork())
        #expect(trends.first?.detail == "Level between your first and latest measured sessions.")
    }

    @Test func explicitNeutralForAnotherPlayer() throws {
        let trends = ProgressBuilder.trends(from: [snap(1, example: false, score: 70), snap(2, example: false, score: 69)],
                                            metrics: try footwork(), perspective: .neutral)
        #expect(trends.first?.detail == "Down 1 point from the first to the latest measured session.")
    }
}
