import Foundation
import CRScoring

/// The files behind `ScoringStore`, and the only code that writes them (Cycle 1 #5, "never lose
/// a match"). Every write goes through one lock, so saves from the scoring pad, the scorecard's
/// edit sheet, an import or a restore never interleave, whichever thread they come from.
///
/// Layout under `Scoring/`:
/// - `roster.json`: teams and players.
/// - `Matches/<id>.json`: each match, replaced atomically (temp file, `fsync`, rename).
/// - `Journal/<id>.jsonl`: each match's append-only journal (`MatchJournal`), one line per save,
///   flushed to disk *before* the match file is replaced. Compacted to a single snapshot line
///   once it passes `compactAfterLines`.
/// - `Unreadable/`: damaged files moved aside, never deleted.
/// - `Backups/`: rolling snapshots (`ScoringBackups`).
///
/// **Recovery at launch**, per match: if the journal replays cleanly to something different from
/// the match file, the journal is newer (it's always written first), so the match comes from the
/// journal and the file is rewritten. The same happens when the file is missing, truncated or
/// not valid JSON (a damaged file is moved to `Unreadable/` first). A journal damaged in the
/// middle is only used when there's no readable file.
nonisolated final class ScoringFiles: @unchecked Sendable {
    let root: URL
    var matchesDir: URL { root.appendingPathComponent("Matches", isDirectory: true) }
    var journalDir: URL { root.appendingPathComponent("Journal", isDirectory: true) }
    var unreadableDir: URL { root.appendingPathComponent("Unreadable", isDirectory: true) }
    var backupsDir: URL { root.appendingPathComponent("Backups", isDirectory: true) }
    var rosterURL: URL { root.appendingPathComponent("roster.json") }

    /// A journal is rewritten as one snapshot line after this many lines.
    let compactAfterLines: Int

    private let lock = NSRecursiveLock()
    /// Each match's journal as written: its line count and the match its last line leaves.
    /// nil = no usable journal yet (the next save starts one with a snapshot). Entries are worked
    /// out from this, never from a caller's copy, so interleaved saves always journal correctly.
    private var journals: [String: (lines: Int, last: Match)] = [:]
    private let fm = FileManager.default

    init(root: URL, compactAfterLines: Int = 300) {
        self.root = root
        self.compactAfterLines = compactAfterLines
        try? fm.createDirectory(at: matchesDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: journalDir, withIntermediateDirectories: true)
    }

    func matchURL(_ id: String) -> URL { matchesDir.appendingPathComponent("\(id).json") }
    func journalURL(_ id: String) -> URL { journalDir.appendingPathComponent("\(id).jsonl") }

    /// Runs `body` holding the write lock (for a restore that writes many files as one step).
    func serialized<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    // MARK: Matches

    /// Journals `new` (the change from the last journaled version), then replaces the match file.
    /// Throws only if neither the journal nor the file could be written.
    func save(_ new: Match) throws {
        try serialized {
            let id = new.id
            var journaled = false
            do {
                if let current = journals[id], current.lines < compactAfterLines {
                    let entry = MatchJournal.entry(from: current.last, to: new)
                    journals[id] = nil // until the line is safely on disk
                    try DurableFile.append(MatchJournal.line(entry, eventCount: new.events.count), to: journalURL(id))
                    journals[id] = (lines: current.lines + 1, last: new)
                } else {
                    try DurableFile.write(MatchJournal.snapshotLine(new), to: journalURL(id))
                    journals[id] = (lines: 1, last: new)
                }
                journaled = true
            } catch {
                NSLog("[scoring] journal write failed for %@: %@", id, "\(error)")
            }
            do {
                try DurableFile.write(MatchJournal.encode(new), to: matchURL(id))
            } catch {
                if journaled { return } // Safe in the journal; the next launch rewrites the file.
                throw error
            }
            if !journaled {
                // The file is newer than the journal now (and a failed append may have left half a
                // line): a stale journal must never win at launch.
                compact(new, removingOnFailure: true)
            }
        }
    }

    func delete(_ id: String) {
        serialized {
            try? fm.removeItem(at: matchURL(id))
            try? fm.removeItem(at: journalURL(id))
            journals[id] = nil
        }
    }

    // MARK: Roster

    func writeRoster(_ data: Data) throws {
        try serialized { try DurableFile.write(data, to: rosterURL) }
    }

    /// Copies an unreadable roster aside (it stays in place too, until the next save replaces it).
    func keepUnreadableRoster() {
        serialized {
            let copy = root.appendingPathComponent("roster.unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? fm.copyItem(at: rosterURL, to: copy)
        }
    }

    // MARK: Loading and recovery

    struct Loaded {
        var matches: [Match] = []
        /// Match files that couldn't be read and had no journal to recover from (left in place).
        var unreadable = 0
        /// Matches rebuilt from their journal (the file was missing, damaged or older).
        var recovered: [String] = []
    }

    func loadMatches() -> Loaded {
        serialized {
            var out = Loaded()
            let files = (try? fm.contentsOfDirectory(at: matchesDir, includingPropertiesForKeys: nil)) ?? []
            let journalFiles = (try? fm.contentsOfDirectory(at: journalDir, includingPropertiesForKeys: nil)) ?? []
            var ids = Set(files.filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent })
            ids.formUnion(journalFiles.filter { $0.pathExtension == "jsonl" }.map { $0.deletingPathExtension().lastPathComponent })

            for id in ids.sorted() {
                let fileURL = matchURL(id)
                let fileExists = fm.fileExists(atPath: fileURL.path)
                let fromFile = (try? Data(contentsOf: fileURL)).flatMap { try? MatchJournal.decodeMatch($0) }
                let recovery = (try? Data(contentsOf: journalURL(id))).map(MatchJournal.recover)
                let fromJournal = recovery?.match.flatMap { m in (try? m.state()) != nil ? m : nil }

                if let journal = fromJournal, let recovery {
                    let fileJSON = fromFile.flatMap { try? MatchJournal.encode($0) }
                    let journalJSON = try? MatchJournal.encode(journal)
                    if fromFile == nil || (recovery.isClean && fileJSON != journalJSON) {
                        // The journal is newer, or the only readable copy.
                        if fileExists && fromFile == nil { moveAside(fileURL) }
                        try? DurableFile.write(journalJSON ?? Data(), to: fileURL)
                        out.matches.append(journal)
                        out.recovered.append(id)
                        journals[id] = (lines: recovery.lines, last: journal)
                        if !recovery.isClean { copyAside(journalURL(id)) }
                        if !recovery.isClean || recovery.lines >= compactAfterLines { compact(journal) }
                        continue
                    }
                }
                if let fromFile {
                    out.matches.append(fromFile)
                    if let recovery, recovery.isClean, fromJournal != nil, recovery.lines < compactAfterLines {
                        journals[id] = (lines: recovery.lines, last: fromFile)
                    } else {
                        // No journal, a damaged one, or a long one: start again from the file.
                        if recovery != nil, recovery?.isClean == false { copyAside(journalURL(id)) }
                        compact(fromFile)
                    }
                } else if fileExists {
                    out.unreadable += 1 // Kept where it is, so nothing is lost.
                }
            }
            return out
        }
    }

    /// Rewrites `match`'s journal as one snapshot line. If that fails, the next save tries again
    /// (and with `removingOnFailure`, a journal that may be stale is removed).
    private func compact(_ match: Match, removingOnFailure: Bool = false) {
        if (try? DurableFile.write(MatchJournal.snapshotLine(match), to: journalURL(match.id))) != nil {
            journals[match.id] = (lines: 1, last: match)
        } else {
            journals[match.id] = nil
            if removingOnFailure { try? fm.removeItem(at: journalURL(match.id)) }
        }
    }

    private func moveAside(_ url: URL) {
        try? fm.createDirectory(at: unreadableDir, withIntermediateDirectories: true)
        try? fm.moveItem(at: url, to: unreadableDir.appendingPathComponent("\(Int(Date().timeIntervalSince1970))-\(url.lastPathComponent)"))
    }

    private func copyAside(_ url: URL) {
        try? fm.createDirectory(at: unreadableDir, withIntermediateDirectories: true)
        try? fm.copyItem(at: url, to: unreadableDir.appendingPathComponent("\(Int(Date().timeIntervalSince1970))-\(url.lastPathComponent)"))
    }
}
