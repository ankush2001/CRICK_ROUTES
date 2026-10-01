import Foundation
import CRScoring

/// Automatic local backups of the roster and every match (Cycle 1 #5). Rolling snapshots in the
/// app's own folder (`Scoring/Backups`), on this phone only: never uploaded, never shared. They
/// are not excluded from the phone's own iCloud or computer backup. Cloud backup comes with sync.
///
/// One file per snapshot, `backup-<UTC time>.crbackup`:
/// `CRBK` · 4-byte big-endian header length · header JSON (`Header`) · LZFSE-compressed JSON of
/// the roster and matches. The header is readable without unpacking the matches, so the list is
/// cheap. A snapshot identical to the newest one is not written again.
///
/// Retention: the newest `keep` snapshots (10), and at most `maxTotalBytes` (25 MB) in all,
/// always keeping the newest. A snapshot that can't be read is moved to `Scoring/Unreadable`,
/// never deleted.
final class ScoringBackups {
    enum Reason: String, Codable, Sendable {
        case launch, matchFinished, periodic, manual, beforeRestore

        var label: String {
            switch self {
            case .launch: "Automatic"
            case .matchFinished: "After a match finished"
            case .periodic: "Automatic"
            case .manual: "Backed up by you"
            case .beforeRestore: "Before a restore"
            }
        }
    }

    struct Content: Codable, Sendable {
        var players: [ScoringPlayer]
        var teams: [ScoringTeam]
        var matches: [Match]
    }

    struct Header: Codable, Sendable, Hashable {
        var format: Int
        var createdAt: Date
        var reason: Reason
        var players: Int
        var teams: Int
        var matches: Int
        /// FNV-1a of the uncompressed content, to skip writing an identical snapshot.
        var fingerprint: String
    }

    struct Info: Identifiable, Hashable, Sendable {
        var id: String { url.lastPathComponent }
        let url: URL
        let header: Header
        /// Size on disk.
        let bytes: Int
    }

    enum BackupError: LocalizedError {
        case unreadable
        var errorDescription: String? { "This backup couldn't be read." }
    }

    static let fileExtension = "crbackup"
    private static let magic = Data("CRBK".utf8)

    let folder: URL
    let unreadableFolder: URL
    let keep: Int
    let maxTotalBytes: Int
    private let fm = FileManager.default

    init(folder: URL, unreadableFolder: URL, keep: Int = 10, maxTotalBytes: Int = 25 * 1_024 * 1_024) {
        self.folder = folder
        self.unreadableFolder = unreadableFolder
        self.keep = keep
        self.maxTotalBytes = maxTotalBytes
    }

    // MARK: Listing

    /// Readable snapshots, newest first. Unreadable ones are moved aside to `Unreadable`.
    func list() -> [Info] {
        let files = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        var out: [Info] = []
        for url in files where url.pathExtension == Self.fileExtension {
            if let header = try? Self.header(of: Data(contentsOf: url, options: .mappedIfSafe)) {
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                out.append(Info(url: url, header: header, bytes: size))
            } else {
                moveAside(url)
            }
        }
        return out.sorted { ($0.header.createdAt, $0.id) > ($1.header.createdAt, $1.id) }
    }

    var newest: Info? { list().first }

    // MARK: Writing

    /// Writes a snapshot of `content` unless it's identical to the newest one, then applies
    /// retention. Returns the new snapshot, or nil when nothing needed writing.
    @discardableResult
    func write(_ content: Content, reason: Reason, now: Date = Date()) throws -> Info? {
        let sorted = Content(players: content.players, teams: content.teams, matches: content.matches.sorted { $0.id < $1.id })
        let json = try Self.encoder.encode(sorted)
        let fingerprint = Self.fnv1a(json)
        if let newest = newest, newest.header.fingerprint == fingerprint { return nil }
        let header = Header(format: 1, createdAt: now, reason: reason, players: content.players.count,
                            teams: content.teams.count, matches: content.matches.count, fingerprint: fingerprint)
        let headerData = try Self.encoder.encode(header)
        let packed = try (json as NSData).compressed(using: .lzfse) as Data
        var file = Self.magic
        withUnsafeBytes(of: UInt32(headerData.count).bigEndian) { file.append(contentsOf: $0) }
        file.append(headerData)
        file.append(packed)

        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var url = folder.appendingPathComponent("backup-\(Self.stamp(now)).\(Self.fileExtension)")
        var n = 1
        while fm.fileExists(atPath: url.path) {
            n += 1
            url = folder.appendingPathComponent("backup-\(Self.stamp(now))-\(n).\(Self.fileExtension)")
        }
        try DurableFile.write(file, to: url)
        rotate()
        return Info(url: url, header: header, bytes: file.count)
    }

    /// Keeps the newest `keep` snapshots and at most `maxTotalBytes`, always keeping the newest.
    func rotate() {
        var all = list()
        while all.count > keep { remove(all.removeLast()) }
        while all.count > 1, all.reduce(0, { $0 + $1.bytes }) > maxTotalBytes { remove(all.removeLast()) }
    }

    /// Removes every snapshot (only for "Delete account and data").
    func deleteAll() {
        for info in list() { try? fm.removeItem(at: info.url) }
    }

    // MARK: Reading

    func read(_ info: Info) throws -> Content {
        let data = try Data(contentsOf: info.url)
        guard let (_, payloadStart) = try? Self.parse(data) else { throw BackupError.unreadable }
        do {
            let json = try (data[payloadStart...] as NSData).decompressed(using: .lzfse) as Data
            return try Self.decoder.decode(Content.self, from: json)
        } catch {
            throw BackupError.unreadable
        }
    }

    // MARK: Format

    static func header(of data: Data) throws -> Header { try parse(data).0 }

    private static func parse(_ data: Data) throws -> (Header, Int) {
        guard data.count > 8, data.prefix(4) == magic else { throw BackupError.unreadable }
        let length = data.dropFirst(4).prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        let start = data.startIndex + 8
        guard length > 0, start + length <= data.endIndex else { throw BackupError.unreadable }
        let header = try decoder.decode(Header.self, from: data[start..<(start + length)])
        return (header, start + length)
    }

    private func remove(_ info: Info) { try? fm.removeItem(at: info.url) }

    private func moveAside(_ url: URL) {
        try? fm.createDirectory(at: unreadableFolder, withIntermediateDirectories: true)
        let target = unreadableFolder.appendingPathComponent("\(Int(Date().timeIntervalSince1970))-\(url.lastPathComponent)")
        try? fm.moveItem(at: url, to: target)
    }

    private static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: date)
    }

    private static func fnv1a(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        return String(hash, radix: 16)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
