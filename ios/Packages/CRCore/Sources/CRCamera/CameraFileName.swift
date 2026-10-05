import Foundation

/// A parsed action-camera file name. Ported from the Camera Lab spike
/// (`camera-link/spikes/CameraFileNames`); the spike's tests live on in `CRCameraTests`.
///
/// Formats (see docs/CAMERA_LINK.md §2 and §3 for sources):
/// - **GoPro** (documented in the Open GoPro HTTP spec, "Media › Chapters"):
///   `G<quality><chapter><id>.<ext>`, quality `X`/`H`/`M`/`L`, chapter `01`–`99`, id `0001`–`9999`,
///   extensions `MP4` (video), `LRV` (low-res proxy), `THM` (thumbnail), `360`/`36P` (spherical).
///   Photos are `GOPR<id>.JPG`.
/// - **DJI** (observed on recent DJI cameras; **not yet checked on an Osmo Nano file**):
///   `DJI_<yyyyMMddHHmmss>_<sequence>_<suffix>.<ext>`, for example `DJI_20250731171839_0066_D.MP4`,
///   with an `LRF` low-res proxy of the same stem. Older DJI cameras use `DJI_<sequence>.<ext>`.
public struct CameraFileName: Equatable, Sendable {
    public enum Brand: String, Sendable { case gopro, dji }
    public enum Kind: String, Sendable { case video, proxy, thumbnail, photo, spherical }

    public var brand: Brand
    public var kind: Kind
    /// Upper-cased extension without the dot.
    public var fileExtension: String

    // GoPro
    /// `X` extreme, `H` high, `M` medium, `L` low (Open GoPro's "quality level").
    public var goproQuality: Character?
    /// 1 for the first (or only) chapter of a recording; GoPro splits recordings at 4 GB.
    public var chapter: Int?

    // Both
    /// GoPro media id, or the DJI sequence number.
    public var number: Int

    // DJI
    /// Camera clock time in the name (the camera's local time; no time zone in the name).
    public var recordedAt: DateComponents?
    /// The letter after the sequence (`D` in every example we have seen; meaning undocumented).
    public var djiSuffix: String?

    /// Groups every file that belongs to one recording: all GoPro chapters and the proxy and
    /// thumbnail files, or a DJI video and its `LRF` proxy.
    public var recordingKey: String {
        switch brand {
        case .gopro:
            return "gopro-\(number)"
        case .dji:
            guard let t = recordedAt, let y = t.year, let mo = t.month, let d = t.day,
                  let h = t.hour, let mi = t.minute, let s = t.second else { return "dji-\(number)" }
            return String(format: "dji-%04d%02d%02d%02d%02d%02d-%04d", y, mo, d, h, mi, s, number)
        }
    }

    /// Parses a bare file name or a path. Returns nil for anything that isn't a known pattern.
    public static func parse(_ nameOrPath: String) -> CameraFileName? {
        let name = (nameOrPath as NSString).lastPathComponent
        let dot = name.lastIndex(of: ".")
        guard let dot, dot != name.startIndex else { return nil }
        let stem = String(name[..<dot]).uppercased()
        let ext = String(name[name.index(after: dot)...]).uppercased()
        return parseGoPro(stem: stem, ext: ext) ?? parseDJI(stem: stem, ext: ext)
    }

    // MARK: GoPro

    private static func parseGoPro(stem: String, ext: String) -> CameraFileName? {
        if stem.hasPrefix("GOPR"), ext == "JPG", let id = digits(stem.dropFirst(4), count: 4) {
            return CameraFileName(brand: .gopro, kind: .photo, fileExtension: ext, goproQuality: nil,
                                  chapter: nil, number: id, recordedAt: nil, djiSuffix: nil)
        }
        let kinds: [String: Kind] = ["MP4": .video, "LRV": .proxy, "THM": .thumbnail, "360": .spherical, "36P": .spherical]
        guard stem.count == 8, stem.first == "G", let kind = kinds[ext] else { return nil }
        let chars = Array(stem)
        let quality = chars[1]
        guard "XHML".contains(quality),
              let chapter = digits(chars[2...3], count: 2), (1...99).contains(chapter),
              let id = digits(chars[4...7], count: 4), (1...9999).contains(id) else { return nil }
        return CameraFileName(brand: .gopro, kind: kind, fileExtension: ext, goproQuality: quality,
                              chapter: chapter, number: id, recordedAt: nil, djiSuffix: nil)
    }

    // MARK: DJI

    private static func parseDJI(stem: String, ext: String) -> CameraFileName? {
        let kinds: [String: Kind] = ["MP4": .video, "MOV": .video, "LRF": .proxy, "JPG": .photo, "DNG": .photo]
        guard let kind = kinds[ext], stem.hasPrefix("DJI_") else { return nil }
        let parts = stem.split(separator: "_", omittingEmptySubsequences: false).map(String.init)
        // Older form: DJI_0001
        if parts.count == 2, let seq = digits(Substring(parts[1]), count: 4) {
            return CameraFileName(brand: .dji, kind: kind, fileExtension: ext, goproQuality: nil, chapter: nil,
                                  number: seq, recordedAt: nil, djiSuffix: nil)
        }
        // Current form: DJI_yyyyMMddHHmmss_0066_D
        guard parts.count == 4, parts[1].count == 14, let seq = digits(Substring(parts[2]), count: 4),
              !parts[3].isEmpty, parts[3].allSatisfy({ $0.isLetter }),
              let time = timestamp(parts[1]) else { return nil }
        return CameraFileName(brand: .dji, kind: kind, fileExtension: ext, goproQuality: nil, chapter: nil,
                              number: seq, recordedAt: time, djiSuffix: parts[3])
    }

    private static func timestamp(_ s: String) -> DateComponents? {
        let c = Array(s)
        func n(_ r: ClosedRange<Int>) -> Int? { digits(c[r], count: r.count) }
        guard let y = n(0...3), let mo = n(4...5), let d = n(6...7),
              let h = n(8...9), let mi = n(10...11), let sec = n(12...13),
              (1...12).contains(mo), (1...31).contains(d), h < 24, mi < 60, sec < 61 else { return nil }
        let comps = DateComponents(calendar: Calendar(identifier: .gregorian), year: y, month: mo, day: d,
                                   hour: h, minute: mi, second: sec)
        return comps.isValidDate ? comps : nil
    }

    private static func digits<S: Collection>(_ s: S, count: Int) -> Int? where S.Element == Character {
        guard s.count == count, s.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(String(s))
    }
}

/// One recording made of one or more video files (GoPro chapters), plus its proxy if present.
public struct CameraRecording: Equatable, Sendable {
    public var key: String
    /// Full-resolution video files in playback order (chapter 1, 2, …).
    public var videos: [String]
    /// The low-res proxy files (GoPro `LRV`, DJI `LRF`), in the same order where chapters apply.
    public var proxies: [String]

    /// Groups file names into recordings, ignoring anything that isn't a recognised camera file.
    /// Recordings come back oldest first (DJI by time in the name, GoPro by media id).
    public static func group(_ names: [String]) -> [CameraRecording] {
        var byKey: [String: [(CameraFileName, String)]] = [:]
        for name in names {
            guard let parsed = CameraFileName.parse(name) else { continue }
            byKey[parsed.recordingKey, default: []].append((parsed, name))
        }
        let recordings = byKey.map { key, files -> CameraRecording in
            let ordered = files.sorted { ($0.0.chapter ?? 0) < ($1.0.chapter ?? 0) }
            return CameraRecording(key: key,
                                   videos: ordered.filter { $0.0.kind == .video || $0.0.kind == .spherical }.map(\.1),
                                   proxies: ordered.filter { $0.0.kind == .proxy }.map(\.1))
        }
        return recordings.filter { !$0.videos.isEmpty || !$0.proxies.isEmpty }.sorted { $0.key < $1.key }
    }
}
