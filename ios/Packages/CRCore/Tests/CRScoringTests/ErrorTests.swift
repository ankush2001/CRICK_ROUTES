import Foundation
import Testing
@testable import CRScoring

@Suite("Scoring errors")
struct ErrorTests {
    @Test func notExpected() throws {
        var m = makeMatch()
        #expect(m.error(.ball(.dot)) == .notExpected(.ball(.dot)))                 // before the innings
        #expect(m.error(.newBowler("b1")) == .notExpected(.newBowler("b1")))
        #expect(m.error(.swapStrike) == .notExpected(.swapStrike))
        #expect(m.error(.endInnings) == .notExpected(.endInnings))
        #expect(m.error(.toss(winner: "t9", decision: .bat)) == .notExpected(.toss(winner: "t9", decision: .bat)))
        try m.play(.toss(winner: strikers, decision: .bat))
        #expect(m.error(.toss(winner: strikers, decision: .bat)) == .notExpected(.toss(winner: strikers, decision: .bat)))
        let same = MatchEvent.startInnings(batting: strikers, striker: "a1", nonStriker: "a1", bowler: "b1")
        #expect(m.error(same) == .notExpected(same))
        try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
        let again = MatchEvent.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1")
        #expect(m.error(again) == .notExpected(again))                              // innings in progress
        #expect(m.error(.newBatter("a3")) == .notExpected(.newBatter("a3")))       // nobody is out
        #expect(m.error(.newBowler("b1")) == .notExpected(.newBowler("b1")))       // already bowling
        try m.balls(.out(.bowled, "a1"))
        #expect(m.error(.ball(.dot)) == .notExpected(.ball(.dot)))                 // new batter needed
        #expect(m.error(.newBowler("b2")) == .notExpected(.newBowler("b2")))
        #expect(m.error(.retiredHurt("a2")) == .notExpected(.retiredHurt("a2")))
        #expect(m.error(.newBatter("a2")) == .notExpected(.newBatter("a2")))       // already batting
        try m.play(.newBatter("a3"))
        try m.dots(5)
        #expect(m.error(.ball(.dot)) == .notExpected(.ball(.dot)))                 // new bowler needed
        #expect(m.error(.retiredHurt("a4")) == .notExpected(.retiredHurt("a4")))   // not at the crease
    }

    @Test func unknownPlayer() throws {
        var m = makeMatch()
        let batterFromTheWrongSide = MatchEvent.startInnings(batting: strikers, striker: "b1", nonStriker: "a2", bowler: "b2")
        #expect(m.error(batterFromTheWrongSide) == .unknownPlayer("b1"))
        let bowlerFromTheWrongSide = MatchEvent.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "a3")
        #expect(m.error(bowlerFromTheWrongSide) == .unknownPlayer("a3"))
        try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
        #expect(m.error(.ball(.out(.caught, "a1", fielder: "a5"))) == .unknownPlayer("a5"))
        #expect(m.error(.ball(.out(.bowled, "zz"))) == .unknownPlayer("zz"))
        #expect(m.error(.newBowler("a4")) == .unknownPlayer("a4"))
        #expect(m.error(.retiredHurt("b1")) == .unknownPlayer("b1"))
        try m.balls(.out(.bowled, "a1"))
        #expect(m.error(.newBatter("b3")) == .unknownPlayer("b3"))
        #expect(m.error(.newBatter("ghost")) == .unknownPlayer("ghost"))
    }

    @Test func playerAlreadyOut() throws {
        var m = try startedMatch()
        try m.balls(.out(.bowled, "a1"))
        #expect(m.error(.newBatter("a1")) == .playerAlreadyOut("a1"))
        try m.play(.newBatter("a3"))
        #expect(m.error(.ball(.out(.runOut, "a1"))) == .playerAlreadyOut("a1"))
        #expect(m.error(.retiredHurt("a1")) == .playerAlreadyOut("a1"))
    }

    @Test func consecutiveOversAndOverLimit() throws {
        var m = try startedMatch(overs: 5, maxOversPerBowler: 1)
        try m.dots(6)
        #expect(m.error(.newBowler("b1")) == .bowlerCannotBowlConsecutiveOvers("b1"))
        try m.play(.newBowler("b2"))
        try m.dots(6)
        #expect(m.error(.newBowler("b1")) == .bowlerOverLimit("b1"))
    }

    @Test func overLimitOfZeroBlocksTheOpeningBowler() {
        var m = makeMatch(maxOversPerBowler: 0)
        let start = MatchEvent.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1")
        #expect(m.error(start) == .bowlerOverLimit("b1"))
    }

    @Test(arguments: [
        BallEvent(batRuns: -1),
        BallEvent(extra: .bye, extraRuns: -2),
        BallEvent(extraRuns: 1),                                                   // extra runs without a kind
        BallEvent(batRuns: 1, extra: .wide),
        BallEvent(batRuns: 2, extra: .legBye),
        BallEvent(batRuns: 5, isBoundary: true),
        BallEvent(extra: .wide, wicket: Wicket(kind: .caught, batter: "a1")),
        BallEvent(extra: .wide, wicket: Wicket(kind: .bowled, batter: "a1")),
        BallEvent(extra: .wide, wicket: Wicket(kind: .lbw, batter: "a1")),
        BallEvent(extra: .noBall, wicket: Wicket(kind: .bowled, batter: "a1")),
        BallEvent(extra: .noBall, wicket: Wicket(kind: .stumped, batter: "a1")),
        BallEvent(extra: .legBye, extraRuns: 1, wicket: Wicket(kind: .lbw, batter: "a1")),
        BallEvent(batRuns: 2, wicket: Wicket(kind: .caught, batter: "a1")),
        BallEvent(extra: .wide, extraRuns: 1, wicket: Wicket(kind: .stumped, batter: "a1")),
        BallEvent(wicket: Wicket(kind: .bowled, batter: "a2")),                    // non-striker can't be bowled
        BallEvent(wicket: Wicket(kind: .caught, batter: "a2")),
        BallEvent(batRuns: 4, isBoundary: true, wicket: Wicket(kind: .runOut, batter: "a2")),
        BallEvent(batRuns: 1, wicket: Wicket(kind: .retiredOut, batter: "a1")),
        BallEvent(wicket: Wicket(kind: .runOut, batter: "a3")),                    // not batting yet
    ])
    func invalidBall(_ ball: BallEvent) throws {
        var m = try startedMatch()
        let error = m.error(.ball(ball))
        #expect(error?.code == "invalidBall", "\(ball) → \(String(describing: error))")
        #expect(m.events.count == 2)                                               // nothing recorded
    }

    @Test func matchOver() throws {
        var m = try startedMatch(overs: 1)
        try m.dots(6)
        try m.play(.startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a1"), .ball(.runs(1)))
        #expect(m.s.prompt == .matchOver)
        for event in [MatchEvent.ball(.dot), .endInnings, .swapStrike, .newBowler("a2"), .toss(winner: strikers, decision: .bat)] {
            #expect(m.error(event) == .matchOver)
        }
    }

    @Test func rejectedEventsLeaveTheMatchUntouched() throws {
        var m = try startedMatch()
        try m.balls(.four)
        let before = m.events
        _ = m.error(.newBatter("a3"))
        _ = m.error(.ball(BallEvent(batRuns: -4)))
        #expect(m.events == before)
        #expect(m.inn.runs == 4)
    }

    @Test func corruptStoredEventsFailToReplay() throws {
        let m = try startedMatch()
        var data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(m)) as! [String: Any]
        var events = data["events"] as! [[String: Any]]
        events.append(["type": "newBatter", "player": "a3"])
        data["events"] = events
        let decoded = try JSONDecoder().decode(Match.self, from: JSONSerialization.data(withJSONObject: data))
        #expect(throws: ScoringError.notExpected(.newBatter("a3"))) { try decoded.state() }
    }

    @Test func initRecordingValidates() {
        let m = makeMatch()
        #expect(throws: ScoringError.notExpected(.ball(.dot))) {
            try Match(config: m.config, teams: m.teams, players: m.players, recording: [.ball(.dot)])
        }
    }
}
