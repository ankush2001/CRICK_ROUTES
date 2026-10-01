import Foundation
import Testing
@testable import CRScoring

extension Match {
    /// The rejection `edit` gets (nil if it would be accepted). Tried on a copy: a rejected
    /// correction never changes the events anyway (checked in `aWideInAFinishedOver…`).
    func rejection(_ edit: CorrectionEdit) -> CorrectionRejection? {
        var copy = self
        do {
            try copy.correct(edit)
            return nil
        } catch let ScoringError.invalidCorrection(reason) {
            return reason
        } catch {
            Issue.record("unexpected error \(error)")
            return nil
        }
    }

    /// Index of the n-th (0-based) `.ball` event.
    func ballIndex(_ n: Int) -> Int {
        events.indices.filter { if case .ball = events[$0] { true } else { false } }[n]
    }
}

@Suite("Corrections: editing past balls")
struct CorrectionTests {
    // MARK: Runs and extras

    @Test func editingRunsAppendsAnEventAndRecomputesTheScorecard() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .dot, .four)           // a1 1; a2 0, 4
        let recorded = m.events
        try m.correct(.ball(target: m.ballIndex(0), ball: .runs(3)))
        #expect(Array(m.events.prefix(recorded.count)) == recorded, "nothing already recorded is rewritten")
        #expect(m.events.count == recorded.count + 1)
        #expect(m.inn.runs == 7 && m.inn.batter("a1")?.runs == 3 && m.inn.batter("a2")?.runs == 4)
        #expect(m.inn.bowler("b1")?.runsConceded == 7 && m.inn.overs[0].runs == 7)
    }

    @Test func changingOddRunsToEvenKeepsTheBattersAtTheirRecordedEnds() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .dot, .four)           // a1 1; then a2 faced the dot and the four
        try m.correct(.ball(target: m.ballIndex(0), ball: .runs(2)))
        // Only the edited ball changes: the later balls stay credited to a2.
        #expect(m.inn.batter("a1")?.runs == 2 && m.inn.batter("a1")?.balls == 1)
        #expect(m.inn.batter("a2")?.runs == 4 && m.inn.batter("a2")?.balls == 2)
        #expect(m.s.striker == "a2")
        #expect(m.deliveries().map(\.striker) == ["a1", "a2", "a2"])
        // And the other way: an even ball made odd.
        var n = try startedMatch()
        try n.balls(.runs(2), .dot)
        try n.correct(.ball(target: n.ballIndex(0), ball: .runs(3)))
        #expect(n.deliveries().map(\.striker) == ["a1", "a1"] && n.s.striker == "a1")
    }

    @Test func extrasCanBeFixedInTheOverInProgress() throws {
        var m = try startedMatch()
        try m.balls(.dot, .runs(1), .dot)
        try m.correct(.ball(target: m.ballIndex(1), ball: .wide(1)))      // 1 → wide + 1 (ran one)
        #expect(m.inn.legalBalls == 2 && m.inn.extras.wides == 2 && m.inn.runs == 2)
        #expect(m.inn.batter("a1")?.balls == 1 && m.inn.batter("a2")?.balls == 1)
        #expect(m.inn.oversText == "0.2")
    }

    @Test func aWideInAFinishedOverChangesItsLengthAndIsRejected() throws {
        var m = try startedMatch()
        try m.dots(6)
        try m.play(.newBowler("b2"), .ball(.dot))
        let before = m.events
        #expect(throws: ScoringError.invalidCorrection(.overLengthChanged(innings: 1, over: 1))) {
            try m.correct(.ball(target: m.ballIndex(2), ball: .wide()))
        }
        #expect(m.events == before)
    }

    @Test func aWideMadeLegalInAMiddleOverIsRejected() throws {
        var m = try startedMatch()
        try m.balls(.dot, .wide(), .dot, .dot, .dot, .dot, .dot)
        try m.play(.newBowler("b2"), .ball(.dot))
        #expect(m.rejection(.ball(target: m.ballIndex(1), ball: .dot)) == .overLengthChanged(innings: 1, over: 1))
    }

    @Test func moreBallsThanTheOversAllowIsRejected() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.dot, .wide(), .dot, .dot, .dot, .dot, .dot)
        #expect(m.inn.isComplete)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        #expect(m.rejection(.ball(target: m.ballIndex(1), ball: .dot)) == .inningsWouldEnd(innings: 1, reason: .oversUsed, atOvers: "1.0"))
    }

    @Test func theEditedBallMustBeLegal() throws {
        var m = try startedMatch()
        try m.balls(.dot)
        let caughtOffAWide = BallEvent(extra: .wide, wicket: Wicket(kind: .caught, batter: "a1"))
        guard case .invalidBall? = m.rejection(.ball(target: m.ballIndex(0), ball: caughtOffAWide)) else {
            Issue.record("expected invalidBall"); return
        }
        #expect(m.rejection(.ball(target: m.ballIndex(0), ball: .dot)) == .noChange)
        #expect(m.rejection(.ball(target: 0, ball: .dot)) == .notABall(0))       // the toss
        #expect(m.rejection(.ball(target: 99, ball: .dot)) == .notABall(99))
    }

    @Test func theLatestEditOfABallWins() throws {
        var m = try startedMatch()
        try m.balls(.dot, .dot)
        try m.correct(.ball(target: m.ballIndex(0), ball: .four))
        try m.correct(.ball(target: m.ballIndex(0), ball: .six))
        #expect(m.inn.runs == 6 && m.inn.batter("a1")?.sixes == 1 && m.inn.batter("a1")?.fours == 0)
        m.undo()
        #expect(m.inn.runs == 4, "undo reverts the last edit only")
        m.undo()
        #expect(m.inn.runs == 0)
    }

    // MARK: Batter and bowler of one ball

    @Test func creditingABallToTheOtherBatter() throws {
        var m = try startedMatch()
        try m.balls(.runs(2), .dot)                  // both faced by a1
        try m.correct(.ball(target: m.ballIndex(0), ball: .runs(2), striker: "a2"))
        #expect(m.inn.batter("a2")?.runs == 2 && m.inn.batter("a2")?.balls == 1)
        #expect(m.inn.batter("a1")?.runs == 0 && m.inn.batter("a1")?.balls == 1)
        #expect(m.s.striker == "a1", "the batters stay at the ends they were recorded at")
        #expect(m.rejection(.ball(target: m.ballIndex(0), ball: .runs(2), striker: "a4")) == .playerNotBatting("a4"))
    }

    @Test func movingOneBallToAnotherBowler() throws {
        var m = try startedMatch()
        try m.balls(.four, .dot, .dot, .dot, .dot, .dot)
        try m.correct(.ball(target: m.ballIndex(0), ball: .four, bowler: "b3"))
        #expect(m.inn.bowler("b3")?.runsConceded == 4 && m.inn.bowler("b3")?.legalBalls == 1)
        #expect(m.inn.bowler("b1")?.runsConceded == 0 && m.inn.bowler("b1")?.legalBalls == 5)
        #expect(m.inn.bowler("b1")?.maidens == 0, "two bowlers in one over: no maiden")
        #expect(m.inn.overs[0].bowler == "b3")
        // b3 bowled part of over 1, so can't bowl over 2.
        #expect(m.s.eligibleBowlers.contains("b3") == false)
        var next = m
        let error = next.error(.newBowler("b3"))
        #expect(error == .bowlerCannotBowlConsecutiveOvers("b3"))
        #expect(m.rejection(.ball(target: m.ballIndex(0), ball: .four, bowler: "a3")) == .unknownPlayer("a3"))
    }

    @Test func aBowlerCantBeGivenABallNextToTheirOwnOver() throws {
        var m = try startedMatch()
        try m.dots(6)
        try m.play(.newBowler("b2"), .ball(.dot))
        #expect(m.rejection(.ball(target: m.ballIndex(6), ball: .dot, bowler: "b1")) == .consecutiveOvers("b1", over: 2))
    }

    // MARK: Whole overs

    @Test func changingTheBowlerForAnOverRange() throws {
        var m = try startedMatch(overs: 4)
        try m.dots(6); try m.play(.newBowler("b2"))
        try m.balls(.four, .dot, .dot, .dot, .dot, .dot); try m.play(.newBowler("b3"))
        try m.balls(.runs(1))
        try m.correct(.overBowler(innings: 1, overs: [1], bowler: "b4"))
        #expect(m.inn.bowler("b1") == nil, "b1 never bowled")
        #expect(m.inn.bowler("b4")?.legalBalls == 6 && m.inn.bowler("b4")?.maidens == 1)
        #expect(m.inn.overs.map(\.bowler) == ["b4", "b2", "b3"])
        // Overs 1 and 3 went to the wrong bowler: both were b5's (over 3 is in progress).
        #expect(m.overs(bowledBy: "b4", innings: 1) == [1])
        try m.correct(.overBowler(innings: 1, overs: [1, 3], bowler: "b5"))
        #expect(m.inn.overs.map(\.bowler) == ["b5", "b2", "b5"])
        #expect(m.inn.bowler("b5")?.legalBalls == 7 && m.inn.bowler("b5")?.runsConceded == 1 && m.inn.bowler("b3") == nil)
        #expect(m.s.bowler == "b5")
        #expect(m.rejection(.overBowler(innings: 1, overs: [1, 2], bowler: "b1")) == .consecutiveOvers("b1", over: 2))
    }

    @Test func overRangeRejections() throws {
        var m = try startedMatch(overs: 4)
        try m.dots(6); try m.play(.newBowler("b2"))
        try m.dots(6); try m.play(.newBowler("b3"))
        try m.balls(.dot)
        #expect(m.rejection(.overBowler(innings: 1, overs: [2], bowler: "b3")) == .consecutiveOvers("b3", over: 3))
        #expect(m.rejection(.overBowler(innings: 1, overs: [1], bowler: "b2")) == .consecutiveOvers("b2", over: 2))
        #expect(m.rejection(.overBowler(innings: 1, overs: [4], bowler: "b4")) == .overNotBowled(innings: 1, over: 4))
        #expect(m.rejection(.overBowler(innings: 2, overs: [1], bowler: "a4")) == .overNotBowled(innings: 2, over: 1))
        #expect(m.rejection(.overBowler(innings: 1, overs: [], bowler: "b4")) == .overNotBowled(innings: 1, over: 0))
        #expect(m.rejection(.overBowler(innings: 1, overs: [1], bowler: "b1")) == .noChange)
        #expect(m.rejection(.overBowler(innings: 1, overs: [1], bowler: "a1")) == .unknownPlayer("a1"))
    }

    @Test func overLimitIsEnforcedOnCorrections() throws {
        var m = try startedMatch(overs: 4, maxOversPerBowler: 1)
        try m.dots(6); try m.play(.newBowler("b2"))
        try m.dots(6); try m.play(.newBowler("b3"))
        try m.balls(.dot)
        #expect(m.rejection(.overBowler(innings: 1, overs: [1], bowler: "b3")) == .overLimit("b3"))
    }

    @Test func correctingTheOverInProgressKeepsTheNewBowlerOn() throws {
        var m = try startedMatch()
        try m.balls(.dot, .runs(1))
        try m.correct(.overBowler(innings: 1, overs: [1], bowler: "b2"))
        #expect(m.s.bowler == "b2")
        try m.balls(.dot)                            // recorded after the correction
        #expect(m.inn.bowler("b2")?.legalBalls == 3 && m.inn.bowler("b1") == nil)
        // A mid-over change recorded after the correction still counts.
        try m.play(.newBowler("b3"), .ball(.dot))
        #expect(m.inn.bowler("b3")?.legalBalls == 1)
    }

    // MARK: Dismissals

    @Test func removingAWicketDropsTheNewBatter() throws {
        var m = try startedMatch()
        try m.play(.ball(.out(.caught, "a1", fielder: "b2")), .newBatter("a3"), .ball(.runs(1)), .ball(.dot))
        try m.correct(.ball(target: m.ballIndex(0), ball: .dot))
        #expect(m.inn.wickets == 0 && m.inn.fallOfWickets.isEmpty)
        #expect(m.inn.batter("a3") == nil && m.s.yetToBat.contains("a3"))
        #expect(m.inn.batter("a1")?.runs == 1 && m.inn.batter("a1")?.balls == 2)
        #expect(m.inn.bowler("b1")?.wickets == 0)
        #expect(m.inn.batter("a2")?.balls == 1)
    }

    /// Found by the fuzz test: a wicket removed before its new batter was picked must not drop
    /// the new batter of a later wicket.
    @Test func removingAWicketBeforeTheNewBatterCameInKeepsLaterNewBatters() throws {
        var m = try startedMatch()
        try m.play(.ball(.out(.hitWicket, "a1")))
        #expect(m.s.prompt == .newBatter)
        try m.correct(.ball(target: m.ballIndex(0), ball: .four))
        #expect(m.s.prompt == nil && m.s.striker == "a1")
        try m.play(.ball(.dot), .ball(.out(.bowled, "a1")), .newBatter("a3"))
        #expect(m.s.striker == "a3" && m.s.prompt == nil)
        #expect(try Match(config: m.config, teams: m.teams, players: m.players, recording: m.events).state() == m.s)
        // Same with a retirement in between (also found by the fuzz test).
        var r = try startedMatch()
        try r.play(.ball(.out(.bowled, "a1")))
        try r.correct(.ball(target: r.ballIndex(0), ball: .runs(2)))
        try r.play(.retiredHurt("a1"), .newBatter("a4"))
        #expect(r.s.striker == "a4" && r.s.prompt == nil && r.inn.batter("a1")?.retiredHurt == true)
    }

    @Test func removingAWicketWhenTheNewBatterWasOutLaterIsRejected() throws {
        var m = try startedMatch()
        try m.play(.ball(.out(.bowled, "a1")), .newBatter("a3"), .ball(.out(.lbw, "a3")), .newBatter("a4"))
        guard case .laterEventInvalid? = m.rejection(.ball(target: m.ballIndex(0), ball: .dot)) else {
            Issue.record("expected laterEventInvalid"); return
        }
    }

    @Test func changingHowOut() throws {
        var m = try startedMatch()
        try m.play(.ball(.out(.caught, "a1", fielder: "b2")), .newBatter("a3"), .ball(.dot))
        try m.correct(.ball(target: m.ballIndex(0), ball: .out(.caught, "a1", fielder: "b4")))
        #expect(m.inn.batter("a1")?.dismissal == Wicket(kind: .caught, batter: "a1", fielder: "b4"))
        try m.correct(.ball(target: m.ballIndex(0), ball: .out(.lbw, "a1")))
        #expect(m.inn.batter("a1")?.dismissal?.kind == .lbw && m.inn.batter("a1")?.dismissedBy == "b1")
        // Run out of the non-striker instead: a2 is out, a3 took a2's place, a1 still batting.
        try m.correct(.ball(target: m.ballIndex(0), ball: .out(.runOut, "a2", fielder: "b3")))
        #expect(m.inn.batter("a2")?.isOut == true && m.inn.batter("a1")?.isOut == false)
        #expect(m.inn.bowler("b1")?.wickets == 0 && m.inn.fallOfWickets.map(\.batter) == ["a2"])
    }

    @Test func addingAWicketNeedsTheNewBatter() throws {
        var m = try startedMatch()
        try m.balls(.dot, .runs(2), .dot)
        #expect(m.rejection(.ball(target: m.ballIndex(0), ball: .out(.bowled, "a1"))) == .newBatterNeeded)
        try m.correct(.ball(target: m.ballIndex(0), ball: .out(.bowled, "a1"), newBatter: "a4"))
        #expect(m.inn.batter("a1")?.isOut == true && m.inn.batter("a4")?.runs == 2 && m.inn.batter("a4")?.balls == 2)
        #expect(m.inn.fallOfWickets.first?.batter == "a1")
        // Changing the kind later keeps the new batter.
        try m.correct(.ball(target: m.ballIndex(0), ball: .out(.lbw, "a1")))
        #expect(m.inn.batter("a4")?.runs == 2)
        #expect(m.rejection(.ball(target: m.ballIndex(0), ball: .out(.lbw, "a3"))) != nil, "a3 wasn't batting")
    }

    @Test func aWicketAfterAllOutIsRejected() throws {
        var m = try startedMatch(players: 3)                   // all out at 2 wickets
        try m.play(.ball(.out(.bowled, "a1")), .newBatter("a3"), .ball(.dot), .ball(.runs(1)))
        #expect(m.rejection(.ball(target: m.ballIndex(1), ball: .out(.bowled, "a3")))
                == .inningsWouldEnd(innings: 1, reason: .allOut, atOvers: "0.2"))
    }

    @Test func aDismissedBatterCantBeOutAgain() throws {
        var m = try startedMatch()
        try m.play(.ball(.out(.bowled, "a1")), .newBatter("a3"), .ball(.dot))
        #expect(m.rejection(.ball(target: m.ballIndex(1), ball: .out(.runOut, "a1"))) != nil)
    }

    @Test func removingTheLastWicketAfterTheNextInningsStartedIsRejected() throws {
        var m = try startedMatch(overs: 1, players: 3)
        try m.play(.ball(.out(.bowled, "a1")), .newBatter("a3"), .ball(.out(.lbw, "a3")))
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"), .ball(.dot))
        #expect(m.rejection(.ball(target: m.ballIndex(1), ball: .dot)) == .inningsWouldNotEnd(innings: 1))
        // Before the next innings starts it's fine: the innings simply carries on.
        var early = try startedMatch(overs: 1, players: 3)
        try early.play(.ball(.out(.bowled, "a1")), .newBatter("a3"), .ball(.out(.lbw, "a3")))
        try early.correct(.ball(target: early.ballIndex(1), ball: .dot))
        #expect(early.inn.isComplete == false && early.s.prompt == nil)
    }

    @Test func reachingTheTargetEarlierIsRejectedWhenBallsFollow() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.four, .dot, .dot, .dot, .dot, .dot)       // target 5
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        try m.balls(.dot, .runs(2), .runs(2), .runs(1))
        #expect(m.s.result != nil)
        let chaseBall = m.ballIndex(6)
        #expect(m.rejection(.ball(target: chaseBall, ball: .four)) == .inningsWouldEnd(innings: 2, reason: .targetReached, atOvers: "0.2"))
        // Changing the result is allowed: the last ball was really a dot, so they lost by 1.
        try m.correct(.ball(target: m.ballIndex(9), ball: .dot))
        #expect(m.s.result == nil, "the chase isn't over: balls are left")
    }

    @Test func retirementsCantBecomeDeliveries() throws {
        var m = try startedMatch()
        try m.play(.ball(.out(.retiredOut, "a2")), .newBatter("a3"), .ball(.dot))
        #expect(m.rejection(.ball(target: m.ballIndex(0), ball: .dot)) == .retirement)
        #expect(m.rejection(.ball(target: m.ballIndex(1), ball: .out(.retiredOut, "a1"))) == .retirement)
    }

    // MARK: Player swaps

    @Test func replacingAPlayerAfterTheMatch() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.four, .runs(1), .dot, .dot, .dot, .dot)
        let ravi = ScoringPlayer(id: "r9", name: "Ravi")
        try m.correct(.swapPlayers("a1", "r9"), adding: ravi)
        #expect(m.inn.batter("r9")?.runs == 5 && m.inn.batter("a1") == nil)
        #expect(m.name(of: "r9") == "Ravi")
        #expect(m.currentTeams.first { $0.id == strikers }?.playerIDs.contains("r9") == true)
        #expect(m.teams.first { $0.id == strikers }?.playerIDs.contains("a1") == true, "the recorded squad is untouched")
        #expect(CareerStats.batting("r9", in: [m]).runs == 5 && CareerStats.batting("r9", in: [m]).matches == 1)
        #expect(CareerStats.batting("a1", in: [m]).matches == 0)
        // Play recorded after the swap uses the new identity.
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "r9"), .ball(.dot))
        #expect(m.inn.bowler("r9")?.legalBalls == 1)
    }

    @Test func exchangingTwoPlayers() throws {
        var m = try startedMatch()
        try m.balls(.four, .runs(1), .six)             // a1 5 (2b), a2 6 (1b)
        try m.correct(.swapPlayers("a1", "a2"))
        #expect(m.inn.batter("a2")?.runs == 5 && m.inn.batter("a1")?.runs == 6)
        #expect(m.inn.batting.map(\.player) == ["a2", "a1"])
    }

    @Test func swapRejections() throws {
        var m = try startedMatch()
        try m.balls(.dot)
        #expect(m.rejection(.swapPlayers("a1", "b1")) == .swapAcrossTeams("a1", "b1"))
        #expect(m.rejection(.swapPlayers("zz", "yy")) == .unknownPlayer("zz"))
        #expect(m.rejection(.swapPlayers("a1", "a1")) == .noChange)
    }

    // MARK: Undo, stats, encoding

    @Test func undoingACorrectionRestoresTheState() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .dot, .four)
        let before = m.s
        try m.correct(.ball(target: m.ballIndex(1), ball: .six))
        #expect(m.s != before)
        m.undo()
        #expect(m.s == before)
    }

    @Test func careerStatsAndLeaderboardsFollowCorrections() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .dot, .four)
        var cache = StatsCache()
        #expect(cache.batting("a2", in: [m]).runs == 4)
        try m.correct(.ball(target: m.ballIndex(2), ball: .six))
        cache.invalidate(matchID: m.id)
        #expect(cache.batting("a2", in: [m]).runs == 6 && CareerStats.batting("a2", in: [m]).sixes == 1)
        let board = CareerStats.leaderboard(.runs, players: m.players, matches: [m], limit: 1)
        #expect(board.first?.0 == "a2" && board.first?.1 == 6)
    }

    @Test func correctionsEncodeFlat() throws {
        let c = Correction(.ball(target: 7, ball: .four, striker: "a2"), by: "acc1", byName: "Ankush",
                           at: Date(timeIntervalSince1970: 1_790_000_000))
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(MatchEvent.correction(c))) as! [String: Any]
        #expect(json["type"] as? String == "correction" && json["edit"] as? String == "ball" && json["target"] as? Int == 7)
        #expect(json["striker"] as? String == "a2" && json["bowler"] is NSNull && json["byName"] as? String == "Ankush")
        #expect((json["ball"] as? [String: Any])?["batRuns"] as? Int == 4)
        #expect(json["at"] as? String == ISO8601.format(Date(timeIntervalSince1970: 1_790_000_000)))
        #expect(Correction(.swapPlayers("a", "b"), at: Date(timeIntervalSince1970: 10.7)).at == Date(timeIntervalSince1970: 10))
        for edit in [CorrectionEdit.ball(target: 3, ball: .out(.caught, "a1", fielder: "b2"), newBatter: "a3"),
                     .overBowler(innings: 2, overs: [6, 8], bowler: "b4"), .swapPlayers("a1", "r9")] {
            let event = MatchEvent.correction(Correction(edit, at: Date(timeIntervalSince1970: 1_790_000_000)))
            #expect(try JSONDecoder().decode(MatchEvent.self, from: JSONEncoder().encode(event)) == event)
        }
        let unknown = #"{"type":"correction","edit":"rewind","at":"2026-09-21T13:46:40Z"}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(MatchEvent.self, from: Data(unknown.utf8)) }
    }

    @Test func matchesWithCorrectionsRoundTripAndShare() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .dot, .four)
        try m.correct(.ball(target: m.ballIndex(0), ball: .runs(2)), by: "acc1", byName: "Ankush")
        try m.correct(.swapPlayers("a2", "a5"))
        let back = try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(m))
        #expect(try back.state() == m.s && back.events == m.events)
        let code = try ShareCode.encode(.match(m))
        guard case let .match(shared) = try ShareCode.decode(code) else { Issue.record("wrong kind"); return }
        #expect(try shared.state() == m.s && shared.events == m.events)
        #expect(try Match(config: m.config, teams: m.teams, players: m.players, recording: m.events).state() == m.s)
    }

    @Test func anIllegalStoredCorrectionFailsToReplay() throws {
        var m = try startedMatch()
        try m.balls(.dot)
        m.events.append(.correction(Correction(.ball(target: 0, ball: .dot))))
        #expect(throws: ScoringError.self) { try m.state() }
        #expect(throws: ScoringError.self) { try Match(config: m.config, teams: m.teams, players: m.players, recording: m.events) }
    }

    @Test func shotsFollowTheCorrectedBall() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .dot)
        let target = m.ballIndex(0)
        try m.correct(.ball(target: target, ball: .four))
        let shot = ShotPlacement(angleDeg: 60, distance: .boundary, type: .drive)
        let set = m.setShot(shot, forEventAt: target)
        #expect(set)
        #expect(m.placedShots().map(\.shot) == [shot] && m.placedShots().first?.runs == 4)
        #expect(m.inn.runs == 4, "a placement never changes the score")
    }

    // MARK: Ball log and change log

    @Test func deliveriesShowWhoFacedAndWhatWasEdited() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .wide(), .dot)
        try m.correct(.ball(target: m.ballIndex(2), ball: .runs(2)))
        let d = m.deliveries()
        #expect(d.map(\.label) == ["0.1", "0.2", "0.2"])
        #expect(d.map(\.striker) == ["a1", "a2", "a2"])
        #expect(d.map(\.isEdited) == [false, false, true])
        #expect(d.allSatisfy { $0.bowler == "b1" })
        #expect(m.delivery(at: m.ballIndex(2))?.ball == .runs(2))
    }

    @Test func theChangeLogSaysWhoChangedWhatFromWhatToWhat() throws {
        var m = try startedMatch(overs: 3)
        try m.balls(.runs(1), .dot, .dot, .dot, .dot, .dot)
        try m.play(.newBowler("b2"))
        try m.play(.ball(.out(.caught, "a1", fielder: "b3")), .newBatter("a3"))
        let when = Date(timeIntervalSince1970: 1_790_000_000)
        try m.correct(.ball(target: m.ballIndex(0), ball: .four), by: "acc1", byName: "Ankush", at: when)
        try m.correct(.overBowler(innings: 1, overs: [1], bowler: "b4"))
        try m.correct(.ball(target: m.ballIndex(6), ball: .dot))
        let log = m.changeLog()
        #expect(log.count == 3)
        #expect(log[0].title == "Ball 0.1 edited" && log[0].correction.byName == "Ankush" && log[0].correction.at == when)
        #expect(log[0].changes.contains(.init(what: "Ball", from: "1 run", to: "four")))
        #expect(log[0].changes.contains(.init(what: "Score", from: "STR 1-1", to: "STR 4-1")))
        #expect(log[1].title == "Bowler changed for over 1")
        #expect(log[1].changes == [.init(what: "Bowler", from: "Player b1", to: "Player b4")])
        #expect(log[2].changes.contains(.init(what: "Dismissal", from: "Player a1 caught (Player b3)", to: "Not out")))
        #expect(log[2].changes.contains(.init(what: "Score", from: "STR 4-1", to: "STR 4-0")))
    }

    @Test func rejectionsHavePlainMessages() {
        let names: (PlayerID) -> String = { "Player \($0.rawValue)" }
        #expect(CorrectionRejection.consecutiveOvers("b3", over: 3).message(names: names).contains("two overs in a row (over 3)"))
        #expect(CorrectionRejection.inningsWouldEnd(innings: 1, reason: .allOut, atOvers: "7.2").message(names: names)
            .contains("wicket after all out"))
        #expect(CorrectionRejection.inningsWouldEnd(innings: 1, reason: .oversUsed, atOvers: "20.0").message(names: names)
            .contains("more balls than the overs allow"))
        #expect(ScoringError.invalidCorrection(.overLimit("b1")).code == "invalidCorrection.overLimit")
    }

    // MARK: Permissions

    @Test func onlyTheOwnerOrScorersCanEdit() {
        var config = makeMatch().config
        #expect(config.canEdit(accountID: "anyone"), "no roles: anyone holding the match")
        config.ownerAccountID = "owner"
        config.scorerAccountIDs = ["scorer"]
        #expect(config.canEdit(accountID: "owner") && config.canEdit(accountID: "scorer"))
        #expect(!config.canEdit(accountID: "viewer"))
    }
}
