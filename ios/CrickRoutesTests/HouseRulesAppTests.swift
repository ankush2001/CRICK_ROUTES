import Foundation
import Testing
import CRScoring
@testable import CrickRoutes

/// Cycle 2 #6, box cricket and house rules in the app: the pad's wall keys, stats kept apart
/// from standard cricket, the journal, sync, share cards and the PDF/CSV export.
@Suite("Box cricket and house rules (app)")
struct HouseRulesAppTests {
    /// Home batting, h1 on strike, a1 bowling, under the box preset's rules.
    static func boxMatch(id: String = "m_box", overs: Int = 2, players: Int = 4) throws -> Match {
        var m = TestMatch.make(id: id, overs: overs, players: players)
        m.config.format = .box
        m.config.maxOversPerBowler = 1
        m.config.houseRules = MatchFormat.box.preset.houseRules
        try m.record(.toss(winner: TestMatch.home, decision: .bat))
        try m.record(.startInnings(batting: TestMatch.home, striker: "h1", nonStriker: "h2", bowler: "a1"))
        return m
    }

    @Test func wallKeysRecordTheConfiguredBall() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let match = try Self.boxMatch()
            store.save(match)
            let session = ScoringSession(match: match, store: store)
            #expect(session.wallRules.map(\.zone) == [.sideWall, .backWall, .roof])
            #expect(session.hitWall(.sideWall))
            #expect(session.innings?.runs == 1 && session.state.striker == "h1")
            #expect(session.hitWall(.roof))
            #expect(session.innings?.wickets == 1 && session.state.prompt == .newBatter)
            // Saved like every ball, and the chip names the wall.
            #expect(sb.scoringStore().match("m_box")?.events == session.match.events)
            #expect(MatchText.chip(BallEvent(batRuns: 1, wall: .sideWall)) == "SW1")
            #expect(MatchText.chip(BallEvent(wicket: Wicket(kind: .caught, batter: "h1"), wall: .roof)) == "RF W")
            #expect(MatchText.spoken(BallEvent(batRuns: 2, wall: .backWall)) == "2 runs, off the back wall")
        }
    }

    @Test func theOverLimitIsExplainedPlainly() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let match = try Self.boxMatch(overs: 3)
            store.save(match)
            // a1 bowls over 1, a2 over 2; a1 can't come back for a second (cap: 1 over each).
            let session = ScoringSession(match: match, store: store)
            for _ in 0..<6 { session.ball(.dot) }
            #expect(session.record(.newBowler("a2")))
            for _ in 0..<6 { session.ball(.dot) }
            #expect(session.bowlerBlockReason("a1") == "All 1 over bowled")
            #expect(!session.record(.newBowler("a1")))
            #expect(session.message == "Player A1 has bowled all 1 over. Each bowler can bowl at most 1 over in this match. Pick someone else.")
        }
    }

    @Test func careerStatsAreStandardOnlyByDefault() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            store.save(try TestMatch.finished(id: "m_std", awayWins: true))
            var box = try Self.boxMatch(id: "m_box2")
            try box.record(.ball(.four))
            store.save(box)
            // h1 made 6 in the standard match and 4 in the box match.
            #expect(store.batting("h1").runs == 6)
            #expect(store.batting("h1", filter: .houseRules).runs == 4)
            #expect(store.batting("h1", filter: .all).runs == 10)
            #expect(store.bowling("a1").runsConceded == 6 && store.bowling("a1", filter: .houseRules).runsConceded == 4)
            let players = [ScoringPlayer(id: "h1", name: "H1")]
            #expect(store.leaderboard(.runs, players: players, limit: 3).map(\.1) == [6])
            #expect(store.leaderboard(.runs, players: players, limit: 3, filter: .all).map(\.1) == [10])
            #expect(StatsFormatPicker.isNeeded(store.matches))
        }
    }

    @Test func theJournalRecoversAHouseRulesMatch() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            var match = try Self.boxMatch()
            store.save(match)
            for ball in [BallEvent(batRuns: 1, wall: .sideWall), .noBall(), BallEvent(batRuns: 2, wall: .backWall)] {
                try match.record(.ball(ball))
                store.save(match)
            }
            try FileManager.default.removeItem(at: sb.file("Scoring/Matches/m_box.json"))
            let reopened = sb.scoringStore()
            #expect(reopened.recoveredMatchIDs == ["m_box"])
            let back = try #require(reopened.match("m_box"))
            #expect(back.config.houseRules == match.config.houseRules && back.config.format == .box)
            #expect(back.events == match.events)
            #expect(try back.state() == match.state())
        }
    }

    @Test func syncCarriesTheConfig() throws {
        var match = try Self.boxMatch()
        try match.record(.ball(BallEvent(batRuns: 1, wall: .sideWall)))
        let details = try SyncDocuments.matchDetails(match, state: try match.state(), ownerUID: "u", accounts: SyncAccountMap(links: [:]))
        let lineup = SyncDocuments.lineup(match, privacy: .default)
        let back = try SyncRebuild.match(doc: details, lineup: lineup, events: match.events)
        #expect(back.config.houseRules == match.config.houseRules && back.config.format == .box)
        #expect(try back.state() == match.state())
    }

    @Test func exportsAndCardsShowTheHouseRules() throws {
        var match = try Self.boxMatch()
        try match.record(.ball(BallEvent(batRuns: 1, wall: .sideWall)))
        let rules = try #require(match.config.houseRulesSummary)
        #expect(rules.hasPrefix("House rules: Box cricket · 4 a side · 1 over per bowler · last man standing"))
        #expect(MatchText.format(match.config) == "Box · 2 overs")

        let csv = MatchExport.csv(for: match)
        let lines = csv.components(separatedBy: "\r\n")
        let wall = try #require(MatchExport.csvColumns.firstIndex(of: "wall"))
        #expect(lines[1].components(separatedBy: ",")[wall] == "side wall")
        #expect(csv.contains(MatchExport.csvField(rules)))
        #expect(ScorecardText.text(for: match).contains(rules))

        let cards = ShareCardContent.scorecardCards(for: match, size: .square)
        #expect(!cards.isEmpty && cards.allSatisfy { $0.houseRules == rules && $0.summary.contains(rules) })
        // A standard match says nothing about house rules anywhere.
        let standard = try TestMatch.finished(id: "m_std", awayWins: false)
        #expect(standard.config.houseRulesSummary == nil && MatchText.format(standard.config) == "1 over")
        #expect(ShareCardContent.scorecardCards(for: standard, size: .square).allSatisfy { $0.houseRules == nil })
        #expect(!MatchExport.csv(for: standard).contains("House rules"))
    }

    @Test func aRetiredBatterReadsRetiredNotOut() throws {
        var m = try Self.boxMatch()
        m.config.houseRules?.retireAt = 6
        try m.record(.ball(.six))
        let line = try #require(m.state().currentInnings?.batter("h1"))
        #expect(line.retiredAtCap && MatchText.dismissal(line, in: m) == "retired not out")
    }
}
