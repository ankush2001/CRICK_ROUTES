import Foundation
import CRContract
import CREngines

/// Builds the "Export session" package: a folder with the video (optional), the analysis result
/// in the contract's JSON format and a README.txt saying what's inside and which engine made it.
/// The video is copied (an instant clone on the phone's file system); the app's copy is untouched.
nonisolated enum SessionExport {
    enum Contents: String, CaseIterable, Identifiable {
        case withVideo, dataOnly
        var id: String { rawValue }
    }

    struct Input: Sendable, Identifiable {
        var id: String { sessionId }
        var sessionId: String
        var title: String
        var createdAt: Date
        var result: AnalysisResult?
        /// The app's copy of the video, when the session has one on this phone.
        var videoURL: URL?
        /// A bundled example session (never has a video).
        var isExample: Bool
    }

    static let videoBaseName = "video"
    static let analysisFileName = "analysis.json"
    static let readmeFileName = "README.txt"
    /// From this size up, the sheet suggests a data-only export.
    static let largeVideoBytes: Int64 = 1_000_000_000

    /// Writes the package into a fresh folder under `parent` and returns the folder.
    nonisolated static func build(_ input: Input, contents: Contents, in parent: URL, now: Date = .now) throws -> URL {
        let fm = FileManager.default
        let folder = parent.appendingPathComponent(folderName(input), isDirectory: true)
        if fm.fileExists(atPath: folder.path) { try fm.removeItem(at: folder) }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)

        var videoName: String?
        if contents == .withVideo, let video = input.videoURL, fm.fileExists(atPath: video.path) {
            let name = "\(videoBaseName).\(video.pathExtension.isEmpty ? "mov" : video.pathExtension.lowercased())"
            try fm.copyItem(at: video, to: folder.appendingPathComponent(name))
            videoName = name
        }
        if let result = input.result {
            let encoder = AnalysisResult.makeEncoder()
            encoder.outputFormatting.insert(.prettyPrinted)
            try encoder.encode(result).write(to: folder.appendingPathComponent(analysisFileName), options: .atomic)
        }
        let readme = readme(input, contents: contents, videoName: videoName, videoBytes: videoName == nil ? nil : size(of: input.videoURL), now: now)
        try readme.write(to: folder.appendingPathComponent(readmeFileName), atomically: true, encoding: .utf8)
        return folder
    }

    /// "Simulated", "On-device (beta)" or the engine's id for anything else.
    nonisolated static func engineLabel(_ engine: EngineInfo) -> String {
        if engine.isSimulated { return "Simulated" }
        if engine.id == PoseAnalysis.engineID { return "On-device (beta)" }
        return engine.id
    }

    nonisolated static func readme(_ input: Input, contents: Contents, videoName: String?, videoBytes: Int64?, now: Date) -> String {
        var lines = [
            "Crick Routes session export",
            "===========================",
            "",
            "Session: \(input.title)",
            "Recorded: \(input.createdAt.formatted(date: .long, time: .shortened))",
            "Session ID: \(input.sessionId)",
            "Exported: \(now.formatted(date: .long, time: .shortened))",
            "",
        ]

        if let result = input.result {
            let label = engineLabel(result.engine)
            lines.append("Analysis engine: \(label) (\(result.engine.id) \(result.engine.version))")
            if result.engine.isSimulated {
                lines.append("SIMULATED: the deliveries, numbers and insights in analysis.json are example data from Crick Routes' simulated engine. They were not measured from this video and don't describe this batting.")
            } else if label == "On-device (beta)" {
                lines.append("ON-DEVICE BETA: measured from the batter's body movement on the phone. The ball isn't tracked yet, so ball fields say not measurable, and accuracy hasn't yet been checked against labelled clips.")
            }
            lines.append("Every measured value in analysis.json comes with a confidence from 0 to 1.")
        } else {
            lines.append("Analysis: none. This video wasn't analysed, so there's no analysis.json.")
        }
        lines.append("")

        lines.append("What's inside")
        lines.append("-------------")
        if let videoName {
            let size = videoBytes.map { " (\(ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)))" } ?? ""
            lines.append("- \(videoName): the original video, exactly as kept in the app\(size).")
        } else if input.isExample {
            lines.append("- No video: example sessions don't have one.")
        } else if contents == .dataOnly {
            lines.append("- No video: this is a data-only export. The video is still in the app.")
        } else {
            lines.append("- No video: this session's video isn't on the phone any more.")
        }
        if let result = input.result {
            lines.append("- \(analysisFileName): the analysis result in the Crick Routes analysis contract format (analysisVersion \(result.analysisVersion)).")
        }
        lines.append("- \(readmeFileName): this file.")
        lines.append("")
        lines.append("The app still has its own copy of this session. This export may show the batter, so share it only with people you trust.")
        return lines.joined(separator: "\n") + "\n"
    }

    nonisolated static func folderName(_ input: Input) -> String {
        let stamp = input.createdAt.formatted(.iso8601.year().month().day())
        let safeTitle = input.title
            .replacingOccurrences(of: "·", with: "-")
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "-")
        return "Crick Routes \(safeTitle) \(stamp)"
    }

    nonisolated static func size(of url: URL?) -> Int64? {
        guard let url, let n = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
        return Int64(n)
    }

    /// Where packages are built: the app's temporary folder, emptied before each export.
    nonisolated static var exportsFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SessionExports", isDirectory: true)
    }
}
