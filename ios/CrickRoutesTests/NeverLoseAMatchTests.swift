import Foundation
import PDFKit
import Testing
import CRScoring
@testable import CrickRoutes

/// Cycle 1 #5, "never lose a match": the journal and recovery, serialised saves, backups and
/// the PDF/CSV export.
@Suite("Never lose a match: journal and recovery")
struct JournalRecoveryTests {
    func json(_ m: Match?) -> Data? { m.flatMap { try? MatchJournal.encode($0) } }

    /// A started match with a few balls and a correction, saved ball by ball like the pad does.
    func scored(_ store: ScoringStore) throws -> Match {
        var match = try TestMatch.started()
        store.save(match)
        for ball in [BallEvent.runs(1), .four, .dot] {
            try match.record(.ball(ball))
            store.save(match)
        }
        try match.correct(.ball(target: 2, ball: .six), by: "acc", byName: "Asha", at: Date(timeIntervalSince1970: 1_790_000_100))
        store.save(match)
        return match
    }

    @Test func everySaveIsJournaledBeforeTheFile() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            let match = try scored(store)
            let journal = try Data(contentsOf: sb.file("Scoring/Journal/m_test.jsonl"))
            let recovery = MatchJournal.recover(journal)
            #expect(recovery.isClean && recovery.lines == 5)
            #expect(json(recovery.match) == json(match))
            #expect(sb.scoringStore().recoveredMatchIDs.isEmpty, "file and journal agree: nothing to recover")
        }
    }

    @Test func aTornLastLineAndAnOlderFileRecoverTheLastCompleteBall() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            var match = try scored(store)
            let older = try Data(contentsOf: sb.file("Scoring/Matches/m_test.json"))
            try match.record(.ball(.runs(2)))
            store.save(match)
            // Killed after the journal line, before the match file was replaced, and mid-way
            // through writing the next line.
            try older.write(to: sb.file("Scoring/Matches/m_test.json"))
            try DurableFile.append(Data("{\"v\":1,\"n\":9,\"op\":\"app".utf8), to: sb.file("Scoring/Journal/m_test.jsonl"))

            let reopened = sb.scoringStore()
            #expect(reopened.recoveredMatchIDs == ["m_test"])
            #expect(json(reopened.match("m_test")) == json(match))
            #expect(reopened.loadError == nil)
            // The file was rewritten, and scoring carries on from the recovered match.
            #expect(try MatchJournal.decodeMatch(Data(contentsOf: sb.file("Scoring/Matches/m_test.json"))).events.count == match.events.count)
            try match.record(.ball(.dot))
            reopened.save(match)
            #expect(json(sb.scoringStore().match("m_test")) == json(match))
        }
    }

    @Test func aMissingMatchFileComesBackFromItsJournal() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let match = try scored(sb.scoringStore())
            try FileManager.default.removeItem(at: sb.file("Scoring/Matches/m_test.json"))
            let reopened = sb.scoringStore()
            #expect(reopened.recoveredMatchIDs == ["m_test"])
            #expect(json(reopened.match("m_test")) == json(match))
            #expect(reopened.match("m_test")?.corrections.count == 1)
            #expect(sb.exists("Scoring/Matches/m_test.json"))
        }
    }

    @Test func aCorruptMatchFileIsMovedAsideAndRecovered() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let match = try scored(sb.scoringStore())
            let url = sb.file("Scoring/Matches/m_test.json")
            let full = try Data(contentsOf: url)
            try full.prefix(full.count / 2).write(to: url) // truncated
            let reopened = sb.scoringStore()
            #expect(json(reopened.match("m_test")) == json(match))
            #expect(reopened.loadError == nil)
            let aside = try FileManager.default.contentsOfDirectory(atPath: sb.file("Scoring/Unreadable").path)
            #expect(aside.count == 1 && aside[0].hasSuffix("m_test.json"), "the damaged file is kept, not deleted")
        }
    }

    @Test func aDamagedJournalNeverBeatsAReadableFile() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let match = try scored(sb.scoringStore())
            let journal = sb.file("Scoring/Journal/m_test.jsonl")
            var lines = try String(contentsOf: journal, encoding: .utf8).split(separator: "\n").map(String.init)
            lines[1] = "garbage"
            try (lines.joined(separator: "\n") + "\n").write(to: journal, atomically: true, encoding: .utf8)
            let reopened = sb.scoringStore()
            #expect(json(reopened.match("m_test")) == json(match))
            #expect(reopened.recoveredMatchIDs.isEmpty)
            #expect(try FileManager.default.contentsOfDirectory(atPath: sb.file("Scoring/Unreadable").path).count == 1)
            // The journal starts again from the file.
            #expect(MatchJournal.recover(try Data(contentsOf: journal)).lines == 1)
        }
    }

    @Test func aCorruptFileWithNoJournalIsStillReportedAndKept() throws {
        try withSandbox { (sb: TestSandbox) throws in
            _ = try scored(sb.scoringStore())
            try FileManager.default.removeItem(at: sb.file("Scoring/Journal/m_test.jsonl"))
            try Data("{ not json".utf8).write(to: sb.file("Scoring/Matches/m_test.json"))
            let reopened = sb.scoringStore()
            #expect(reopened.matches.isEmpty)
            #expect(reopened.loadError?.contains("1 saved match couldn't be read") == true)
            #expect(sb.exists("Scoring/Matches/m_test.json"))
        }
    }

    @Test func matchesSavedBeforeJournalsExistGetOneAtLaunch() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let match = try scored(sb.scoringStore())
            try FileManager.default.removeItem(at: sb.file("Scoring/Journal"))
            let reopened = sb.scoringStore()
            #expect(json(reopened.match("m_test")) == json(match))
            #expect(MatchJournal.recover(try Data(contentsOf: sb.file("Scoring/Journal/m_test.jsonl"))).lines == 1)
        }
    }

    @Test func deletingAMatchRemovesItsJournalToo() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            _ = try scored(store)
            store.deleteMatch("m_test")
            #expect(!sb.exists("Scoring/Journal/m_test.jsonl"))
            #expect(sb.scoringStore().matches.isEmpty)
        }
    }

    @Test func longJournalsAreCompacted() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let files = ScoringFiles(root: sb.scoringRoot, compactAfterLines: 5)
            var match = try TestMatch.started(overs: 5)
            var old: Match?
            for _ in 0..<12 {
                try files.save(match)
                old = match
                try match.record(.swapStrike)
            }
            let r = MatchJournal.recover(try Data(contentsOf: files.journalURL("m_test")))
            #expect(r.lines <= 5)
            #expect(json(r.match) == json(old))
        }
    }
}

@Suite("Never lose a match: serialised saves")
struct SerialisedSaveTests {
    func json(_ m: Match?) -> Data? { m.flatMap { try? MatchJournal.encode($0) } }

    @Test func concurrentSavesFromManyThreadsNeverInterleave() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let files = ScoringFiles(root: sb.scoringRoot)
            let finals = try (0..<8).map { i -> [Match] in
                var m = try TestMatch.started(id: "m_\(i)", overs: 5)
                var all = [m]
                for _ in 0..<20 { try m.record(.swapStrike); all.append(m) }
                return all
            }
            // Eight writers, one per match, plus one writer saving whole copies of match 0.
            DispatchQueue.concurrentPerform(iterations: 9) { i in
                if i == 8 {
                    for m in finals[0].prefix(10) { try? files.save(m) }
                    return
                }
                for m in finals[i] {
                    try? files.save(m)
                }
            }
            for i in 0..<8 {
                let r = MatchJournal.recover(try Data(contentsOf: files.journalURL("m_\(i)")))
                #expect(r.isClean && !r.droppedTornTail, "match \(i): every journal line is whole")
                let file = try MatchJournal.decodeMatch(Data(contentsOf: files.matchURL("m_\(i)")))
                #expect(json(file) == json(r.match), "match \(i): file and journal agree")
                if i > 0 { #expect(json(file) == json(finals[i].last)) }
            }
            let loaded = ScoringFiles(root: sb.scoringRoot).loadMatches()
            #expect(loaded.matches.count == 8 && loaded.unreadable == 0)
        }
    }

    @Test func padAndEditSheetSavesNeverLoseEachOther() async throws {
        try await withSandbox { (sb: TestSandbox) async throws in
            let store = sb.scoringStore()
            var match = try TestMatch.started(overs: 5)
            for _ in 0..<2 { try match.record(.ball(.runs(1))) }
            store.save(match)
            let env = try sb.environment(scoring: store)
            let session = ScoringSession(match: match, store: store)
            // The pad and the edit sheet take turns as tasks on the main actor, in any order.
            await withTaskGroup(of: Void.self) { group in
                for k in 0..<4 {
                    group.addTask { @MainActor in session.ball(.dot) }
                    group.addTask { @MainActor in
                        _ = env.applyCorrection(.ball(target: 2 + (k % 2), ball: k.isMultiple(of: 2) ? .four : .runs(2)), to: match.id)
                    }
                }
            }
            let stored = try #require(store.match(match.id))
            #expect(stored.events.filter { $0 == .ball(.dot) }.count == 4, "every ball the pad recorded is saved")
            #expect(stored.corrections.count >= 1)
            session.reloadIfChanged()
            #expect(json(session.match) == json(stored))
            #expect(json(sb.scoringStore().match(match.id)) == json(stored))
        }
    }

    @Test func aStaleCopyIsNeverSavedOverANewerOne() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            var match = try TestMatch.started()
            let first = store.save(match)
            #expect(store.revision(of: match.id) == first)
            try match.record(.ball(.dot))
            let second = try #require(store.save(match, ifRevision: first))
            try match.record(.ball(.four))
            #expect(store.save(match, ifRevision: first) == nil, "based on an old revision: refused")
            #expect(store.match(match.id)?.events.count == 3 && store.revision(of: match.id) == second)
        }
    }

    @Test func thePadOnlyReloadsWhenTheRevisionChanges() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            let match = try TestMatch.started()
            store.save(match)
            let env = try sb.environment(scoring: store)
            let session = ScoringSession(match: match, store: store)
            session.ball(.runs(1))
            #expect(env.applyCorrection(.ball(target: 2, ball: .four), to: match.id) == nil)
            session.ball(.dot) // picks up the edit first, then saves on top of it
            let stored = try #require(store.match(match.id))
            #expect(stored.corrections.count == 1 && stored.events.last == .ball(.dot))
            #expect(session.state.currentInnings?.runs == 4)
        }
    }
}

/// Random scoring through the pad, with the app "killed" at random points: the files are copied
/// as they are (and sometimes the match file is lost, cut short or rolled back, or the journal's
/// last line is torn). Opening the copy must give back the live match exactly.
@Suite("Never lose a match: store crash fuzz")
struct StoreCrashFuzzTests {
    struct RNG: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    @Test(arguments: [UInt64(11), 22, 33])
    func recoveryEqualsTheLiveStateAtEveryCrash(seed: UInt64) throws {
        try withSandbox { (sb: TestSandbox) throws in
            var rng = RNG(state: seed)
            let store = sb.scoringStore()
            let env = try sb.environment(scoring: store)
            let start = try TestMatch.started(overs: 4)
            store.save(start)
            let session = ScoringSession(match: start, store: store)
            let fm = FileManager.default
            var crashes = 0
            for step in 0..<120 {
                let fileURL = sb.file("Scoring/Matches/m_test.json")
                let before = try Data(contentsOf: fileURL)
                let s = session.state
                switch s.prompt {
                case .newBowler?: if let b = s.eligibleBowlers.first { session.record(.newBowler(b)) }
                case .newBatter?: if let b = s.yetToBat.first { session.record(.newBatter(b)) }
                case .openers?:
                    let batting = session.nextBattingTeam
                    let squad = session.squad(batting), field = session.squad(session.other(batting))
                    session.record(.startInnings(batting: batting, striker: squad[0], nonStriker: squad[1], bowler: field[0]))
                case .matchOver?, .toss?: break
                case nil:
                    let roll = Int.random(in: 0..<100, using: &rng)
                    if roll < 8 { session.undo() }
                    else if roll < 18, let d = session.match.deliveries().randomElement(using: &rng), !d.ball.isRetirement {
                        _ = env.applyCorrection(.ball(target: d.eventIndex, ball: [.dot, .runs(1), .four].randomElement(using: &rng)!), to: start.id)
                    } else {
                        session.ball([.dot, .runs(1), .runs(2), .four, .six, .wide(), .byes(1)].randomElement(using: &rng)!)
                    }
                }
                guard Int.random(in: 0..<4, using: &rng) == 0 else { continue }
                // Crash now: copy the folder as it is on disk.
                crashes += 1
                let copy = sb.file("crash-\(step)/Scoring")
                try fm.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: sb.scoringRoot, to: copy)
                let file = copy.appendingPathComponent("Matches/m_test.json")
                switch Int.random(in: 0..<5, using: &rng) {
                case 1: try fm.removeItem(at: file)
                case 2: let d = try Data(contentsOf: file); try d.prefix(d.count / 3).write(to: file)
                case 3: try before.write(to: file) // the file write never happened
                case 4: try DurableFile.append(Data("{\"v\":1,\"n\":".utf8), to: copy.appendingPathComponent("Journal/m_test.jsonl"))
                default: break
                }
                let recovered = ScoringStore(root: copy).match(start.id)
                let live = try #require(store.match(start.id))
                #expect(try recovered.map(MatchJournal.encode) == MatchJournal.encode(live), "seed \(seed) step \(step)")
                #expect(try recovered?.state() == live.state())
                try fm.removeItem(at: copy.deletingLastPathComponent())
            }
            #expect(crashes > 15)
        }
    }
}

@Suite("Never lose a match: backups")
struct BackupTests {
    func content(_ n: Int) throws -> ScoringBackups.Content {
        ScoringBackups.Content(players: [ScoringPlayer(id: PlayerID("p\(n)"), name: "Player \(n)")], teams: [],
                               matches: [try TestMatch.started(id: "m_\(n)")])
    }

    func backups(_ sb: TestSandbox, keep: Int = 3, maxBytes: Int = 1 << 30) -> ScoringBackups {
        ScoringBackups(folder: sb.file("Scoring/Backups"), unreadableFolder: sb.file("Scoring/Unreadable"), keep: keep, maxTotalBytes: maxBytes)
    }

    @Test func rotationKeepsTheNewestAndSkipsIdenticalSnapshots() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let b = backups(sb)
            let base = Date(timeIntervalSince1970: 1_790_000_000)
            for n in 0..<5 { #expect(try b.write(content(n), reason: .periodic, now: base.addingTimeInterval(Double(n) * 60)) != nil) }
            #expect(try b.write(content(4), reason: .periodic, now: base.addingTimeInterval(600)) == nil, "same as the newest")
            let list = b.list()
            #expect(list.count == 3)
            #expect(list.map { $0.header.players } == [1, 1, 1])
            #expect(try b.read(list[0]).matches.map(\.id) == ["m_4"])
            #expect(try b.read(list[2]).matches.map(\.id) == ["m_2"])
            #expect(list.allSatisfy { $0.bytes > 0 && $0.bytes < 20_000 })
        }
    }

    @Test func aSizeCapAlwaysKeepsTheNewest() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let b = backups(sb, keep: 10, maxBytes: 10)
            for n in 0..<3 { try b.write(content(n), reason: .manual, now: Date(timeIntervalSince1970: 1_790_000_000 + Double(n))) }
            let list = b.list()
            #expect(list.count == 1)
            #expect(try b.read(list[0]).matches.map(\.id) == ["m_2"])
        }
    }

    @Test func anUnreadableBackupIsMovedAsideNotDeleted() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let b = backups(sb)
            try b.write(content(1), reason: .manual)
            try Data("junk".utf8).write(to: sb.file("Scoring/Backups/backup-bad.crbackup"))
            #expect(b.list().count == 1)
            let aside = try FileManager.default.contentsOfDirectory(atPath: sb.file("Scoring/Unreadable").path)
            #expect(aside.count == 1 && aside[0].hasSuffix("backup-bad.crbackup"))
        }
    }

    @Test func restoreBringsBackTheBackupAndKeepsWhatWasThere() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            store.save(ScoringPlayer(id: "p_asha", name: "Asha"))
            var kept = try TestMatch.started(id: "m_kept")
            try kept.record(.ball(.four))
            store.save(kept)
            let backup = try #require(try store.backUpNow() ?? store.listBackups().first)

            // Later changes: a new match, a removed one, a renamed player.
            store.save(try TestMatch.started(id: "m_new"))
            store.deleteMatch("m_kept")
            store.save(ScoringPlayer(id: "p_asha", name: "Asha Rao"))

            try store.restore(backup)
            #expect(store.matches.map(\.id) == ["m_kept"])
            #expect(store.players.map(\.name) == ["Asha"])
            #expect(store.state(of: store.match("m_kept")!)?.currentInnings?.runs == 4)
            let before = try #require(store.listBackups().first { $0.header.reason == .beforeRestore })
            #expect(try store.backups.read(before).matches.map(\.id) == ["m_new"])

            let reopened = sb.scoringStore()
            #expect(reopened.matches.map(\.id) == ["m_kept"] && reopened.players.map(\.name) == ["Asha"])
            #expect(!sb.exists("Scoring/Matches/m_new.json") && !sb.exists("Scoring/Journal/m_new.jsonl"))
            #expect(reopened.recoveredMatchIDs.isEmpty)
        }
    }

    @Test func automaticBackupsAtLaunchAndWhenAMatchFinishes() throws {
        try withSandbox { (sb: TestSandbox) throws in
            let store = sb.scoringStore()
            #expect(store.listBackups().isEmpty, "nothing to back up yet")
            var match = try TestMatch.started(id: "m_auto", overs: 1, players: 2)
            store.save(match)
            #expect(store.listBackups().count == 1, "the first data is backed up")
            for ball in [BallEvent.four, .runs(2), .dot, .dot, .dot, .dot] { try match.record(.ball(ball)); store.save(match) }
            #expect(store.listBackups().count == 1, "no more than every 6 hours while scoring")
            try match.record(.startInnings(batting: TestMatch.away, striker: "a1", nonStriker: "a2", bowler: "h1"))
            try match.record(.ball(.six))
            store.save(match)
            try match.record(.ball(.runs(1)))
            store.save(match)
            let list = store.listBackups()
            #expect(list.count == 2 && list.first?.header.reason == .matchFinished)

            // A relaunch soon after makes no new backup.
            let later = ScoringStore(root: sb.scoringRoot)
            #expect(later.listBackups().count == 2)
        }
    }
}

@Suite("Never lose a match: export")
struct ExportTests {
    func editedMatch() throws -> Match {
        var m = try TestMatch.finished(id: "m_export", awayWins: false)
        try m.correct(.ball(target: 2, ball: .runs(1)), by: "acc", byName: "Asha, \"the scorer\"", at: Date(timeIntervalSince1970: 1_790_000_500))
        return m
    }

    @Test func csvHasEveryBallAndTotalsMatchTheScorecard() throws {
        let match = try editedMatch()
        let state = try match.state()
        let csv = MatchExport.csv(for: match)
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines[0] == MatchExport.csvColumns.joined(separator: ","))
        let blank = try #require(lines.firstIndex(of: ""))
        let rows = lines[1..<blank].map { parse($0) }
        #expect(rows.allSatisfy { $0.count == MatchExport.csvColumns.count })
        #expect(rows.count == match.deliveries().count)
        let col = { (name: String) in MatchExport.csvColumns.firstIndex(of: name)! }
        for (i, inn) in state.innings.enumerated() {
            let mine = rows.filter { $0[col("innings")] == "\(i + 1)" }
            #expect(mine.reduce(0) { $0 + Int($1[col("runs")])! } == inn.runs, "innings \(i + 1) runs")
            #expect(mine.filter { !$0[col("wicket")].isEmpty }.count == inn.wickets)
            #expect(mine.last?[col("score")] == "\(inn.runs)/\(inn.wickets)")
        }
        #expect(rows[0][col("edited")] == "yes" && rows[0][col("bat_runs")] == "1", "the corrected first ball")
        #expect(rows.dropFirst().allSatisfy { $0[col("edited")] == "no" })
        // The change log follows, with the scorer's name quoted safely.
        #expect(lines[blank + 1] == MatchExport.changeLogColumns.joined(separator: ","))
        #expect(csv.contains("\"Asha, \"\"the scorer\"\"\""))
        #expect(csv.contains("Ball,four,1 run"))
    }

    @Test func csvFieldsAreQuotedAndFormulasDefused() {
        #expect(MatchExport.csvField("plain") == "plain")
        #expect(MatchExport.csvField("a,b") == "\"a,b\"")
        #expect(MatchExport.csvField("=SUM(A1)") == "'=SUM(A1)")
        #expect(MatchExport.csvField("-3") == "-3")
    }

    @Test func pdfIsAPrintableScorecardWithTheChangeLog() throws {
        let match = try editedMatch()
        let data = MatchExportPDF.data(for: match, now: Date(timeIntervalSince1970: 1_790_001_000))
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount >= 1)
        let text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        let state = try match.state()
        for needle in ["Home Club v Away Club", "HOME CLUB 3-0", "AWAY CLUB 0-0", state.result!.text(teams: match.teams),
                       "Change log", "ball 0.1 edited", "1*", "Bowler", "Over 1"] {
            #expect(text.contains(needle), "missing \(needle)")
        }
    }

    @Test func exportFilesAreNamedAfterTheMatch() throws {
        let match = try editedMatch()
        for format in MatchExport.Format.allCases {
            let url = try MatchExport.file(format, for: match)
            defer { try? FileManager.default.removeItem(at: url) }
            #expect(url.lastPathComponent.hasPrefix("Home Club v Away Club "))
            #expect(url.pathExtension == format.rawValue)
            #expect(try Data(contentsOf: url).count > 100)
        }
    }

    /// Splits one CSV line, honouring quotes.
    func parse(_ line: String) -> [String] {
        var out: [String] = [], field = "", quoted = false
        var chars = Array(line)[...]
        while let c = chars.popFirst() {
            if quoted {
                if c == "\"" { if chars.first == "\"" { field.append("\""); chars.removeFirst() } else { quoted = false } }
                else { field.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == "," { out.append(field); field = "" }
            else { field.append(c) }
        }
        out.append(field)
        return out
    }
}
