import Foundation

/// A match's crash-safe journal (Cycle 1 #5, "never lose a match"): an append-only log with one
/// JSON line per change, written and flushed to disk *before* the match file is replaced. If the
/// app is killed between the two writes, or the match file is lost or damaged, replaying the
/// journal gives back the match exactly as it was after the last complete line.
///
/// Lines, each ending in `\n`:
/// - `{"v":1,"n":12,"op":"snapshot","match":{…}}`: the whole match (the first line, and after
///   any change that isn't a plain append or undo: a shot placement, a new player, a restore).
/// - `{"v":1,"n":13,"op":"append","event":{…}}`: one event recorded (a ball, an undo-able
///   step or a correction).
/// - `{"v":1,"n":12,"op":"undo"}`: the last event removed.
///
/// `n` is the match's event count after the line, so a line that doesn't fit what came before
/// is caught instead of silently replayed. A torn last line (the app died mid-write) is dropped.
/// Pure Foundation: the app's `ScoringStore` owns the files.
public enum MatchJournal {
    public static let version = 1

    public enum Entry: Sendable, Equatable {
        case snapshot(Match)
        case append(MatchEvent)
        case undo

        public static func == (a: Entry, b: Entry) -> Bool {
            switch (a, b) {
            case let (.snapshot(x), .snapshot(y)): (try? MatchJournal.encode(x)) == (try? MatchJournal.encode(y))
            case let (.append(x), .append(y)): x == y
            case (.undo, .undo): true
            default: false
            }
        }
    }

    /// What one save adds to the journal: the smallest line that turns `old` into `new`.
    /// `old == nil` (a new match, or no journal yet) always starts with a snapshot.
    public static func entry(from old: Match?, to new: Match) -> Entry {
        guard let old, old.config == new.config, old.teams == new.teams, old.players == new.players else {
            return .snapshot(new)
        }
        let a = old.events, b = new.events
        if b.count == a.count + 1, b.starts(with: a), let last = b.last { return .append(last) }
        if b.count + 1 == a.count, a.starts(with: b) { return .undo }
        return .snapshot(new)
    }

    /// One journal line (JSON and a trailing newline) for `entry`, leaving `eventCount` events.
    public static func line(_ entry: Entry, eventCount: Int) throws -> Data {
        var data = try encoder.encode(Line(v: version, n: eventCount, entry: entry))
        data.append(0x0A)
        return data
    }

    /// The journal line that replaces a whole journal with `match`.
    public static func snapshotLine(_ match: Match) throws -> Data {
        try line(.snapshot(match), eventCount: match.events.count)
    }

    /// What a journal replays to.
    public struct Recovery: Sendable {
        /// The match after the last good line, or nil if not even the first line could be read.
        public var match: Match?
        /// Lines applied.
        public var lines: Int
        /// The last line was incomplete (the app stopped mid-write) and was left out.
        public var droppedTornTail: Bool
        /// 1-based number of a damaged line *before* the end; replay stopped just before it.
        public var damagedLine: Int?

        /// Every line was applied (a torn last line is expected after a crash, so it still counts).
        public var isClean: Bool { damagedLine == nil }
    }

    /// Replays a journal's bytes. Never throws: it returns what could be recovered.
    public static func recover(_ data: Data) -> Recovery {
        var out = Recovery(match: nil, lines: 0, droppedTornTail: false, damagedLine: nil)
        let bytes = [UInt8](data)
        var start = 0
        var number = 0
        while start < bytes.count {
            let end = bytes[start...].firstIndex(of: 0x0A)
            let isTail = end == nil
            let slice = Data(bytes[start..<(end ?? bytes.count)])
            start = (end ?? bytes.count) + 1
            number += 1
            if slice.allSatisfy({ $0 == 0x20 || $0 == 0x0D }) { continue }
            guard let parsed = try? decoder.decode(Line.self, from: slice), parsed.v <= version,
                  let next = apply(parsed, to: out.match) else {
                if isTail { out.droppedTornTail = true } else { out.damagedLine = number }
                return out
            }
            out.match = next
            out.lines += 1
        }
        return out
    }

    /// The match's JSON exactly as the journal and the app's match files write it (sorted keys,
    /// ISO 8601 dates), for comparing two copies byte for byte.
    public static func encode(_ match: Match) throws -> Data {
        try encoder.encode(match)
    }

    public static func decodeMatch(_ data: Data) throws -> Match {
        try decoder.decode(Match.self, from: data)
    }

    // MARK: Lines

    private static func apply(_ line: Line, to match: Match?) -> Match? {
        var m: Match
        switch line.entry {
        case let .snapshot(s):
            m = s
        case let .append(event):
            guard var current = match else { return nil }
            current.events.append(event)
            m = current
        case .undo:
            guard var current = match, !current.events.isEmpty else { return nil }
            current.events.removeLast()
            m = current
        }
        return m.events.count == line.n ? m : nil
    }

    private struct Line: Codable {
        var v: Int
        var n: Int
        var entry: Entry

        init(v: Int, n: Int, entry: Entry) {
            self.v = v
            self.n = n
            self.entry = entry
        }

        private enum Keys: String, CodingKey { case v, n, op, match, event }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            v = try c.decode(Int.self, forKey: .v)
            n = try c.decode(Int.self, forKey: .n)
            switch try c.decode(String.self, forKey: .op) {
            case "snapshot": entry = .snapshot(try c.decode(Match.self, forKey: .match))
            case "append": entry = .append(try c.decode(MatchEvent.self, forKey: .event))
            case "undo": entry = .undo
            case let op: throw DecodingError.dataCorruptedError(forKey: .op, in: c, debugDescription: "Unknown journal op \(op)")
            }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(v, forKey: .v)
            try c.encode(n, forKey: .n)
            switch entry {
            case let .snapshot(m):
                try c.encode("snapshot", forKey: .op)
                try c.encode(m, forKey: .match)
            case let .append(e):
                try c.encode("append", forKey: .op)
                try c.encode(e, forKey: .event)
            case .undo:
                try c.encode("undo", forKey: .op)
            }
        }
    }

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    private static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

/// Durable file writes for scoring data: the bytes are flushed to disk (`fsync`) before the call
/// returns, and a replaced file is swapped in atomically, so a crash leaves either the old file
/// or the new one, never half of each.
public enum DurableFile {
    /// Appends `data` to the end of `url` (creating it) and flushes it to disk.
    public static func append(_ data: Data, to url: URL) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            guard fm.createFile(atPath: url.path, contents: nil) else { throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path]) }
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
        try handle.synchronize()
    }

    /// Writes `data` to a temporary file next to `url`, flushes it, then renames it over `url`.
    public static func write(_ data: Data, to url: URL) throws {
        let temp = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString.prefix(8)).tmp")
        let fm = FileManager.default
        guard fm.createFile(atPath: temp.path, contents: nil) else { throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: temp.path]) }
        do {
            let handle = try FileHandle(forWritingTo: temp)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
            try handle.synchronize()
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
        guard rename(temp.path, url.path) == 0 else {
            let code = errno
            try? fm.removeItem(at: temp)
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }
}
