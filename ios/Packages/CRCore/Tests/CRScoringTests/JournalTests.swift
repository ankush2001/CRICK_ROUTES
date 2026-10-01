import Foundation
import Testing
@testable import CRScoring

/// Cycle 1 #5: the crash-safe match journal.
@Suite("Match journal (#5)")
struct JournalTests {
    /// Writes the journal the way the app does: one line per save.
    struct Writer {
        var data = Data()
        var last: Match?

        mutating func save(_ match: Match) throws {
            let entry = MatchJournal.entry(from: last, to: match)
            data.append(try MatchJournal.line(entry, eventCount: match.events.count))
            last = match
        }
    }

    func json(_ m: Match?) -> Data? { m.flatMap { try? MatchJournal.encode($0) } }

    @Test func savesBecomeTheSmallestLines() throws {
        var m = try startedMatch()
        #expect(MatchJournal.entry(from: nil, to: m) == .snapshot(m))
        let before = m
        try m.balls(.four)
        #expect(MatchJournal.entry(from: before, to: m) == .append(.ball(.four)))
        #expect(MatchJournal.entry(from: m, to: before) == .undo)
        // A changed ball in place (a shot placement), or a new player, needs the whole match.
        var placed = m
        placed.replaceEvent(at: m.events.count - 1, with: .ball(BallEvent(batRuns: 4, isBoundary: true,
                                                                          shot: ShotPlacement(angleDeg: 10, distance: .outer, type: .drive))))
        #expect(MatchJournal.entry(from: m, to: placed) == .snapshot(placed))
        var added = m
        added.players.append(ScoringPlayer(id: "x1", name: "New"))
        #expect(MatchJournal.entry(from: m, to: added) == .snapshot(added))
    }

    @Test func replaysBallsUndosAndCorrections() throws {
        var w = Writer()
        var m = try startedMatch()
        try w.save(m)
        try m.balls(.four); try w.save(m)
        try m.balls(.runs(1)); try w.save(m)
        m.undo(); try w.save(m)
        try m.balls(.dot); try w.save(m)
        try m.correct(.ball(target: 2, ball: .six), by: "acc", byName: "Asha", at: Date(timeIntervalSince1970: 1_790_000_123))
        try w.save(m)

        let r = MatchJournal.recover(w.data)
        #expect(r.isClean && !r.droppedTornTail && r.lines == 6)
        #expect(json(r.match) == json(m))
        #expect(try r.match?.state() == m.state())
        #expect(r.match?.corrections.count == 1)
    }

    @Test func aTornLastLineIsDroppedAndTheMatchBeforeItComesBack() throws {
        var w = Writer()
        var m = try startedMatch()
        try w.save(m)
        try m.balls(.four); try w.save(m)
        let good = m
        try m.balls(.six); try w.save(m)
        // The app died while writing the last line: every prefix that cuts into it.
        let lastLine = try MatchJournal.line(.append(.ball(.six)), eventCount: m.events.count)
        let base = w.data.prefix(w.data.count - lastLine.count)
        for cut in 1..<(lastLine.count - 1) {
            let r = MatchJournal.recover(base + lastLine.prefix(cut))
            #expect(r.droppedTornTail && r.isClean, "cut \(cut)")
            #expect(json(r.match) == json(good), "cut \(cut)")
        }
        // Only the newline missing: the line is complete, so it counts.
        let r = MatchJournal.recover(base + lastLine.dropLast())
        #expect(json(r.match) == json(m) && !r.droppedTornTail)
    }

    @Test func aDamagedLineStopsReplayThere() throws {
        var w = Writer()
        var m = try startedMatch()
        try w.save(m)
        try m.balls(.four); try w.save(m)
        let good = m
        var data = w.data
        data.append(Data("{\"v\":1,\"n\":99,\"op\":\"append\",\"event\":{\"type\":\"ball\"}}\n".utf8)) // wrong count
        try m.balls(.dot)
        data.append(try MatchJournal.line(.append(.ball(.dot)), eventCount: m.events.count))
        let r = MatchJournal.recover(data)
        #expect(r.damagedLine == 3 && !r.isClean)
        #expect(json(r.match) == json(good))

        #expect(MatchJournal.recover(Data("not json\n".utf8)).match == nil)
        #expect(MatchJournal.recover(Data()).match == nil)
        // An append before any snapshot can't be applied.
        let orphan = try MatchJournal.line(.append(.ball(.dot)), eventCount: 1)
        #expect(MatchJournal.recover(orphan).match == nil)
    }

    @Test func durableWritesReplaceAndAppend() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("journal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("m.jsonl")
        try DurableFile.append(Data("a\n".utf8), to: url)
        try DurableFile.append(Data("b\n".utf8), to: url)
        #expect(try Data(contentsOf: url) == Data("a\nb\n".utf8))
        try DurableFile.write(Data("c\n".utf8), to: url)
        #expect(try Data(contentsOf: url) == Data("c\n".utf8))
        // No temporary files are left behind.
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["m.jsonl"])
    }
}

/// The replay fuzzer (#16) with a journal written after every step: at random points the app
/// "crashes" (the journal is cut at a random byte), and recovery must give back exactly the
/// match as it was after the last complete line.
@Suite("Journal crash fuzz (#5)")
struct JournalFuzzTests {
    @Test(arguments: 0..<2)
    func recoveryEqualsTheLiveMatchAtEveryCrashPoint(shard: Int) throws {
        let count = max(1, ReplayFuzzTests.matchCount / 4)
        var crashes = 0, torn = 0
        for n in (shard * count)..<((shard + 1) * count) {
            let seed = ReplayFuzzTests.baseSeed &+ 0x00C0_FFEE &+ UInt64(n)
            var fuzz = Fuzzer(seed: seed)
            var crashRNG = SeededRNG(seed: seed ^ 0xDEAD_BEEF)
            var journal = Data()
            var saved: Match?
            var lineEnds: [(end: Int, match: Data)] = []
            var tally = Tally()
            fuzz.onStep = { match in
                if let saved, try MatchJournal.encode(saved) == MatchJournal.encode(match) { return } // nothing changed
                let entry = MatchJournal.entry(from: saved, to: match)
                journal.append(try MatchJournal.line(entry, eventCount: match.events.count))
                saved = match
                lineEnds.append((journal.count, try MatchJournal.encode(match)))
            }
            try fuzz.run(&tally)
            // Crash at random points: anywhere inside the journal.
            for _ in 0..<8 where journal.count > 0 {
                let cut = Int.random(in: 1...journal.count, using: &crashRNG)
                let r = MatchJournal.recover(journal.prefix(cut))
                let expected = lineEnds.last { $0.end <= cut }
                guard let expected else {
                    #expect(r.match == nil, "seed \(seed) cut \(cut): nothing complete, nothing recovered")
                    continue
                }
                let atBoundary = lineEnds.contains { $0.end == cut || $0.end == cut + 1 }
                if !atBoundary { torn += 1; #expect(r.droppedTornTail, "seed \(seed) cut \(cut)") }
                #expect(r.isClean, "seed \(seed) cut \(cut)")
                let got = try r.match.map(MatchJournal.encode)
                // A cut that only loses the final newline still recovers that line.
                let next = lineEnds.first { $0.end == cut + 1 }
                #expect(got == expected.match || got == next?.match, "seed \(seed) cut \(cut): recovered match differs")
                if let m = r.match { #expect(throws: Never.self) { try m.state() } }
                crashes += 1
            }
            // The full journal is the live match.
            let full = MatchJournal.recover(journal)
            #expect(try full.match.map(MatchJournal.encode) == MatchJournal.encode(fuzz.match), "seed \(seed): full journal")
            #expect(try full.match?.state() == fuzz.match.state())
        }
        print("[journal fuzz] shard \(shard): \(count) matches, \(crashes) crash points, \(torn) torn lines")
        #expect(crashes > count * 4 && torn > 0)
    }
}
