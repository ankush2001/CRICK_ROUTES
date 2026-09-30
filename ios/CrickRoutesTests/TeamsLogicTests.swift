import Foundation
import Testing
import CRContract
import CRScoring
@testable import CrickRoutes

@Suite("Teams tab logic")
struct TeamsLogicTests {
    // MARK: Naming and colours

    @Test(arguments: [
        ("Riverside Rangers", "RR"),
        ("Strikers", "STR"),
        ("Royal Challengers Bengaluru", "RCB"),
        ("St. Kilda", "SK"),
        ("A B C D E", "ABCD"),
        ("xi", "XI"),
        ("11 Stars", "1S"),
        ("", ""),
        ("  -- ", ""),
    ])
    func shortNameSuggestions(name: String, expected: String) {
        #expect(TeamNaming.suggestShortName(name) == expected)
    }

    func team(_ id: String, hex: String) -> ScoringTeam {
        ScoringTeam(id: TeamID(id), name: id, shortName: id, colorHex: hex, playerIDs: [])
    }

    @Test func newTeamsGetAColourNoOtherTeamUses() {
        let palette = TeamPalette.colors
        #expect(TeamPalette.suggestion(avoiding: []) == palette[0])
        // Matching ignores case.
        #expect(TeamPalette.suggestion(avoiding: [team("a", hex: palette[0].hex.lowercased())]) == palette[1])
        #expect(TeamPalette.suggestion(avoiding: [team("a", hex: palette[0].hex), team("b", hex: palette[2].hex)]) == palette[1])
        // All taken: cycle by team count.
        let all = palette.enumerated().map { team("t\($0.offset)", hex: $0.element.hex) }
        #expect(TeamPalette.suggestion(avoiding: all) == palette[0])
        #expect(TeamPalette.suggestion(avoiding: all + [team("x", hex: "#000000")]) == palette[1])
        #expect(Set(palette.map { $0.hex.uppercased() }).count == palette.count)
    }

    // MARK: Records

    @Test func teamRecordCountsCompletedMatchesOnly() throws {
        let won = try TestMatch.finished(id: "m1", awayWins: true)
        let lost = try TestMatch.finished(id: "m2", awayWins: false)
        let live = try TestMatch.started(id: "m3")
        let away = TeamRecord.of(TestMatch.away, in: [won, lost, live])
        #expect(away == TeamRecord(played: 2, won: 1, lost: 1, drawn: 0))
        #expect(away.summary == "2 played · 1W 1L")
        let home = TeamRecord.of(TestMatch.home, in: [won, lost, won])
        #expect(home.summary == "3 played · 1W 2L")
        #expect(TeamRecord.of("t_nobody", in: [won]).summary == "No completed matches")
        #expect(TeamRecord(played: 4, won: 1, lost: 1, drawn: 2).summary == "4 played · 1W 1L 2T/NR")
    }

    @Test func recordsUseTheSuppliedReplay() throws {
        let won = try TestMatch.finished(id: "m1", awayWins: true)
        var replays = 0
        _ = TeamRecord.of(TestMatch.away, in: [won]) { replays += 1; return try? $0.state() }
        #expect(replays == 1)
        // A match that doesn't replay is skipped, not counted as a loss.
        #expect(TeamRecord.of(TestMatch.away, in: [won]) { _ in nil }.played == 0)
    }

    @Test func recentResultsAreOldestFirst() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let base = Date(timeIntervalSince1970: 1_790_000_000)
            store.save(try TestMatch.finished(id: "m1", awayWins: true, date: base))
            store.save(try TestMatch.finished(id: "m2", awayWins: true, date: base.addingTimeInterval(86_400)))
            store.save(try TestMatch.finished(id: "m3", awayWins: false, date: base.addingTimeInterval(2 * 86_400)))
            store.save(try TestMatch.started(id: "m4", date: base.addingTimeInterval(3 * 86_400)))
            #expect(store.recentResults(for: TestMatch.away) == ["W", "W", "L"])
            // The most recent two, still oldest first.
            #expect(store.recentResults(for: TestMatch.home, limit: 2) == ["L", "W"])
        }
    }

    // MARK: Player lines

    @Test func playerLinesAreOldestFirstWithOpponentAndNotOutMarks() throws {
        let base = Date(timeIntervalSince1970: 1_790_000_000)
        let newer = try TestMatch.finished(id: "m_new", awayWins: true, date: base.addingTimeInterval(86_400))
        let older = try TestMatch.finished(id: "m_old", awayWins: false, date: base)
        let lines = PlayerMatchLine.lines(for: "a1", in: [newer, older])
        #expect(lines.map(\.matchID) == ["m_old", "m_new"])
        #expect(lines.allSatisfy { $0.opponent == "HOM" && $0.title == "Home Club v Away Club" })
        // a1 made 7 not out in the win, and batted out the over for 0 not out in the loss.
        #expect(lines.map(\.scoreText) == ["0*", "7*"])
        #expect(lines[1].batting?.runs == 7)
        #expect(lines[0].bowling?.legalBalls == 6, "a1 bowled Home's over")

        let h1 = PlayerMatchLine.lines(for: "h1", in: [older])
        #expect(h1.first?.scoreText == "6*")
        #expect(PlayerMatchLine.lines(for: "nobody", in: [older, newer]).isEmpty)
    }

    @Test func aDismissalHasNoStar() throws {
        var m = try TestMatch.started(id: "m_out")
        try m.record(.ball(.four))
        try m.record(.ball(.out(.caught, "h1", fielder: "a2")))
        #expect(PlayerMatchLine.lines(for: "h1", in: [m]).first?.scoreText == "4")
        #expect(PlayerMatchLine.lines(for: "h3", in: [m]).first?.scoreText == nil, "in the squad, yet to bat")
    }

    // MARK: Stat text

    @Test func missingStatsShowADash() {
        #expect(StatText.none == "—")
        #expect(StatText.average(nil) == "—")
        #expect(StatText.strikeRate(nil) == "—")
        #expect(StatText.economy(nil) == "—")
        #expect(StatText.bowlingStrikeRate(nil) == "—")
        #expect(StatText.highest(BattingCareer()) == "—")
        #expect(StatText.best(BowlingCareer()) == "—")
    }

    @Test func statsAreFormattedToTheirPrecision() {
        #expect(StatText.average(34.456) == "34.46")
        #expect(StatText.strikeRate(128.57) == "128.6")
        #expect(StatText.economy(7) == "7.00")
        #expect(StatText.bowlingStrikeRate(18.25) == "18.2")
        #expect(StatText.plural(1, "match", "matches") == "1 match")
        #expect(StatText.plural(3, "wkt") == "3 wkts")
    }

    @Test func careerHighlightsFromRealMatches() throws {
        var m = try TestMatch.started(id: "m1")
        try m.record(.ball(.six))
        try m.record(.ball(.four))
        try m.record(.ball(.out(.bowled, "h1")))
        let batting = CareerStats.batting("h1", in: [m])
        #expect(StatText.highest(batting) == "10")
        #expect(StatText.highest(CareerStats.batting("h2", in: [m])) == "0*")
        let bowling = CareerStats.bowling("a1", in: [m])
        #expect(StatText.best(bowling) == "1/10")
        #expect(StatText.overs(bowling) == "0.3")
    }

    // MARK: Players

    @Test func playerInitialsAndDetails() {
        #expect(ScoringPlayer(id: "p", name: "Arjun Mehta").initials == "AM")
        #expect(ScoringPlayer(id: "p", name: "Priya").initials == "P")
        #expect(ScoringPlayer(id: "p", name: "Ruan van der Merwe").initials == "RM")
        #expect(ScoringPlayer(id: "p", name: "").initials == "?")
        #expect(ScoringPlayer(id: "p", name: "A", role: .allRounder, battingHand: .left, bowlingStyle: .spin).detailLine
                == "All-rounder · Left-hand bat · Spin")
        #expect(ScoringPlayer(id: "p", name: "A", bowlingStyle: BowlingStyle.none).detailLine == "No details yet")
        #expect(ScoringPlayer(id: "p", name: "A", battingHand: .unknown).detailLine == "No details yet")
    }
}
