import Foundation
import Photos
import Testing
import CRContract
import CRDomain
import CREngines
@testable import CrickRoutes

/// "Keep your videos": Save to Photos (with a fake library), the auto-save setting, error
/// wording and the Export session package.
@Suite("Keep your videos")
struct KeepVideosTests {
    func file(_ sb: TestSandbox, _ name: String = "video.MOV", bytes: Int = 4_096) throws -> URL {
        let url = sb.root.appendingPathComponent(name)
        try Data(repeating: 9, count: bytes).write(to: url)
        return url
    }

    // MARK: Setting

    @Test func autoSaveIsOffByDefaultAndOnlyAppliesToRecordings() throws {
        withSandbox { sb in
            #expect(KeepVideosSettings.autoSaveRecordings(in: sb.defaults) == false)
            sb.defaults.set(true, forKey: KeepVideosSettings.autoSaveRecordingsKey)
            #expect(KeepVideosSettings.autoSaveRecordings(in: sb.defaults))
        }
        #expect(KeepVideosSettings.shouldAutoSave(origin: .recorded, settingOn: true))
        #expect(!KeepVideosSettings.shouldAutoSave(origin: .picked, settingOn: true), "picked videos are already in Photos")
        #expect(!KeepVideosSettings.shouldAutoSave(origin: .recorded, settingOn: false))
        #expect(!KeepVideosSettings.shouldAutoSave(origin: .picked, settingOn: false))
    }

    /// Runs a video through the new-analysis flow with the setting as given; returns the fake
    /// library, the flow and where the app keeps the video.
    func analyse(_ sb: TestSandbox, origin: VideoOrigin, settingOn: Bool) async throws -> (FakePhotoLibrarySaver, NewAnalysisFlow, URL) {
        sb.defaults.set(settingOn, forKey: KeepVideosSettings.autoSaveRecordingsKey)
        let env = try sb.environment()
        let fake = FakePhotoLibrarySaver()
        let flow = sb.withGlobals { NewAnalysisFlow(env: env, photoSaver: fake, defaults: sb.defaults) }
        let url = sb.root.appendingPathComponent("clip.mov")
        try await TestVideo.make(at: url, seconds: 21)
        await flow.importVideo(at: url, origin: origin)
        #expect(flow.video?.origin == origin)
        flow.startPipeline()
        let finished = await waitUntil(timeout: .seconds(20)) {
            if case .finished = flow.analysis { true } else { false }
        }
        #expect(finished, "analysis: \(flow.analysis)")
        let record = try #require(env.store.record(flow.sessionId))
        return (fake, flow, env.store.videoURL(for: record))
    }

    @Test func aRecordedVideoIsCopiedToPhotosWhenTheSettingIsOn() async throws {
        try await withSandbox { sb in
            let (fake, flow, stored) = try await analyse(sb, origin: .recorded, settingOn: true)
            #expect(await waitUntil { flow.photosCopy == .saved }, "\(flow.photosCopy)")
            #expect(fake.saved == [stored])
            #expect(FileManager.default.fileExists(atPath: stored.path), "the app keeps its own copy")
        }
    }

    @Test func pickedVideosAndTheDefaultSettingNeverTouchPhotos() async throws {
        try await withSandbox { sb in
            let (fake, flow, stored) = try await analyse(sb, origin: .picked, settingOn: true)
            #expect(fake.saved.isEmpty && fake.accessRequests == 0)
            #expect(flow.photosCopy == .none)
            #expect(FileManager.default.fileExists(atPath: stored.path))
        }
        try await withSandbox { sb in
            let (fake, flow, _) = try await analyse(sb, origin: .recorded, settingOn: false)
            #expect(fake.saved.isEmpty && fake.accessRequests == 0)
            #expect(flow.photosCopy == .none)
        }
    }

    @Test func aFailedPhotosCopyDoesntStopTheAnalysis() async throws {
        try await withSandbox { sb in
            sb.defaults.set(true, forKey: KeepVideosSettings.autoSaveRecordingsKey)
            let env = try sb.environment()
            let fake = FakePhotoLibrarySaver(outcome: .denied)
            let flow = sb.withGlobals { NewAnalysisFlow(env: env, photoSaver: fake, defaults: sb.defaults) }
            let url = sb.root.appendingPathComponent("clip.mov")
            try await TestVideo.make(at: url, seconds: 21)
            await flow.importVideo(at: url, origin: .recorded)
            flow.startPipeline()
            #expect(await waitUntil(timeout: .seconds(20)) { if case .finished = flow.analysis { true } else { false } })
            #expect(await waitUntil { flow.photosCopy == .failed(.denied) }, "\(flow.photosCopy)")
            #expect(env.store.record(flow.sessionId)?.stage == .done)
            flow.startOver()
            #expect(flow.photosCopy == .none)
        }
    }

    // MARK: Save to Photos

    @Test func savingChecksTheFileAccessAndSpaceAndNeverMovesTheVideo() async throws {
        try await withSandbox { sb in
            let video = try file(sb, bytes: 4_096)

            let fake = FakePhotoLibrarySaver()
            try await SaveToPhotos(saver: fake, freeSpace: { 10_000_000_000 }).save(videoAt: video)
            #expect(fake.saved == [video])
            #expect(FileManager.default.fileExists(atPath: video.path), "a copy is added; the app's file stays")

            await #expect(throws: SaveToPhotosError.missingVideo) {
                try await SaveToPhotos(saver: FakePhotoLibrarySaver()).save(videoAt: sb.root.appendingPathComponent("gone.mov"))
            }
            await #expect(throws: SaveToPhotosError.denied) {
                try await SaveToPhotos(saver: FakePhotoLibrarySaver(outcome: .denied)).save(videoAt: video)
            }
            await #expect(throws: SaveToPhotosError.restricted) {
                try await SaveToPhotos(saver: FakePhotoLibrarySaver(outcome: .restricted)).save(videoAt: video)
            }
            // A nearly full phone is caught before Photos is asked to copy.
            let full = FakePhotoLibrarySaver()
            await #expect(throws: SaveToPhotosError.notEnoughSpace(needed: 4_096 + SaveToPhotos.headroom, free: 50_000_000)) {
                try await SaveToPhotos(saver: full, freeSpace: { 50_000_000 }).save(videoAt: video)
            }
            #expect(full.saved.isEmpty)
            // Photos itself running out of space.
            await #expect(throws: SaveToPhotosError.notEnoughSpace(needed: nil, free: nil)) {
                try await SaveToPhotos(saver: FakePhotoLibrarySaver(outcome: .noSpace), freeSpace: { nil }).save(videoAt: video)
            }
        }
    }

    @Test func errorsMapToFriendlyMessages() {
        let ph = { (code: PHPhotosError.Code) in SaveToPhotosError(NSError(domain: PHPhotosErrorDomain, code: code.rawValue)) }
        #expect(ph(.accessUserDenied) == .denied)
        #expect(ph(.accessRestricted) == .restricted)
        #expect(ph(.notEnoughSpace) == .notEnoughSpace(needed: nil, free: nil))
        #expect(ph(.invalidResource) == .unsupported)
        #expect(ph(.missingResource) == .missingVideo)
        #expect(SaveToPhotosError(CocoaError(.fileWriteOutOfSpace)) == .notEnoughSpace(needed: nil, free: nil))
        #expect(SaveToPhotosError(NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))) == .notEnoughSpace(needed: nil, free: nil))
        #expect(SaveToPhotosError(CocoaError(.fileNoSuchFile)) == .missingVideo)
        #expect(SaveToPhotosError(CocoaError(.fileReadNoSuchFile)) == .missingVideo)
        #expect(SaveToPhotosError(URLError(.timedOut)) == .failed)
        #expect(SaveToPhotosError(SaveToPhotosError.restricted) == .restricted)

        #expect(SaveToPhotosError.denied.offersSettings)
        #expect(!SaveToPhotosError.failed.offersSettings)
        #expect(SaveToPhotosError.denied.message.contains("Add Photos Only"))
        let space = SaveToPhotosError.notEnoughSpace(needed: 2_400_000_000, free: 1_100_000_000).message
        #expect(space.contains("2.4 GB") && space.contains("1.1 GB"), "\(space)")
        for error in [SaveToPhotosError.denied, .restricted, .notEnoughSpace(needed: nil, free: nil), .unsupported, .failed] {
            #expect(error.message.contains("still safe in the app"), "\(error) reassures that nothing was lost")
            #expect(!error.title.isEmpty)
        }
    }

    // MARK: Export session

    func input(_ sb: TestSandbox, result: AnalysisResult?, video: URL?, isExample: Bool = false) -> SessionExport.Input {
        SessionExport.Input(sessionId: result?.sessionId ?? "ses_1", title: "Nets · pace",
                            createdAt: Date(timeIntervalSince1970: 1_790_000_000), result: result,
                            videoURL: video, isExample: isExample)
    }

    func contents(_ folder: URL) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
    }

    @Test func theExportHasTheVideoTheContractJSONAndAReadme() throws {
        try withSandbox { sb in
            let result = try Contract.result()
            let video = try file(sb, "ses_1.MOV", bytes: 8_192)
            let folder = try SessionExport.build(input(sb, result: result, video: video), contents: .withVideo,
                                                 in: sb.root.appendingPathComponent("out"))
            #expect(try contents(folder) == ["video.mov", "analysis.json", "README.txt"])
            #expect(folder.lastPathComponent == "Crick Routes Nets - pace 2026-09-21")
            #expect(try Data(contentsOf: folder.appendingPathComponent("video.mov")) == Data(contentsOf: video))
            #expect(FileManager.default.fileExists(atPath: video.path), "the app's video stays")

            let decoded = try AnalysisResult.decode(from: Data(contentsOf: folder.appendingPathComponent("analysis.json")))
            #expect(decoded == result, "the contract format, unchanged")

            let readme = try String(contentsOf: folder.appendingPathComponent("README.txt"), encoding: .utf8)
            #expect(readme.contains("Analysis engine: Simulated"))
            #expect(readme.contains("SIMULATED: the deliveries, numbers and insights in analysis.json are example data"))
            #expect(readme.contains("- video.mov: the original video"))
            #expect(readme.contains("- analysis.json: the analysis result in the Crick Routes analysis contract format (analysisVersion \(result.analysisVersion))"))
            #expect(!readme.contains("On-device"))
        }
    }

    @Test func dataOnlyLeavesTheVideoOutAndSaysSo() throws {
        try withSandbox { sb in
            let video = try file(sb, bytes: 1_024)
            let folder = try SessionExport.build(input(sb, result: try Contract.result(), video: video), contents: .dataOnly,
                                                 in: sb.root)
            #expect(try contents(folder) == ["analysis.json", "README.txt"])
            let readme = try String(contentsOf: folder.appendingPathComponent("README.txt"), encoding: .utf8)
            #expect(readme.contains("No video: this is a data-only export. The video is still in the app."))

            // An example session has no video at all.
            let example = try SessionExport.build(input(sb, result: try Contract.result(), video: nil, isExample: true),
                                                  contents: .withVideo, in: sb.root.appendingPathComponent("ex"))
            #expect(try contents(example) == ["analysis.json", "README.txt"])
            #expect(try String(contentsOf: example.appendingPathComponent("README.txt"), encoding: .utf8)
                .contains("No video: example sessions don't have one."))

            // A video that was never analysed: no analysis.json, and the README says why.
            let unanalysed = try SessionExport.build(input(sb, result: nil, video: video), contents: .withVideo,
                                                     in: sb.root.appendingPathComponent("un"))
            #expect(try contents(unanalysed) == ["video.mov", "README.txt"])
            #expect(try String(contentsOf: unanalysed.appendingPathComponent("README.txt"), encoding: .utf8)
                .contains("Analysis: none."))
        }
    }

    @Test func theReadmeLabelsTheOnDeviceBetaEngine() throws {
        var result = try Contract.result()
        result.engine = PoseAnalysis.engineInfo
        #expect(SessionExport.engineLabel(result.engine) == "On-device (beta)")
        #expect(SessionExport.engineLabel(try Contract.result().engine) == "Simulated")
        let readme = SessionExport.readme(SessionExport.Input(sessionId: "s", title: "Nets", createdAt: .now, result: result,
                                                              videoURL: nil, isExample: false),
                                          contents: .dataOnly, videoName: nil, videoBytes: nil, now: .now)
        #expect(readme.contains("Analysis engine: On-device (beta) (\(PoseAnalysis.engineID) \(PoseAnalysis.engineVersion))"))
        #expect(readme.contains("ON-DEVICE BETA"))
        #expect(readme.contains("accuracy hasn't yet been checked"))
        #expect(!readme.contains("Simulated") && !readme.contains("SIMULATED"))
    }

    @Test func aSessionWhoseVideoIsGoneExportsWithoutOne() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            let rec = SessionRecord(id: "ses_gone", createdAt: .now, setup: SessionSetup(battingHand: .right), video: .sample,
                                    videoFileName: "ses_gone.mov", stage: .done, result: try Contract.result())
            try store.save(rec)
            let input = SessionExport.Input(record: rec, store: store)
            #expect(input.videoURL == nil)
            #expect(!input.isExample)
        }
    }
}
