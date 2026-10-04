import Foundation
import Testing
@testable import CRScoring

/// Box cricket and house rules (Cycle 2 #6, contract v0.4).

/// Strikers `a1…aN` v Titans `b1…bN` under `rules`, Strikers batting: a1 on strike, a2 at the
/// other end, b1 bowling.
func houseMatch(_ rules: HouseRules, players: Int = 4, overs: Int = 2, maxOversPerBowler: Int? = nil,
                format: MatchFormat = .box) throws -> Match {
    var m = makeMatch(overs: overs, players: players, maxOversPerBowler: maxOversPerBowler)
    m.config.format = format
    m.config.houseRules = rules
    try m.play(.toss(winner: strikers, decision: .bat),
               .startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
    return m
}

@Suite("House rules: last man standing")
struct LastManStandingTests {
    @Test func theLastBatterBatsAloneAndKeepsStrike() throws {
        // 3 a side: with last man standing the side is all out at 3 wickets, not 2.
        var m = try houseMatch(HouseRules(lastManStanding: true), players: 3, overs: 3)
        try m.balls(.out(.bowled, "a1"))
        try m.play(.newBatter("a3"))
        try m.balls(.out(.bowled, "a3"))
        // Nobody left to bat: a2 bats on alone, on strike, with no new-batter prompt.
        #expect(m.s.prompt == nil)
        #expect(m.s.lastManStanding)
        #expect(m.s.striker == "a2" && m.s.nonStriker == nil)
        #expect(m.s.yetToBat.isEmpty)
        #expect(!m.inn.isComplete && m.inn.wickets == 2)

        // Odd runs don't change strike; there is nobody to swap with.
        try m.balls(.runs(1), .runs(3), .byes(1))
        #expect(m.s.striker == "a2" && m.s.nonStriker == nil)
        // The end of the over doesn't either (2 dots + 3 above + 1 = 6 balls).
        try m.balls(.dot)
        #expect(m.s.prompt == .newBowler)
        try m.play(.newBowler("b2"))
        #expect(m.s.striker == "a2")
        #expect(m.inn.batter("a2")?.runs == 4 && m.inn.batter("a2")?.balls == 4)
        // A manual swap makes no sense alone.
        #expect(m.error(.swapStrike) == .notExpected(.swapStrike))

        // The third wicket ends the innings: all 3 out.
        try m.balls(.out(.caught, "a2"))
        #expect(m.inn.isComplete && m.inn.wickets == 3)
        #expect(m.s.prompt == .openers)
    }

    @Test func aRunOutOfTheNonStrikerLeavesTheStrikerAlone() throws {
        var m = try houseMatch(HouseRules(lastManStanding: true), players: 2, overs: 2)
        // 2 a side: the first wicket leaves one batter, who bats on alone wherever they ended.
        try m.balls(BallEvent(batRuns: 1, wicket: Wicket(kind: .runOut, batter: "a1")))
        #expect(m.s.lastManStanding && m.s.striker == "a2" && m.s.nonStriker == nil)
        #expect(m.inn.batter("a1")?.runs == 1)
    }

    @Test func withoutTheRuleTheSideIsAllOutWithOneBatterLeft() throws {
        var m = try houseMatch(HouseRules(), players: 3, overs: 3, format: .custom)
        try m.balls(.out(.bowled, "a1"))
        try m.play(.newBatter("a3"))
        try m.balls(.out(.bowled, "a3"))
        #expect(m.inn.isComplete && m.inn.wickets == 2)
        #expect(!m.s.lastManStanding)
    }

    @Test func theChaseIsWonByTheWicketsTheLastManCouldStillLose() throws {
        var m = try houseMatch(HouseRules(lastManStanding: true), players: 2, overs: 1)
        try m.balls(.runs(2), .dot, .dot, .dot, .dot, .dot)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        try m.balls(.out(.bowled, "b1"), .four)
        // 2 a side with last man standing: 2 wickets to lose, 1 lost.
        #expect(m.s.result == .wonByWickets(team: titans, wickets: 1, ballsRemaining: 4))
    }
}

@Suite("House rules: walls and roof")
struct WallRunsTests {
    static let rules = HouseRules(sideWall: .runs(1), backWall: .runs(2), roof: .out)

    @Test func wallHitsScoreFixedRunsWithoutChangingStrike() throws {
        var m = try houseMatch(Self.rules)
        let side = try #require(m.config.wallBall(.sideWall, striker: "a1"))
        #expect(side == BallEvent(batRuns: 1, wall: .sideWall))
        try m.balls(side)
        // One run to the striker and the team, and it wasn't run: a1 keeps strike.
        #expect(m.inn.runs == 1 && m.inn.batter("a1")?.runs == 1 && m.inn.batter("a1")?.balls == 1)
        #expect(m.s.striker == "a1")
        #expect(m.inn.batter("a1")?.fours == 0)
        try m.balls(try #require(m.config.wallBall(.backWall, striker: "a1")))
        #expect(m.inn.runs == 3 && m.inn.bowler("b1")?.runsConceded == 3 && m.s.striker == "a1")
        #expect(m.inn.overs[0].balls.map(\.wall) == [.sideWall, .backWall])
    }

    @Test func theRoofIsOutCaughtCreditedToTheBowler() throws {
        var m = try houseMatch(Self.rules)
        let roof = try #require(m.config.wallBall(.roof, striker: "a1"))
        #expect(roof.wicket == Wicket(kind: .caught, batter: "a1") && roof.batRuns == 0 && roof.wall == .roof)
        try m.balls(roof)
        #expect(m.inn.wickets == 1 && m.inn.batter("a1")?.dismissal?.kind == .caught)
        #expect(m.inn.batter("a1")?.dismissedBy == "b1" && m.inn.bowler("b1")?.wickets == 1)
        #expect(m.s.prompt == .newBatter)
    }

    @Test func wallBallsMustMatchTheRules() throws {
        var m = try houseMatch(Self.rules)
        func rejected(_ ball: BallEvent) -> String? {
            if case let .invalidBall(reason)? = m.error(.ball(ball)) { return reason }
            return nil
        }
        #expect(rejected(BallEvent(batRuns: 2, wall: .sideWall)) == "The side wall is worth 1 run in this match")
        #expect(rejected(BallEvent(batRuns: 0, wall: .roof)) == "Hitting the roof is out caught in this match")
        #expect(rejected(BallEvent(extra: .wide, wall: .sideWall)) == "A wide can't be a side wall hit")
        #expect(rejected(BallEvent(batRuns: 1, wicket: Wicket(kind: .runOut, batter: "a1"), wall: .sideWall)) == "A side wall hit can't be out here")
        // No rule for it in this match.
        var plain = try houseMatch(HouseRules(lastManStanding: true))
        #expect(plain.error(.ball(BallEvent(batRuns: 1, wall: .sideWall))) == .invalidBall("This match has no rule for the side wall"))
        #expect(plain.config.wallBall(.sideWall, striker: "a1") == nil)
        #expect(m.events.count == 2)
    }

    @Test func aWallHitOffANoBallScoresAndIsNeverOut() throws {
        var m = try houseMatch(Self.rules)
        try m.balls(BallEvent(batRuns: 2, extra: .noBall, wall: .backWall), BallEvent(extra: .noBall, wall: .roof))
        #expect(m.inn.runs == 4 && m.inn.wickets == 0 && m.inn.batter("a1")?.runs == 2)
    }

    @Test func editingAPastBallToAndFromAWallHit() throws {
        var m = try houseMatch(Self.rules)
        try m.balls(.dot, .runs(1), .dot)
        // The second ball really hit the back wall: 2 runs, not run, so a1 faced the third ball.
        try m.correct(.ball(target: 3, ball: BallEvent(batRuns: 2, wall: .backWall), striker: nil, bowler: nil, newBatter: nil))
        #expect(m.inn.runs == 2 && m.inn.batter("a1")?.runs == 2)
        #expect(m.deliveries()[1].ball.wall == .backWall && m.deliveries()[1].isEdited)
        // And the first ball hit the roof: out, with a3 in.
        try m.correct(.ball(target: 2, ball: BallEvent(wicket: Wicket(kind: .caught, batter: "a1"), wall: .roof),
                            striker: nil, bowler: nil, newBatter: "a3"))
        #expect(m.inn.wickets == 1 && m.inn.batter("a1")?.dismissal?.kind == .caught)
        #expect(m.changeLog().last?.changes.contains { $0.to.contains("off the roof") } == true)
        // A wall value the rules don't allow is rejected like any illegal ball.
        #expect(throws: ScoringError.invalidCorrection(.invalidBall("The side wall is worth 1 run in this match"))) {
            try m.correct(.ball(target: 4, ball: BallEvent(batRuns: 3, wall: .sideWall), striker: nil, bowler: nil, newBatter: nil))
        }
    }
}

@Suite("House rules: wides, no-balls and free hits")
struct FreeHitTests {
    @Test func theBallAfterANoBallIsAFreeHit() throws {
        var m = try houseMatch(HouseRules(freeHit: true))
        try m.balls(.noBall())
        #expect(m.s.isFreeHit)
        #expect(m.error(.ball(.out(.bowled, "a1"))) == .invalidBall("It's a free hit: only a run out can dismiss the batter"))
        #expect(m.error(.ball(.out(.caught, "a1"))) != nil)
        // A wide keeps the free hit for the next ball.
        try m.balls(.wide())
        #expect(m.s.isFreeHit)
        // A run out still counts on a free hit.
        try m.balls(BallEvent(batRuns: 1, wicket: Wicket(kind: .runOut, batter: "a2")))
        #expect(!m.s.isFreeHit && m.inn.wickets == 1)
    }

    @Test func aFreeHitEndsAfterTheNextLegalBall() throws {
        var m = try houseMatch(HouseRules(freeHit: true))
        try m.balls(.noBall(), .dot)
        #expect(!m.s.isFreeHit)
        try m.balls(.out(.bowled, "a1"))
        #expect(m.inn.wickets == 1)
    }

    @Test func theRoofIsNotOutOnAFreeHit() throws {
        var m = try houseMatch(HouseRules(roof: .out, freeHit: true))
        try m.balls(.noBall())
        let roof = try #require(m.config.wallBall(.roof, striker: "a1", freeHit: m.s.isFreeHit))
        #expect(roof == BallEvent(wall: .roof))
        try m.balls(roof)
        #expect(m.inn.wickets == 0)
    }

    @Test func withoutTheRuleThereIsNoFreeHit() throws {
        var m = try houseMatch(HouseRules(lastManStanding: true))
        try m.balls(.noBall())
        #expect(!m.s.isFreeHit)
        try m.balls(.out(.bowled, "a1"))
        #expect(m.inn.wickets == 1)
    }

    @Test func aNoBallThatIsntReBowledCountsInTheOver() throws {
        var m = try houseMatch(HouseRules(rebowlNoBalls: false))
        m.config.noBallRuns = 2
        try m.balls(.noBall(bat: 1), .dot, .dot, .dot, .dot)
        #expect(m.inn.legalBalls == 5 && m.inn.oversText == "0.5")
        try m.balls(.noBall())
        // Six balls including two no-balls: the over is done.
        #expect(m.s.prompt == .newBowler)
        #expect(m.inn.overs[0].isComplete && m.inn.overs[0].legalBalls == 6 && m.inn.overs[0].balls.count == 6)
        #expect(m.inn.bowler("b1")?.legalBalls == 6 && m.inn.bowler("b1")?.noBalls == 2)
        // Penalties at 2 runs each, plus a1's single.
        #expect(m.inn.runs == 5 && m.inn.extras.noBalls == 4 && m.inn.bowler("b1")?.runsConceded == 5)
    }
}

@Suite("House rules: retire at N runs")
struct RetireAtCapTests {
    @Test func aBatterRetiresNotOutAtTheCap() throws {
        var m = try houseMatch(HouseRules(retireAt: 10), players: 4)
        try m.balls(.six, .four)
        // a1 has 10: retired not out, end vacated, a new batter is asked for.
        #expect(m.inn.batter("a1")?.retiredAtCap == true && m.inn.batter("a1")?.isOut == false)
        #expect(m.inn.wickets == 0 && m.inn.fallOfWickets.isEmpty)
        #expect(m.s.prompt == .newBatter && m.s.yetToBat == ["a3", "a4"])
        try m.play(.newBatter("a3"))
        #expect(m.s.striker == "a3" && m.s.nonStriker == "a2")
    }

    @Test func aRetiredBatterReturnsOnceEveryoneHasBatted() throws {
        var m = try houseMatch(HouseRules(retireAt: 6, retiredCanReturn: true), players: 3, overs: 4)
        try m.balls(.six)
        #expect(m.s.yetToBat == ["a3"])
        // a1 can't come back while a fresh batter is waiting.
        #expect(m.error(.newBatter("a1")) == .notExpected(.newBatter("a1")))
        try m.play(.newBatter("a3"))
        try m.balls(.out(.bowled, "a3"))
        // Nobody fresh left: a1 is offered and returns.
        #expect(m.s.prompt == .newBatter && m.s.yetToBat == ["a1"])
        try m.play(.newBatter("a1"))
        #expect(m.inn.batter("a1")?.retiredAtCap == false)
        // Back in, a1 bats on past the cap (no second retirement).
        try m.dots(4)
        try m.play(.newBowler("b2"))
        // The over ended, so a1 is at the non-striker's end; a2 faces.
        try m.balls(.runs(1), .four)
        #expect(m.inn.batter("a1")?.runs == 10 && m.inn.batter("a1")?.retiredAtCap == false)
        #expect(m.inn.batting.map(\.player) == ["a1", "a2", "a3"])
    }

    @Test func withoutReturnsTheInningsEndsWhenNobodyIsLeft() throws {
        var m = try houseMatch(HouseRules(retireAt: 6), players: 3, overs: 4)
        try m.balls(.six)
        try m.play(.newBatter("a3"))
        try m.balls(.out(.bowled, "a3"))
        #expect(m.inn.isComplete && m.inn.wickets == 1)
        #expect(m.inn.batter("a1")?.retiredAtCap == true)
    }

    @Test func nobodyRetiresWhenNobodyCanReplaceThem() throws {
        var m = try houseMatch(HouseRules(retireAt: 4), players: 2)
        try m.balls(.four)
        #expect(m.inn.batter("a1")?.retiredAtCap == false && m.s.prompt == nil)
    }

    @Test func retirementAndLastManStanding() throws {
        // a1 retires, a3 and a2 are out: a1 is the only one who can bat, and bats on alone.
        var m = try houseMatch(HouseRules(lastManStanding: true, retireAt: 4, retiredCanReturn: true), players: 3, overs: 4)
        try m.balls(.four)
        try m.play(.newBatter("a3"))
        try m.balls(.out(.bowled, "a3"))
        #expect(m.s.yetToBat == ["a1"])
        try m.play(.newBatter("a1"))
        try m.balls(.out(.bowled, "a1"))
        #expect(m.s.lastManStanding && m.s.striker == "a2")
        try m.balls(.out(.bowled, "a2"))
        #expect(m.inn.isComplete && m.inn.wickets == 3)
    }
}

@Suite("House rules: overs per bowler")
struct OversPerBowlerCapTests {
    @Test func theCapRejectsABowlerWithAPlainMessage() throws {
        var m = try houseMatch(HouseRules(lastManStanding: true), players: 4, overs: 4, maxOversPerBowler: 1)
        try m.dots(6)
        try m.play(.newBowler("b2"))
        try m.dots(6)
        #expect(!m.s.eligibleBowlers.contains("b1") && !m.s.eligibleBowlers.contains("b2"))
        #expect(m.error(.newBowler("b1")) == .bowlerOverLimit("b1"))
        #expect(m.config.overLimitMessage(bowler: "Ravi")
                == "Ravi has bowled all 1 over. Each bowler can bowl at most 1 over in this match. Pick someone else.")
        m.config.maxOversPerBowler = 2
        #expect(m.config.overLimitMessage(bowler: "Ravi").hasPrefix("Ravi has bowled all 2 overs."))
    }
}

@Suite("House rules: config, presets, header and sharing")
struct HouseRulesConfigTests {
    @Test func presetsSetSensibleDefaults() {
        let box = MatchFormat.box.preset
        #expect(box.oversPerInnings == 6 && box.playersPerSide == 6 && box.maxOversPerBowler == 2)
        #expect(box.houseRules == HouseRules(lastManStanding: true, sideWall: .runs(1), backWall: .runs(2), roof: .out, freeHit: true))
        let gully = MatchFormat.gully.preset
        #expect(gully.houseRules?.lastManStanding == true && gully.houseRules?.retireAt == 25 && gully.playersPerSide == 8)
        #expect(MatchFormat.standard.preset.houseRules == nil && MatchFormat.standard.preset.oversPerInnings == 20)
    }

    @Test func theHeaderSaysTheRulesPlainly() {
        var c = makeMatch(players: 6).config
        #expect(c.houseRulesSummary == nil && !c.usesHouseRules)
        c.format = .box
        c.maxOversPerBowler = 2
        c.houseRules = MatchFormat.box.preset.houseRules
        #expect(c.houseRulesSummary
                == "House rules: Box cricket · 6 a side · 2 overs per bowler · last man standing · side wall +1 · back wall +2 · roof = out · free hit")
        c.format = .custom
        c.houseRules = HouseRules(rebowlNoBalls: false, retireAt: 30, retiredCanReturn: true)
        c.wideRuns = 2
        c.ballsPerOver = 8
        #expect(c.houseRuleItems == ["6 a side", "8-ball overs", "2 overs per bowler", "wide = 2", "no-balls not re-bowled",
                                     "retire at 30 (can return)"])
    }

    @Test func houseRulesRoundTripAndOldFilesStillDecode() throws {
        var m = try houseMatch(MatchFormat.box.preset.houseRules!)
        try m.balls(BallEvent(batRuns: 1, wall: .sideWall))
        let data = try JSONEncoder().encode(m)
        let back = try JSONDecoder().decode(Match.self, from: data)
        #expect(back.config == m.config && back.events == m.events)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains("\"format\":\"box\"") && json.contains("\"wall\":\"sideWall\""))

        // A standard match writes neither key, exactly as before v0.4.
        let plain = String(decoding: try JSONEncoder().encode(makeMatch()), as: UTF8.self)
        #expect(!plain.contains("houseRules") && !plain.contains("format") && !plain.contains("wall"))
        // Omitted house-rule keys take their defaults.
        let partial = try JSONDecoder().decode(HouseRules.self, from: Data(#"{"lastManStanding":true}"#.utf8))
        #expect(partial == HouseRules(lastManStanding: true))
        // An unknown wall is refused rather than reinterpreted.
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(BallEvent.self, from: Data(#"{"batRuns":1,"wall":"ceiling"}"#.utf8))
        }
    }

    @Test func shareCodesCarryTheConfigAndWallHits() throws {
        var m = try houseMatch(MatchFormat.box.preset.houseRules!)
        try m.balls(BallEvent(batRuns: 1, wall: .sideWall), BallEvent(batRuns: 2, wall: .backWall))
        try m.balls(BallEvent(wicket: Wicket(kind: .caught, batter: "a1"), wall: .roof))
        let code = try ShareCode.encode(.match(m))
        guard case let .match(back) = try ShareCode.decode(code) else { Issue.record("kind"); return }
        #expect(back.config.houseRules == m.config.houseRules && back.config.format == .box)
        #expect(back.events == m.events)
        #expect(try back.state() == m.state())
    }
}

@Suite("Stats separation (house rules)")
struct StatsFilterTests {
    /// a1 scores `runs` in a finished one-over match.
    func match(_ id: String, runs: Int, rules: HouseRules?, format: MatchFormat? = nil) throws -> Match {
        var m = makeMatch(overs: 1, players: 3)
        m.config.id = id
        m.config.format = format
        m.config.houseRules = rules
        try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
        try m.balls(.runs(runs), .runs(0), .dot, .dot, .dot, .dot)
        return m
    }

    @Test func houseRuleMatchesAreTagged() throws {
        #expect(!(try match("s", runs: 1, rules: nil)).config.usesHouseRules)
        #expect(try match("b", runs: 1, rules: nil, format: .box).config.usesHouseRules)
        #expect(try match("g", runs: 1, rules: nil, format: .gully).config.usesHouseRules)
        #expect(try match("h", runs: 1, rules: HouseRules(freeHit: true), format: .custom).config.usesHouseRules)
        // A custom match with no house rule on (say 8 overs, 7 a side) is standard cricket.
        #expect(!(try match("c", runs: 1, rules: HouseRules(), format: .custom)).config.usesHouseRules)
        #expect(!(try match("x", runs: 1, rules: nil, format: .standard)).config.usesHouseRules)
    }

    @Test func careersKeepStandardSeparateByDefault() throws {
        let standard = try match("s", runs: 3, rules: nil)
        let box = try match("b", runs: 5, rules: MatchFormat.box.preset.houseRules, format: .box)
        let all = [standard, box]
        #expect(StatsFormatFilter.default == .standardOnly)
        #expect(StatsFormatFilter.standardOnly.apply(all).map(\.id) == ["s"])
        #expect(StatsFormatFilter.houseRules.apply(all).map(\.id) == ["b"])
        #expect(StatsFormatFilter.all.apply(all).map(\.id) == ["s", "b"])
        #expect(StatsFormatFilter.allCases.map(\.title) == ["Standard only", "Box and house rules", "All"])

        #expect(CareerStats.batting("a1", in: all, filter: .standardOnly).runs == 3)
        #expect(CareerStats.batting("a1", in: all, filter: .houseRules).runs == 5)
        #expect(CareerStats.batting("a1", in: all, filter: .all).runs == 8)
        #expect(CareerStats.batting("a1", in: all, filter: .standardOnly).matches == 1)
        #expect(CareerStats.bowling("b1", in: all, filter: .houseRules).runsConceded == 5)
        let board = CareerStats.leaderboard(.runs, players: [ScoringPlayer(id: "a1", name: "A")], matches: all, limit: 5, filter: .standardOnly)
        #expect(board.map(\.1) == [3])
    }

    @Test func theCacheGivesTheSameNumbersPerFilter() throws {
        let all = [try match("s", runs: 3, rules: nil), try match("b", runs: 5, rules: nil, format: .box)]
        var cache = StatsCache()
        for filter in StatsFormatFilter.allCases {
            #expect(cache.batting("a1", in: all, filter: filter) == CareerStats.batting("a1", in: all, filter: filter))
            #expect(cache.bowling("b1", in: all, filter: filter) == CareerStats.bowling("b1", in: all, filter: filter))
        }
        // Switching filters reuses the replays: each match replayed once.
        _ = cache.batting("a1", in: all, filter: .standardOnly)
        _ = cache.leaderboard(.runs, players: [ScoringPlayer(id: "a1", name: "A")], matches: all, limit: 3, filter: .houseRules)
        #expect(cache.replays == 2)
    }
}
