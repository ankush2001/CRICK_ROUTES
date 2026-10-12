import Foundation
import CRContract
import CRDomain
import CRCamera

// `SessionSetup` lives in CRDomain so its backward-compatible decoding is tested.

/// A session the user created on this phone.
struct SessionRecord: Codable, Identifiable {
    enum Stage: String, Codable { case uploading, analysing, done, failed }

    var id: String
    var createdAt: Date
    var setup: SessionSetup
    var video: VideoMetadata
    var videoFileName: String
    var stage: Stage
    var result: AnalysisResult?
    /// The account that created the session (an `AccountID` raw value), `nil` for a guest or
    /// a session saved before accounts existed. Optional, so older files decode unchanged.
    var accountID: String? = nil
    /// Camera Link: where the clip came from, its true capture rate (and how we know it, e.g. the
    /// person's slow-motion answer) and lens mode. Optional, so older files decode unchanged.
    var camera: CapturedClipInfo? = nil

    static func newID() -> String {
        "ses_\(Int(Date().timeIntervalSince1970))_\(String(UInt16.random(in: .min ... .max), radix: 16))"
    }
}

/// Stores session records and their videos in Application Support (private to the app,
/// excluded from iCloud backup because videos are large). Videos are moved, never loaded into memory.
final class LocalSessionStore {
    private let root: URL
    private var sessionsDir: URL { root.appendingPathComponent("Sessions", isDirectory: true) }
    private var videosDir: URL { root.appendingPathComponent("Videos", isDirectory: true) }
    /// Live mode's logs (`LiveResultStore`), deleted with their sessions.
    var liveFolder: URL { root.appendingPathComponent("Live", isDirectory: true) }
    private let fm = FileManager.default

    init(root: URL? = nil) {
        let base = root ?? DataLocation.folder
        self.root = base
        for dir in [sessionsDir, videosDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var videos = videosDir
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? videos.setResourceValues(values)
    }

    func all() -> [SessionRecord] {
        let files = (try? fm.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(SessionRecord.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Saved sessions whose file can't be decoded (skipped by `all()`; the files are kept).
    func unreadableCount() -> Int {
        let files = ((try? fm.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
        return files.count - files.filter { (try? decoder.decode(SessionRecord.self, from: Data(contentsOf: $0))) != nil }.count
    }

    func record(_ id: String) -> SessionRecord? {
        try? decoder.decode(SessionRecord.self, from: Data(contentsOf: sessionsDir.appendingPathComponent("\(id).json")))
    }

    func save(_ record: SessionRecord) throws {
        try encoder.encode(record).write(to: sessionsDir.appendingPathComponent("\(record.id).json"), options: .atomic)
    }

    /// Replaces the stored analysis for an existing session (e.g. after the user reviewed balls).
    func saveResult(_ result: AnalysisResult) throws {
        guard var rec = record(result.sessionId) else { throw CocoaError(.fileNoSuchFile) }
        rec.result = result
        try save(rec)
    }

    /// Moves an imported/recorded file into the store and returns its stored name.
    func adoptVideo(at url: URL, sessionId: String) throws -> String {
        let name = "\(sessionId).\(url.pathExtension.isEmpty ? "mov" : url.pathExtension.lowercased())"
        let dest = videosDir.appendingPathComponent(name)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: url, to: dest)
        return name
    }

    func videoURL(for record: SessionRecord) -> URL {
        videosDir.appendingPathComponent(record.videoFileName)
    }

    /// Deletes the session and its video permanently.
    func delete(_ id: String) {
        if let r = record(id) { try? fm.removeItem(at: videoURL(for: r)) }
        try? fm.removeItem(at: sessionsDir.appendingPathComponent("\(id).json"))
        try? fm.removeItem(at: liveFolder.appendingPathComponent("\(id).json"))
    }

    // MARK: Storage (Me › Settings)

    /// Bytes on disk for a session: its video plus its record.
    func storageBytes(for record: SessionRecord) -> Int64 {
        size(of: videoURL(for: record)) + size(of: sessionsDir.appendingPathComponent("\(record.id).json"))
    }

    /// Bytes used by every stored session and video, including files no record points to.
    func totalStorageBytes() -> Int64 {
        [sessionsDir, videosDir].reduce(0) { total, dir in
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            return total + files.reduce(0) { $0 + size(of: $1) }
        }
    }

    /// Deletes every session and video the user created. Bundled examples are unaffected.
    func deleteAll() {
        for dir in [sessionsDir, videosDir, liveFolder] {
            for file in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
                try? fm.removeItem(at: file)
            }
        }
    }

    private func size(of url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    private let encoder: JSONEncoder = {
        let e = AnalysisResult.makeEncoder()
        return e
    }()
    private let decoder = AnalysisResult.makeDecoder()
}
