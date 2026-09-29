import Foundation
import Testing
@testable import CRScoring

/// One focused test per law in docs/SCORING.md §4. Strikers (a1…a5) bat first against
/// Titans (b1…b5); a1 starts on strike, a2 at the other end, b1 bowls.
@Suite("Scoring laws")
struct LawTests {
    // MARK: Law 1 — legal balls and overs

    @Test func overEndsAfterSixLegalBallsNotCountingWidesOrNoBalls() throws {
        var m = try startedMatch()
        try m.balls(.dot, .wide(), .dot, .noBall(), .dot, .dot, .dot)
        #expect(m.inn.legalBalls == 5)
        #expect(m.inn.oversText == "0.5")
        #expect(m.s.prompt == nil)
        try m.balls(.dot)
        #expect(m.inn.oversText == "1.0")
        #expect(m.s.prompt == .newBowler)
        #expect(m.s.bowler == nil)
        let over = try #require(m.inn.overs.first)
        #expect(over.isComplete && over.balls.count == 8 && over.legalBalls == 6)
        #expect(over.number == 1 && over.bowler == "b1" && over.runs == 2)
    }

    // MARK: Law 2 — wides

    @Test func widesWithRunsAreChargedToTheBowlerAndNotFaced() throws {
        var m = try startedMatch()
        try m.balls(.wide(2))                    // 1 + 2 run = 3; 2 run → no swap
        #expect(m.inn.runs == 3 && m.inn.extras.wides == 3 && m.inn.extras.total == 3)
        #expect(m.inn.batter("a1")?.balls == 0)
        #expect(m.inn.batter("a1")?.runs == 0)
        #expect(m.s.striker == "a1")
        try m.balls(.wide(1))                    // +2; 1 run → swap
        #expect(m.inn.runs == 5 && m.s.striker == "a2")
        try m.balls(.wide(4))                    // five wides to the rope; 4 is even → no swap
        #expect(m.inn.runs == 10 && m.inn.extras.wides == 10 && m.s.striker == "a2")
        let b1 = try #require(m.inn.bowler("b1"))
        #expect(b1.runsConceded == 10 && b1.wides == 3 && b1.legalBalls == 0 && b1.oversText == "0.0")
        #expect(b1.economy == nil)
        #expect(m.inn.legalBalls == 0)
    }

    @Test func wideRunsFollowTheConfig() throws {
        var m = makeMatch()
        m.config.wideRuns = 2
        m.config.noBallRuns = 2
        try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"),
                   .ball(.wide()), .ball(.noBall(bat: 1)))
        #expect(m.inn.runs == 5)                 // 2 + (2 + 1)
        #expect(m.inn.extras.wides == 2 && m.inn.extras.noBalls == 2)
        #expect(m.inn.bowler("b1")?.runsConceded == 5)
    }

    // MARK: Law 3 — no-balls

    @Test func noBallsCreditTheBatterAndCountAsFaced() throws {
        var m = try startedMatch()
        try m.balls(.noBall(bat: 4, boundary: true))     // 1 + 4
        #expect(m.inn.runs == 5)
        #expect(m.inn.batter("a1") == BatterLine(player: "a1", runs: 4, balls: 1, fours: 1))
        #expect(m.s.striker == "a1")
        try m.balls(.noBall(bat: 1))                      // 1 + 1, ran 1 → swap
        #expect(m.inn.runs == 7 && m.s.striker == "a2")
        try m.balls(.noBall(byes: 1))                     // 1 + 1 bye, ran 1 → swap; bye not charged
        #expect(m.inn.runs == 9 && m.s.striker == "a1")
        #expect(m.inn.batter("a2") == BatterLine(player: "a2", runs: 0, balls: 1))
        try m.balls(.noBall(bat: 6, boundary: true))
        #expect(m.inn.runs == 16 && m.inn.batter("a1")?.sixes == 1)
        #expect(m.inn.extras == Extras(wides: 0, noBalls: 4, byes: 1, legByes: 0))
        let b1 = try #require(m.inn.bowler("b1"))
        #expect(b1.runsConceded == 15 && b1.noBalls == 4 && b1.legalBalls == 0)
        #expect(m.inn.legalBalls == 0)
    }

    // MARK: Law 4 — byes and leg byes

    @Test func byesAndLegByesAreLegalFacedAndNotCharged() throws {
        var m = try startedMatch()
        try m.balls(.byes(1))                    // ran 1 → swap
        #expect(m.inn.runs == 1 && m.inn.legalBalls == 1 && m.s.striker == "a2")
        #expect(m.inn.batter("a1") == BatterLine(player: "a1", runs: 0, balls: 1))
        try m.balls(.legByes(4), .legByes(2))    // even → a2 keeps strike
        #expect(m.s.striker == "a2" && m.inn.runs == 7)
        try m.balls(.byes(3))                    // odd → swap
        #expect(m.s.striker == "a1" && m.inn.runs == 10)
        #expect(m.inn.extras == Extras(wides: 0, noBalls: 0, byes: 4, legByes: 6))
        #expect(m.inn.bowler("b1")?.runsConceded == 0)
        #expect(m.inn.batter("a2")?.balls == 3)
    }

    // MARK: Law 5 — boundaries

    @Test func onlyBoundariesCountAsFoursAndSixes() throws {
        var m = try startedMatch()
        try m.balls(.four, .six, .runs(4))       // the last 4 was all run → swap, not a four
        let a1 = try #require(m.inn.batter("a1"))
        #expect(a1.runs == 14 && a1.fours == 1 && a1.sixes == 1)
        #expect(m.s.striker == "a1")             // 4 run is even
        #expect(approx(a1.strikeRate, 466.67))
    }

    // MARK: Law 6 — strike

    @Test func oddRunsRunSwapAndTheOverEndSwapsAfter() throws {
        var m = try startedMatch()
        try m.balls(.runs(1)); #expect(m.s.striker == "a2")
        try m.balls(.runs(2)); #expect(m.s.striker == "a2")
        try m.balls(.runs(3)); #expect(m.s.striker == "a1")
        try m.balls(.four); #expect(m.s.striker == "a1")
        try m.balls(.six); #expect(m.s.striker == "a1")
        try m.balls(.runs(1))                    // swap to a2, then end of over swaps back
        #expect(m.s.striker == "a1" && m.s.nonStriker == "a2")
        #expect(m.inn.runs == 17)
    }

    @Test func overthrowsToTheRopeUseRunsActuallyRun() throws {
        var m = try startedMatch()
        try m.balls(BallEvent(batRuns: 5))       // 1 run + 4 overthrows: not a boundary, odd → swap
        #expect(m.s.striker == "a2")
        #expect(m.inn.batter("a1")?.fours == 0)
    }

    @Test func dotOnTheLastBallChangesEnds() throws {
        var m = try startedMatch()
        try m.dots(6)
        try m.play(.newBowler("b2"))
        #expect(m.s.striker == "a2" && m.s.nonStriker == "a1" && m.s.bowler == "b2")
    }

    @Test func swapStrikeIsAManualCorrection() throws {
        var m = try startedMatch()
        try m.play(.swapStrike)
        #expect(m.s.striker == "a2" && m.s.nonStriker == "a1")
    }

    // MARK: Law 7 — bowler credit

    @Test(arguments: [DismissalKind.bowled, .caught, .lbw, .stumped, .hitWicket])
    func creditedDismissals(_ kind: DismissalKind) throws {
        var m = try startedMatch()
        try m.balls(.out(kind, "a1"))
        #expect(m.inn.bowler("b1")?.wickets == 1)
        #expect(m.inn.batter("a1")?.dismissedBy == "b1")
        #expect(m.inn.batter("a1")?.dismissal?.kind == kind)
        #expect(m.inn.wickets == 1)
    }

    @Test(arguments: [DismissalKind.runOut, .obstructingField, .retiredOut])
    func uncreditedDismissals(_ kind: DismissalKind) throws {
        var m = try startedMatch()
        try m.balls(.out(kind, "a1", fielder: kind == .runOut ? "b3" : nil))
        #expect(m.inn.bowler("b1")?.wickets ?? 0 == 0)
        #expect(m.inn.batter("a1")?.isOut == true)
        #expect(m.inn.batter("a1")?.dismissedBy == nil)
        #expect(m.inn.wickets == 1)
    }

    // MARK: Law 8 — the new batter's end

    @Test func caughtMidOverNewBatterTakesStrike() throws {
        var m = try startedMatch()
        try m.balls(.runs(1))                    // a2 on strike
        try m.balls(.out(.caught, "a2", fielder: "b4"))
        #expect(m.s.prompt == .newBatter)
        #expect(m.s.striker == nil && m.s.nonStriker == "a1")
        try m.play(.newBatter("a3"))
        #expect(m.s.striker == "a3" && m.s.nonStriker == "a1" && m.s.prompt == nil)
    }

    @Test func caughtOffTheLastBallNewBatterIsAtTheNonStrikersEnd() throws {
        var m = try startedMatch()
        try m.dots(5)
        try m.balls(.out(.caught, "a1", fielder: "b2"))
        #expect(m.s.prompt == .newBatter)        // batter first, then bowler
        try m.play(.newBatter("a3"))
        #expect(m.s.prompt == .newBowler)
        #expect(m.s.striker == "a2" && m.s.nonStriker == "a3")
    }

    @Test func bowledNewBatterTakesTheStrikersEnd() throws {
        var m = try startedMatch()
        try m.balls(.out(.bowled, "a1"))
        try m.play(.newBatter("a4"))             // any player still to bat, not squad order
        #expect(m.s.striker == "a4" && m.s.nonStriker == "a2")
        #expect(m.inn.batting.map(\.player) == ["a1", "a2", "a4"])
        #expect(m.s.yetToBat == ["a3", "a5"])
    }

    // MARK: Law 9 — run outs

    @Test func nonStrikerRunOutAfterACompletedRun() throws {
        var m = try startedMatch()
        // a1 hits, they complete 1, a2 is run out going for the second.
        try m.balls(BallEvent(batRuns: 1, wicket: Wicket(kind: .runOut, batter: "a2", fielder: "b3")))
        #expect(m.inn.runs == 1 && m.inn.wickets == 1)
        #expect(m.inn.batter("a1")?.runs == 1)
        #expect(m.inn.batter("a2")?.dismissal?.fielder == "b3")
        #expect(m.inn.fallOfWickets == [FallOfWicket(wicketNumber: 1, runs: 1, ballsIntoInnings: 1, batter: "a2")])
        // After the run a1 is at the non-striker's end; a2's end (striker's) is vacant.
        #expect(m.s.striker == nil && m.s.nonStriker == "a1")
        try m.play(.newBatter("a3"))
        #expect(m.s.striker == "a3" && m.s.nonStriker == "a1")
    }

    @Test func nonStrikerRunOutWithoutARun() throws {
        var m = try startedMatch()
        try m.balls(.out(.runOut, "a2"))
        try m.play(.newBatter("a3"))
        #expect(m.s.striker == "a1" && m.s.nonStriker == "a3")
    }

    @Test func strikerRunOutOffAWideKeepsTheRunsRun() throws {
        var m = try startedMatch()
        try m.balls(BallEvent(extra: .wide, extraRuns: 1, wicket: Wicket(kind: .runOut, batter: "a1")))
        #expect(m.inn.runs == 2 && m.inn.extras.wides == 2 && m.inn.legalBalls == 0)
        #expect(m.inn.batter("a1")?.balls == 0)
        #expect(m.inn.fallOfWickets.first == FallOfWicket(wicketNumber: 1, runs: 2, ballsIntoInnings: 0, batter: "a1"))
        // One run swapped them: a1 was at the non-striker's end when run out.
        #expect(m.s.striker == "a2" && m.s.nonStriker == nil)
    }

    @Test func stumpedOffAWide() throws {
        var m = try startedMatch()
        try m.balls(BallEvent(extra: .wide, wicket: Wicket(kind: .stumped, batter: "a1", fielder: "b5")))
        #expect(m.inn.runs == 1 && m.inn.bowler("b1")?.wickets == 1)
    }

    // MARK: Law 10 — innings end

    @Test func allOutAtPlayersMinusOneWickets() throws {
        var m = try startedMatch(players: 4)
        try m.balls(.four, .out(.bowled, "a1"))
        try m.play(.newBatter("a3"), .ball(.out(.lbw, "a3")), .newBatter("a4"), .ball(.runs(2)), .ball(.out(.bowled, "a4")))
        #expect(m.inn.wickets == 3 && m.inn.isComplete)
        #expect(m.inn.runs == 6 && m.inn.oversText == "0.5")
        #expect(m.s.prompt == .openers)
        #expect(m.s.striker == nil && m.s.bowler == nil)
        #expect(m.inn.batter("a2")?.isOut == false)
        #expect(m.s.yetToBat == ["b1", "b2", "b3", "b4"])
    }

    @Test func noOneLeftToBatEndsTheInnings() throws {
        var m = try startedMatch(players: 4)     // all out would be 3 wickets
        try m.play(.retiredHurt("a1"), .newBatter("a3"), .ball(.out(.bowled, "a3")), .newBatter("a4"),
                   .ball(.out(.bowled, "a4")))
        #expect(m.inn.wickets == 2)
        #expect(m.inn.isComplete)                // a2 has no partner left
        #expect(m.s.prompt == .openers)
    }

    @Test func oversCompleteEndsTheInningsAndSetsTheTarget() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.four, .runs(1), .dot, .dot, .wide(), .dot, .dot)
        #expect(m.inn.isComplete && m.inn.runs == 6)
        #expect(m.s.prompt == .openers)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        #expect(m.inn.target == 7)
        #expect(m.inn.runsNeeded == 7)
        #expect(m.s.innings.count == 2)
    }

    // MARK: Target reached mid-over and results (law 13)

    @Test func targetReachedMidOverEndsTheMatch() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.four, .runs(1), .dot, .dot, .dot, .dot)           // 5
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        try m.balls(.runs(2), .four)                                   // 6 ≥ 6 after 2 balls
        #expect(m.inn.isComplete && m.inn.oversText == "0.2")
        #expect(m.s.result == .wonByWickets(team: titans, wickets: 4, ballsRemaining: 4))
        #expect(m.s.prompt == .matchOver)
        #expect(m.s.result?.text(teams: m.teams) == "Titans won by 4 wickets (4 balls left)")
        #expect(m.error(.ball(.dot)) == .matchOver)
    }

    @Test func battingFirstWinsByRuns() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.six, .six, .dot, .dot, .dot, .dot)                // 12
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        try m.balls(.runs(1), .dot, .out(.bowled, "b2"))
        try m.play(.newBatter("b3"), .ball(.dot), .ball(.four), .ball(.dot))  // 5/1
        #expect(m.s.result == .won(team: strikers, byRuns: 7))
        #expect(m.s.result?.text(teams: m.teams) == "Strikers won by 7 runs")
    }

    @Test func levelScoresTie() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.four, .dot, .dot, .dot, .dot, .dot)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        try m.balls(.dot, .dot, .dot, .dot, .dot, .runs(4))
        #expect(m.s.result == .tie)
        #expect(m.s.result?.text(teams: m.teams) == "Match tied")
    }

    @Test func resultPhrasing() {
        let teams = makeMatch().teams
        #expect(MatchResult.won(team: strikers, byRuns: 1).text(teams: teams) == "Strikers won by 1 run")
        #expect(MatchResult.won(team: strikers, byRuns: 23).text(teams: teams) == "Strikers won by 23 runs")
        #expect(MatchResult.wonByWickets(team: titans, wickets: 1, ballsRemaining: 1).text(teams: teams) == "Titans won by 1 wicket (1 ball left)")
        #expect(MatchResult.wonByWickets(team: titans, wickets: 4, ballsRemaining: 12).text(teams: teams) == "Titans won by 4 wickets (12 balls left)")
        #expect(MatchResult.wonByWickets(team: titans, wickets: 2, ballsRemaining: 0).text(teams: teams) == "Titans won by 2 wickets")
        #expect(MatchResult.noResult.text(teams: teams) == "No result")
        #expect(MatchResult.won(team: "t9", byRuns: 3).text(teams: teams) == "t9 won by 3 runs")
        #expect(MatchResult.tie.winner == nil && MatchResult.won(team: strikers, byRuns: 3).winner == strikers)
    }

    @Test func endInningsClosesTheFirstInningsAndAbandonsTheChase() throws {
        var m = try startedMatch()
        try m.balls(.four, .runs(2))
        try m.play(.endInnings)
        #expect(m.s.innings[0].isComplete && m.s.prompt == .openers)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        #expect(m.inn.target == 7)
        try m.balls(.runs(1))
        try m.play(.endInnings)
        #expect(m.s.result == .noResult && m.s.prompt == .matchOver)
    }

    // MARK: Law 11 — bowling limits

    @Test func noConsecutiveOvers() throws {
        var m = try startedMatch(overs: 3)
        try m.dots(6)
        #expect(m.s.eligibleBowlers == ["b2", "b3", "b4", "b5"])
        #expect(m.error(.newBowler("b1")) == .bowlerCannotBowlConsecutiveOvers("b1"))
        try m.play(.newBowler("b2"))
        try m.dots(6)
        try m.play(.newBowler("b1"))             // b1 is fine again after a gap
        #expect(m.s.bowler == "b1")
    }

    @Test func maxOversPerBowler() throws {
        var m = try startedMatch(overs: 4, maxOversPerBowler: 1)
        try m.dots(6)
        try m.play(.newBowler("b2"))
        try m.dots(6)
        #expect(m.error(.newBowler("b1")) == .bowlerOverLimit("b1"))
        #expect(!m.s.eligibleBowlers.contains("b1") && !m.s.eligibleBowlers.contains("b2"))
        try m.play(.newBowler("b3"))
    }

    @Test func midOverChangeBlocksBothBowlersFromTheNextOver() throws {
        var m = try startedMatch(overs: 3)
        try m.dots(3)
        try m.play(.newBowler("b2"))             // b1 injured
        try m.dots(3)
        let over = try #require(m.inn.overs.first)
        #expect(over.bowler == "b1" && over.isComplete)
        #expect(m.inn.bowler("b1")?.maidens == 0 && m.inn.bowler("b2")?.maidens == 0)   // nobody bowled the whole over
        #expect(m.inn.bowler("b1")?.oversText == "0.3" && m.inn.bowler("b2")?.oversText == "0.3")
        #expect(m.error(.newBowler("b1")) == .bowlerCannotBowlConsecutiveOvers("b1"))
        #expect(m.error(.newBowler("b2")) == .bowlerCannotBowlConsecutiveOvers("b2"))
        try m.play(.newBowler("b3"))
    }

    @Test func midOverReplacementCannotHaveBowledThePreviousOver() throws {
        var m = try startedMatch(overs: 3)
        try m.dots(6)
        try m.play(.newBowler("b2"), .ball(.dot))
        #expect(m.error(.newBowler("b1")) == .bowlerCannotBowlConsecutiveOvers("b1"))
    }

    // MARK: Law 12 — maidens

    @Test func maidensIgnoreByesButNotWides() throws {
        var m = try startedMatch(overs: 3)
        try m.balls(.dot, .legByes(1), .byes(2), .dot, .dot, .dot)        // maiden: byes aren't the bowler's
        #expect(m.inn.bowler("b1")?.maidens == 1)
        try m.play(.newBowler("b2"))
        try m.balls(.wide(), .dot, .dot, .dot, .dot, .dot, .dot)          // a wide is conceded
        #expect(m.inn.bowler("b2")?.maidens == 0)
        try m.play(.newBowler("b1"))
        try m.balls(.dot, .dot, .noBall(byes: 1), .dot, .dot, .dot, .dot) // the no-ball penalty is conceded
        #expect(m.inn.bowler("b1")?.maidens == 1)
        #expect(m.inn.bowler("b1")?.oversText == "2.0")
    }

    @Test func aPartialOverIsNeverAMaiden() throws {
        var m = try startedMatch(players: 3)
        try m.balls(.dot, .out(.bowled, "a1"))   // 3 players: all out at 2
        try m.play(.newBatter("a3"), .ball(.out(.bowled, "a3")))
        #expect(m.inn.isComplete && m.inn.bowler("b1")?.maidens == 0)
        #expect(m.inn.overs.first?.isComplete == false)
    }

    // MARK: Law 14 — fall of wickets

    @Test func fallOfWicketsRecordScoreAndBall() throws {
        var m = try startedMatch()
        try m.balls(.four, .runs(1), .out(.bowled, "a2"))
        try m.play(.newBatter("a3"), .ball(.wide()), .ball(.dot), .ball(.dot), .ball(.out(.caught, "a3", fielder: "b2")))
        #expect(m.inn.fallOfWickets == [
            FallOfWicket(wicketNumber: 1, runs: 5, ballsIntoInnings: 3, batter: "a2"),
            FallOfWicket(wicketNumber: 2, runs: 6, ballsIntoInnings: 6, batter: "a3"),
        ])
        #expect(m.inn.overs[0].wickets == 2 && m.inn.overs[0].runs == 6)
    }

    // MARK: Retirements

    @Test func retiredHurtIsNotOutAndNotAWicket() throws {
        var m = try startedMatch()
        try m.balls(.runs(2))
        try m.play(.retiredHurt("a1"))
        #expect(m.s.prompt == .newBatter)
        #expect(m.inn.wickets == 0 && m.inn.fallOfWickets.isEmpty)
        let a1 = try #require(m.inn.batter("a1"))
        #expect(!a1.isOut && a1.retiredHurt && a1.runs == 2)
        #expect(m.s.yetToBat == ["a3", "a4", "a5"])
        #expect(m.error(.newBatter("a1")) == .notExpected(.newBatter("a1")))
        try m.play(.newBatter("a3"))
        #expect(m.s.striker == "a3")
    }

    @Test func retiredOutIsAWicketButNotADelivery() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .out(.retiredOut, "a1"))   // a1 is the non-striker now
        #expect(m.inn.wickets == 1 && m.inn.legalBalls == 1)
        #expect(m.inn.overs[0].balls.count == 1 && m.inn.overs[0].wickets == 0)
        #expect(m.inn.bowler("b1")?.wickets == 0)
        #expect(m.inn.fallOfWickets.first == FallOfWicket(wicketNumber: 1, runs: 1, ballsIntoInnings: 1, batter: "a1"))
        try m.play(.newBatter("a3"))
        #expect(m.s.striker == "a2" && m.s.nonStriker == "a3")
    }

    @Test func retiringBetweenOversAsksForTheBatterFirst() throws {
        var m = try startedMatch()
        try m.dots(6)
        try m.play(.retiredHurt("a2"))
        #expect(m.s.prompt == .newBatter)
        try m.play(.newBatter("a3"))
        #expect(m.s.prompt == .newBowler)
    }

    // MARK: Prompts, rates and summaries

    @Test func promptsWalkTheScorerThroughTheMatch() throws {
        var m = makeMatch(overs: 1, players: 3)
        #expect(m.s.prompt == .toss)
        try m.play(.toss(winner: titans, decision: .bowl))
        #expect(m.s.prompt == .openers)
        #expect(m.s.yetToBat == ["a1", "a2", "a3"] && m.s.eligibleBowlers == ["b1", "b2", "b3"])
        try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
        #expect(m.s.prompt == nil)
        try m.balls(.out(.bowled, "a1"))
        #expect(m.s.prompt == .newBatter)
        try m.play(.newBatter("a3"))
        try m.dots(5)
        #expect(m.s.prompt == .openers)          // 1-over innings complete
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        try m.balls(.four)
        #expect(m.s.prompt == .matchOver)
    }

    @Test func tossIsOptionalButDecidesWhoBats() throws {
        var m = makeMatch()
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        #expect(m.s.prompt == nil)

        var n = makeMatch()
        try n.play(.toss(winner: titans, decision: .bat))
        let wrongSide = MatchEvent.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1")
        #expect(n.error(wrongSide) == .notExpected(wrongSide))
    }

    @Test func ratesAndOversText() throws {
        var m = try startedMatch(overs: 2)
        #expect(m.inn.runRate == nil && m.inn.oversText == "0.0")
        try m.balls(.four, .four, .runs(1), .dot, .dot, .dot)          // 9 off 6
        try m.play(.newBowler("b2"))
        try m.balls(.dot, .dot, .dot)                                   // 9 off 1.3
        #expect(m.inn.oversText == "1.3")
        #expect(approx(m.inn.runRate, 6.0))
        #expect(m.inn.requiredRunRate == nil)
        try m.dots(3)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"))
        #expect(m.inn.target == 10 && approx(m.inn.requiredRunRate, 5.0))
        try m.balls(.runs(2), .dot, .runs(3))                           // need 5 off 9
        #expect(m.inn.runsNeeded == 5 && m.inn.ballsRemaining == 9)
        #expect(approx(m.inn.requiredRunRate, 3.33))
        #expect(approx(m.inn.runRate, 10.0))
    }

    @Test func thisOverShowsTheBallsSoFar() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .four, .wide())
        let over = try #require(m.s.thisOver)
        #expect(over.balls == [.runs(1), .four, .wide()])
        #expect(over.runs == 6 && !over.isComplete)
    }

    @Test func currentBowlerIsListedBeforeTheirFirstBall() throws {
        var m = try startedMatch()
        #expect(m.inn.bowling == [BowlerLine(player: "b1")])
        try m.dots(6)
        try m.play(.newBowler("b3"))
        #expect(m.inn.bowling.map(\.player) == ["b1", "b3"])
        try m.play(.newBowler("b4"))             // correction before the first ball
        #expect(m.inn.bowling.map(\.player) == ["b1", "b4"])
    }
}
