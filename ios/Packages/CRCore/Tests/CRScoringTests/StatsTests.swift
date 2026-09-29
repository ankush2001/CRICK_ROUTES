import Foundation
import Testing
@testable import CRScoring

/// A 1-over, 5-a-side first innings (Strikers bat, b1 bowls) built from `events`.
private func innings(_ events: MatchEvent..., overs: Int = 1, players: Int = 5, ballsPerOver: Int = 6) throws -> Match {
    var m = makeMatch(overs: overs, players: players, ballsPerOver: ballsPerOver)
    try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
    for e in events { try m.record(e) }
    return m
}

private func ball(_ b: BallEvent) -> MatchEvent { .ball(b) }

@Suite("Career stats")
struct StatsTests {
    // a1: 6 (3 balls) out · 10* (6 balls) · 0 (1 ball) out
    private func battingMatches() throws -> [Match] {
        [
            try innings(ball(.four), ball(.runs(2)), ball(.out(.bowled, "a1"))),
            try innings(ball(.six), ball(.four), ball(.dot), ball(.dot), ball(.dot), ball(.dot)),
            try innings(ball(.out(.caught, "a1", fielder: "b2"))),
        ]
    }

    @Test func battingCareer() throws {
        let c = CareerStats.batting("a1", in: try battingMatches())
        #expect(c.matches == 3 && c.innings == 3 && c.notOuts == 1 && c.dismissals == 2)
        #expect(c.runs == 16 && c.balls == 10)
        #expect(c.highest == 10 && c.highestNotOut)
        #expect(c.fours == 2 && c.sixes == 1)
        #expect(c.ducks == 1 && c.fifties == 0 && c.hundreds == 0)
        #expect(approx(c.average, 8.0))
        #expect(approx(c.strikeRate, 160.0))
    }

    @Test func noDismissalsMeansNoAverageAndNoBallsMeansNoStrikeRate() throws {
        let c = CareerStats.batting("a2", in: try battingMatches())   // a2 never faced a ball
        #expect(c.innings == 3 && c.notOuts == 3 && c.balls == 0)
        #expect(c.average == nil && c.strikeRate == nil)
        #expect(c.ducks == 0)                                          // 0* is not a duck
    }

    @Test func squadMembersWhoDidNotBatStillPlayedTheMatch() throws {
        let c = CareerStats.batting("a5", in: try battingMatches())
        #expect(c.matches == 3 && c.innings == 0 && c.highest == 0 && c.average == nil)
        #expect(CareerStats.batting("b1", in: try battingMatches()).matches == 3)
        #expect(CareerStats.batting("nobody", in: try battingMatches()) == BattingCareer())
    }

    @Test func fiftiesHundredsAndTheNotOutHighestWinsATie() throws {
        let sixes = { (n: Int) in Array(repeating: ball(.six), count: n) }
        func long(_ events: [MatchEvent]) throws -> Match {
            var m = makeMatch(overs: 1, players: 5, ballsPerOver: 30)
            try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
            for e in events { try m.record(e) }
            return m
        }
        let matches = [
            try long(sixes(8) + [ball(.runs(2)), ball(.runs(1)), ball(.out(.caught, "a2"))]),  // a1 51*
            try long(sixes(17)),                                                                // 102*
            try long(sixes(9) + [ball(.out(.bowled, "a1"))]),                                   // 54 out
        ]
        let c = CareerStats.batting("a1", in: matches)
        #expect(c.fifties == 2 && c.hundreds == 1)
        #expect(c.highest == 102 && c.highestNotOut)

        let tied = [try long(sixes(5) + [ball(.out(.bowled, "a1"))]), try long(sixes(5))]  // 30 then 30*
        let t = CareerStats.batting("a1", in: tied)
        #expect(t.highest == 30 && t.highestNotOut)
        let tiedOtherOrder = CareerStats.batting("a1", in: tied.reversed())
        #expect(tiedOtherOrder.highest == 30 && tiedOtherOrder.highestNotOut)
    }

    @Test func retiredHurtCountsAsNotOut() throws {
        let m = try innings(ball(.four), .retiredHurt("a1"))
        let c = CareerStats.batting("a1", in: [m])
        #expect(c.innings == 1 && c.notOuts == 1 && c.average == nil)
    }

    // b1: 3/4 · 3/2 · 0/0 (maiden)
    private func bowlingMatches() throws -> [Match] {
        [
            try innings(ball(.four), ball(.out(.bowled, "a1")), .newBatter("a3"), ball(.out(.bowled, "a3")),
                        .newBatter("a4"), ball(.out(.lbw, "a4")), .newBatter("a5"), ball(.dot), ball(.dot)),
            try innings(ball(.runs(2)), ball(.out(.bowled, "a1")), .newBatter("a3"), ball(.out(.bowled, "a3")),
                        .newBatter("a4"), ball(.out(.caught, "a4", fielder: "b2")), .newBatter("a5"), ball(.dot), ball(.dot)),
            try innings(ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.legByes(1)), ball(.dot)),
        ]
    }

    @Test func bowlingCareerAndBestFiguresTieBreak() throws {
        let c = CareerStats.bowling("b1", in: try bowlingMatches())
        #expect(c.innings == 3 && c.legalBalls == 18 && c.runsConceded == 6)
        #expect(c.wickets == 6 && c.maidens == 1 && c.fiveWicketHauls == 0)
        #expect(c.best?.wickets == 3 && c.best?.runs == 2)             // 3/2 beats 3/4
        #expect(approx(c.average, 1.0))
        #expect(approx(c.economy, 2.0))
        #expect(approx(c.strikeRate, 3.0))
        let reversed = CareerStats.bowling("b1", in: try bowlingMatches().reversed())
        #expect(reversed.best?.wickets == 3 && reversed.best?.runs == 2)
    }

    @Test func moreWicketsBeatFewerRunsForBest() throws {
        let matches = [
            try innings(ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot)),                // 0/0
            try innings(ball(.six), ball(.six), ball(.out(.bowled, "a1")), .newBatter("a3"), ball(.dot), ball(.dot), ball(.dot)), // 1/12
        ]
        let c = CareerStats.bowling("b1", in: matches)
        #expect(c.best?.wickets == 1 && c.best?.runs == 12)
    }

    @Test func fiveWicketHaul() throws {
        let m = try innings(ball(.out(.bowled, "a1")), .newBatter("a3"), ball(.out(.bowled, "a3")), .newBatter("a4"),
                            ball(.out(.runOut, "a4")), .newBatter("a5"), ball(.out(.bowled, "a5")), .newBatter("a6"),
                            ball(.out(.stumped, "a6")), .newBatter("a7"), ball(.out(.hitWicket, "a7")),
                            players: 7)
        let c = CareerStats.bowling("b1", in: [m])
        #expect(c.wickets == 5 && c.fiveWicketHauls == 1)             // the run out isn't his
        #expect(m.s.innings[0].isComplete)
    }

    @Test func wicketlessAndNeverBowled() throws {
        let c = CareerStats.bowling("b1", in: [try innings(ball(.four), ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot))])
        #expect(c.wickets == 0 && c.average == nil && c.strikeRate == nil)
        #expect(approx(c.economy, 4.0))
        #expect(c.best?.wickets == 0 && c.best?.runs == 4)
        let none = CareerStats.bowling("b5", in: try bowlingMatches())
        #expect(none == BowlingCareer() && none.best == nil && none.economy == nil)
    }

    @Test func onlyWidesStillCountsAsAnInningsWithNoEconomy() throws {
        let c = CareerStats.bowling("b1", in: [try innings(ball(.wide()), .endInnings)])
        #expect(c.innings == 1 && c.legalBalls == 0 && c.runsConceded == 1)
        #expect(c.economy == nil)
    }

    @Test func economyRespectsEachMatchsBallsPerOver() throws {
        let eight = try innings(ball(.four), ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot),
                                ballsPerOver: 8)                     // 4 off one 8-ball over
        let six = try innings(ball(.four), ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot))     // 4 off one 6-ball over
        let c = CareerStats.bowling("b1", in: [eight, six])
        #expect(approx(c.economy, 4.0) && approx(c.oversBowled, 2.0))
    }

    @Test func unreplayableMatchesAreSkipped() throws {
        var bad = try innings(ball(.four))
        let json = try JSONEncoder().encode(bad)
        var object = try JSONSerialization.jsonObject(with: json) as! [String: Any]
        object["events"] = [["type": "ball"]]                             // a ball before any innings
        bad = try JSONDecoder().decode(Match.self, from: JSONSerialization.data(withJSONObject: object))
        let c = CareerStats.batting("a1", in: [bad, try innings(ball(.four))])
        #expect(c.innings == 1 && c.runs == 4)
    }

    // MARK: Leaderboards

    @Test func runsAndWicketsLeaderboards() throws {
        let players = makeMatch().players
        let matches = try battingMatches() + bowlingMatches()
        let runs = CareerStats.leaderboard(.runs, players: players, matches: matches, limit: 3)
        #expect(runs.map(\.0) == ["a1", "a2", "a3"])                  // a2 and a3 both have 0; squad order breaks the tie
        #expect(runs.map(\.1) == [22, 0, 0])
        let wickets = CareerStats.leaderboard(.wickets, players: players, matches: matches, limit: 10)
        #expect(wickets.map(\.0) == ["b1"] && wickets.first?.1 == 8)   // 6 here + 2 in the batting matches
        #expect(CareerStats.leaderboard(.runs, players: players, matches: matches, limit: 0).isEmpty)
    }

    @Test func averageAndStrikeRateNeedThreeInnings() throws {
        let players = makeMatch().players
        let matches = try battingMatches()                               // a1: 3 innings, a3–a5: none
        let avg = CareerStats.leaderboard(.battingAverage, players: players, matches: matches, limit: 10)
        #expect(avg.map(\.0) == ["a1"] && approx(avg.first?.1, 8.0))    // a2 has 3 innings but no average
        let sr = CareerStats.leaderboard(.strikeRate, players: players, matches: Array(matches.prefix(2)), limit: 10)
        #expect(sr.isEmpty)                                              // only 2 innings each
        let sr3 = CareerStats.leaderboard(.strikeRate, players: players, matches: matches, limit: 10)
        #expect(sr3.map(\.0) == ["a1"] && approx(sr3.first?.1, 160.0))
    }

    @Test func economyNeedsThirtyBallsAndRanksLowestFirst() throws {
        // 10 overs: b1 and b2 alternate, 5 overs each. b1 gives a single per over; b2 bowls dots.
        var m = makeMatch(overs: 10, players: 5)
        try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
        for over in 0..<10 {
            if over > 0 { try m.record(.newBowler(over % 2 == 0 ? "b1" : "b2")) }
            try m.balls(over % 2 == 0 ? .runs(1) : .dot)
            try m.dots(5)
        }
        let short = try innings(ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot), ball(.dot))   // b1 +6 balls
        let players = makeMatch().players
        let eco = CareerStats.leaderboard(.economy, players: players, matches: [m, short], limit: 10)
        #expect(eco.map(\.0) == ["b2", "b1"])
        #expect(approx(eco[0].1, 0.0) && approx(eco[1].1, 5.0 / 6.0))
        let tooFew = CareerStats.leaderboard(.economy, players: players, matches: [short], limit: 10)
        #expect(tooFew.isEmpty)
    }
}
