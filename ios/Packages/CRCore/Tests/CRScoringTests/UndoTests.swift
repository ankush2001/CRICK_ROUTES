import Foundation
import Testing
@testable import CRScoring

@Suite("Undo")
struct UndoTests {
    @Test func undoOnAnEmptyMatchIsANoOp() {
        var m = makeMatch()
        m.undo()
        #expect(m.events.isEmpty && m.s.prompt == .toss)
    }

    @Test func undoAfterAWicketRestoresTheBatter() throws {
        var m = try startedMatch()
        try m.balls(.runs(1), .four)
        let before = m.s
        try m.balls(.out(.caught, "a2", fielder: "b3"))
        #expect(m.s.prompt == .newBatter && m.inn.wickets == 1)
        m.undo()
        #expect(m.s == before)
        #expect(m.inn.batter("a2")?.isOut == false && m.inn.fallOfWickets.isEmpty)
        #expect(m.inn.bowler("b1")?.wickets == 0)
        #expect(m.s.striker == "a2" && m.s.prompt == nil)
    }

    @Test func undoTheNewBatterThenTheWicket() throws {
        var m = try startedMatch()
        try m.play(.ball(.out(.bowled, "a1")), .newBatter("a3"))
        m.undo()
        #expect(m.s.prompt == .newBatter && m.s.yetToBat == ["a3", "a4", "a5"])
        try m.play(.newBatter("a5"))            // pick someone else instead
        #expect(m.s.striker == "a5")
    }

    @Test func undoAfterTheOverEndsReopensIt() throws {
        var m = try startedMatch()
        try m.balls(.dot, .runs(1), .dot, .dot, .dot)
        let before = m.s
        try m.balls(.runs(1))
        #expect(m.s.prompt == .newBowler && m.s.bowler == nil && m.inn.overs[0].isComplete)
        m.undo()
        #expect(m.s == before)
        #expect(m.s.prompt == nil && m.s.bowler == "b1" && m.s.striker == "a2")
        #expect(m.inn.oversText == "0.5" && m.inn.overs[0].isComplete == false)
        #expect(m.s.eligibleBowlers == ["b2", "b3", "b4", "b5"])
    }

    @Test func undoTheNewBowler() throws {
        var m = try startedMatch()
        try m.dots(6)
        try m.play(.newBowler("b2"))
        m.undo()
        #expect(m.s.prompt == .newBowler)
        try m.play(.newBowler("b3"))
        #expect(m.s.bowler == "b3")
    }

    @Test func undoAfterAllOutReopensTheInnings() throws {
        var m = try startedMatch(players: 3)
        try m.play(.ball(.out(.bowled, "a1")), .newBatter("a3"), .ball(.out(.lbw, "a3")))
        #expect(m.inn.isComplete && m.s.prompt == .openers)
        m.undo()
        #expect(!m.inn.isComplete && m.s.prompt == nil)
        #expect(m.s.striker == "a3" && m.s.nonStriker == "a2")
        #expect(m.inn.wickets == 1)
    }

    @Test func undoAfterTheMatchIsWonRemovesTheResult() throws {
        var m = try startedMatch(overs: 1)
        try m.balls(.four, .dot, .dot, .dot, .dot, .dot)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"), .ball(.six))
        #expect(m.s.result == .wonByWickets(team: titans, wickets: 4, ballsRemaining: 5))
        m.undo()
        #expect(m.s.result == nil && m.s.prompt == nil)
        #expect(m.inn.runs == 0 && m.inn.target == 5)
        try m.balls(.four)                      // tie still possible → not over
        #expect(m.s.result == nil)
        #expect(approx(m.inn.requiredRunRate, 1.2))   // 1 off 5 balls
    }

    @Test func undoingEverythingReturnsToTheToss() throws {
        var m = try startedMatch()
        try m.balls(.four, .wide(), .out(.bowled, "a1"))
        while !m.events.isEmpty { m.undo() }
        #expect(m.s == MatchState(prompt: .toss))
    }
}
