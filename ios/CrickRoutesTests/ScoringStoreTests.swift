import Foundation
import Testing
import CRScoring
@testable import CrickRoutes

@Suite("Scoring store")
struct ScoringStoreTests {
    // MARK: Round trip

    @Test func rosterAndMatchesSurviveARelaunch() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let asha = ScoringPlayer(id: "p_asha", name: "Asha", role: .batter, battingHand: .left, bowlingStyle: .spin)
            let ben = ScoringPlayer(id: "p_ben", name: "Ben")
            store.save(asha)
            store.save(ben)
            store.save(ScoringTeam(id: "t_1", name: "Riverside", shortName: "RIV", colorHex: "#F97316", playerIDs: [asha.id, ben.id]))
            var match = try TestMatch.started()
            try match.record(.ball(.four))
            store.save(match)

            let reopened = sb.scoringStore()
            #expect(reopened.players == [asha, ben])
            #expect(reopened.teams.map(\.id) == ["t_1"])
            #expect(reopened.team("t_1")?.playerIDs == [asha.id, ben.id])
            #expect(reopened.players(in: reopened.teams[0]).map(\.name) == ["Asha", "Ben"])
            #expect(reopened.match(match.id)?.storedJSON == match.storedJSON)
            #expect(reopened.state(of: reopened.match(match.id)!)?.currentInnings?.runs == 4)
            #expect(reopened.loadError == nil)
        }
    }

    @Test func savingAnExistingItemReplacesIt() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            store.save(ScoringPlayer(id: "p1", name: "Asha"))
            store.save(ScoringPlayer(id: "p1", name: "Asha Rao"))
            var match = try TestMatch.started()
            store.save(match)
            try match.record(.ball(.dot))
            store.save(match)
            #expect(store.players.map(\.name) == ["Asha Rao"])
            #expect(store.matches.count == 1)
            #expect(sb.scoringStore().match(match.id)?.events.count == 3)
        }
    }

    @Test func matchesByDateIsNewestFirst() {
        withSandbox { sb in
            let store = sb.scoringStore()
            let day: TimeInterval = 86_400
            let base = Date(timeIntervalSince1970: 1_790_000_000)
            for (id, days) in [("m_old", 0.0), ("m_new", 2.0), ("m_mid", 1.0)] {
                store.save(TestMatch.make(id: id, date: base.addingTimeInterval(days * day)))
            }
            #expect(store.matchesByDate.map(\.id) == ["m_new", "m_mid", "m_old"])
            #expect(sb.scoringStore().matchesByDate.map(\.id) == ["m_new", "m_mid", "m_old"])
        }
    }

    @Test func deletingAMatchRemovesItsFile() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            store.save(try TestMatch.started(id: "m_keep"))
            store.save(try TestMatch.started(id: "m_gone"))
            store.deleteMatch("m_gone")
            #expect(store.matches.map(\.id) == ["m_keep"])
            #expect(!sb.exists("Scoring/Matches/m_gone.json"))
            #expect(sb.scoringStore().matches.map(\.id) == ["m_keep"])
        }
    }

    @Test func deletingAPlayerTakesThemOffEveryTeamButNotOffPastMatches() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            store.save(ScoringPlayer(id: "h1", name: "Asha"))
            store.save(ScoringPlayer(id: "h2", name: "Ben"))
            store.save(ScoringTeam(id: "t_a", name: "A", shortName: "A", colorHex: "#F97316", playerIDs: ["h1", "h2"]))
            store.save(ScoringTeam(id: "t_b", name: "B", shortName: "B", colorHex: "#38BDF8", playerIDs: ["h1"]))
            let match = try TestMatch.started()
            store.save(match)

            store.deletePlayer("h1")
            #expect(store.player("h1") == nil)
            #expect(store.team("t_a")?.playerIDs == ["h2"])
            #expect(store.team("t_b")?.playerIDs == [])
            #expect(store.match(match.id)?.player("h1") != nil)

            store.deleteTeam("t_b")
            let reopened = sb.scoringStore()
            #expect(reopened.teams.map(\.id) == ["t_a"])
            #expect(reopened.players.map(\.id) == ["h2"])
        }
    }

    // MARK: Damaged files

    @Test func unreadableMatchFilesAreCountedReportedAndKept() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            store.save(try TestMatch.started(id: "m_ok"))
            try Data("{ not json".utf8).write(to: sb.file("Scoring/Matches/broken.json"))
            try Data("[]".utf8).write(to: sb.file("Scoring/Matches/wrong-shape.json"))
            try Data("ignored".utf8).write(to: sb.file("Scoring/Matches/notes.txt"))

            let reopened = sb.scoringStore()
            #expect(reopened.matches.map(\.id) == ["m_ok"])
            #expect(reopened.loadError == "2 saved matches couldn't be read and are hidden. The files are kept, so nothing else is affected.")
            #expect(sb.exists("Scoring/Matches/broken.json") && sb.exists("Scoring/Matches/wrong-shape.json"))

            try FileManager.default.removeItem(at: sb.file("Scoring/Matches/wrong-shape.json"))
            #expect(sb.scoringStore().loadError == "1 saved match couldn't be read and is hidden. The file is kept, so nothing else is affected.")

            reopened.dismissLoadError()
            #expect(reopened.loadError == nil)
        }
    }

    @Test func aCorruptRosterIsCopiedAsideBeforeAnythingOverwritesIt() throws {
        try withSandbox { sb in
            try FileManager.default.createDirectory(at: sb.scoringRoot, withIntermediateDirectories: true)
            let garbage = Data("{\"players\": [ {\"id\": 1} ".utf8)
            try garbage.write(to: sb.file("Scoring/roster.json"))

            let store = sb.scoringStore()
            #expect(store.players.isEmpty && store.teams.isEmpty)
            #expect(store.loadError?.hasPrefix("Your teams and players file couldn't be read, so Teams starts empty. A copy was kept on this phone.") == true)
            let backups = try FileManager.default.contentsOfDirectory(atPath: sb.scoringRoot.path).filter { $0.hasPrefix("roster.unreadable-") }
            #expect(backups.count == 1)

            // The next change rewrites roster.json; the copy still holds the original bytes.
            store.save(ScoringPlayer(id: "p1", name: "Asha"))
            #expect(try Data(contentsOf: sb.scoringRoot.appendingPathComponent(backups[0])) == garbage)
            #expect(sb.scoringStore().players.map(\.name) == ["Asha"])
        }
    }

    @Test func aCorruptRosterAndAnUnreadableMatchAreBothReported() throws {
        try withSandbox { sb in
            try FileManager.default.createDirectory(at: sb.file("Scoring/Matches"), withIntermediateDirectories: true)
            try Data("nope".utf8).write(to: sb.file("Scoring/roster.json"))
            try Data("nope".utf8).write(to: sb.file("Scoring/Matches/m.json"))
            let error = sb.scoringStore().loadError ?? ""
            #expect(error.contains("teams and players file couldn't be read"))
            #expect(error.contains("1 saved match couldn't be read"))
        }
    }

    // MARK: Stats cache

    @Test func savingAMatchInvalidatesItsCachedStateAndCareers() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            var match = try TestMatch.started()
            store.save(match)
            let players = match.players
            #expect(store.state(of: match)?.currentInnings?.runs == 0)
            #expect(store.batting("h1").runs == 0)
            #expect(store.leaderboard(.runs, players: players, limit: 1).first?.1 == 0)

            try match.record(.ball(.four))
            try match.record(.ball(.runs(1)))
            store.save(match)
            #expect(store.state(of: match)?.currentInnings?.runs == 5)
            #expect(store.batting("h1").runs == 5)
            #expect(store.bowling("a1").runsConceded == 5)
            let top = store.leaderboard(.runs, players: players, limit: 1).first
            #expect(top?.0 == "h1" && top?.1 == 5)

            store.deleteMatch(match.id)
            #expect(store.batting("h1").runs == 0)
            #expect(store.leaderboard(.runs, players: players, limit: 3).isEmpty)
        }
    }

    @Test func liveMatchIsTheNewestUnfinishedOne() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let base = Date(timeIntervalSince1970: 1_790_000_000)
            store.save(try TestMatch.finished(id: "m_done", awayWins: true, date: base.addingTimeInterval(7_200)))
            store.save(try TestMatch.started(id: "m_live_old", date: base))
            store.save(try TestMatch.started(id: "m_live_new", date: base.addingTimeInterval(3_600)))
            #expect(!store.isLive(store.match("m_done")!))
            #expect(store.isLive(store.match("m_live_old")!))
            #expect(store.liveMatch?.id == "m_live_new")
        }
    }

    @Test func newIDsArePrefixedAndDistinct() {
        let ids = (0..<50).map { _ in ScoringStore.newID("match") }
        #expect(ids.allSatisfy { $0.hasPrefix("match_") })
        #expect(Set(ids).count > 45)
    }
}

// MARK: - Example data

@Suite("Example teams and matches")
struct ExampleDataTests {
    let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test func isDeterministic() {
        let a = ExampleData.make(now: now), b = ExampleData.make(now: now)
        #expect(a.players == b.players)
        #expect(a.teams == b.teams)
        #expect(a.matches.map(\.storedJSON) == b.matches.map(\.storedJSON))
        // A different day moves the dates, not a single ball.
        let later = ExampleData.make(now: now.addingTimeInterval(86_400 * 30))
        #expect(later.matches.map { $0.events.count } == a.matches.map { $0.events.count })
        #expect(zip(later.matches, a.matches).allSatisfy { $0.config.date.timeIntervalSince($1.config.date) == 86_400 * 30 })
    }

    @Test func hasTwoElevensAndThreeCompletedMatches() throws {
        let content = ExampleData.make(now: now)
        #expect(content.players.count == 22)
        #expect(Set(content.players.map(\.id)).count == 22)
        #expect(Set(content.players.map(\.name)).count == 22)
        #expect(content.teams.count == 2)
        #expect(content.teams.allSatisfy { $0.playerIDs.count == 11 })
        #expect(content.matches.count == 3)
        for match in content.matches {
            let state = try match.state()
            #expect(state.result != nil, "\(match.id) should be finished")
            #expect(state.innings.count == 2)
        }
        #expect(content.matches.map { $0.config.date } == content.matches.map { $0.config.date }.sorted())
    }

    @Test func everyIDIsMarkedAsAnExample() {
        let content = ExampleData.make(now: now)
        #expect(content.players.allSatisfy { $0.id.rawValue.hasPrefix("example_") && ExampleData.isExample($0.id) })
        #expect(content.teams.allSatisfy { $0.id.rawValue.hasPrefix("example_") && ExampleData.isExample($0.id) })
        #expect(content.matches.allSatisfy { $0.id.hasPrefix("example_") && ExampleData.isExample(matchID: $0.id) })
        #expect(!ExampleData.isExample(PlayerID("p_example_1")))
    }

    @Test func loadingTwiceReplacesRatherThanDuplicates() {
        withSandbox { sb in
            let store = sb.scoringStore()
            #expect(!store.hasExampleData)
            store.loadExampleData(now: now)
            store.loadExampleData(now: now)
            #expect(store.hasExampleData)
            #expect(store.players.count == 22 && store.teams.count == 2 && store.matches.count == 3)
            // Stats come from the engine's replay of the example matches.
            let topScorer = store.leaderboard(.runs, players: store.players, limit: 1).first
            #expect((topScorer?.1 ?? 0) > 0)
        }
    }

    @Test func removingExamplesLeavesTheUsersOwnDataAlone() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let mine = ScoringPlayer(id: "p_mine", name: "Asha")
            store.save(mine)
            store.save(ScoringTeam(id: "t_mine", name: "Mine", shortName: "MIN", colorHex: "#EF4444", playerIDs: [mine.id]))
            store.save(try TestMatch.started(id: "m_mine"))
            store.loadExampleData(now: now)
            // An example player on the user's own team goes; the team stays.
            var team = store.team("t_mine")!
            team.playerIDs.append("example_rangers_1")
            store.save(team)

            store.removeExampleData()
            #expect(!store.hasExampleData)
            #expect(store.players.map(\.id) == [mine.id])
            #expect(store.teams.map(\.id) == ["t_mine"])
            #expect(store.team("t_mine")?.playerIDs == [mine.id])
            #expect(store.matches.map(\.id) == ["m_mine"])
            let files = try FileManager.default.contentsOfDirectory(atPath: sb.file("Scoring/Matches").path)
            #expect(files == ["m_mine.json"])
        }
    }
}
