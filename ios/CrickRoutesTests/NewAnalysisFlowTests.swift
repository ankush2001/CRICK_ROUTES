import Foundation
import Testing
import CRContract
import CRDomain
import CRScoring
@testable import CrickRoutes

@Suite("New analysis flow")
struct NewAnalysisFlowTests {
    func flow(_ sb: TestSandbox, env: AppEnvironment? = nil) throws -> NewAnalysisFlow {
        let env = try env ?? sb.environment()
        return sb.withGlobals { NewAnalysisFlow(env: env) }
    }

    @Test func startsAtSetupAndCantSkipAheadWithoutAVideo() throws {
        try withSandbox { sb in
            let flow = try flow(sb)
            #expect(flow.step == .setup)
            #expect(flow.video == nil)
            flow.go(to: .preview)
            #expect(flow.step == .setup)
            flow.go(to: .pipeline)
            #expect(flow.step == .setup)
            flow.go(to: .source)
            #expect(flow.step == .source)
            flow.back()
            #expect(flow.step == .setup)
            flow.back()
            #expect(flow.step == .setup)
        }
    }

    @Test func startingThePipelineWithoutAVideoDoesNothing() throws {
        try withSandbox { sb in
            let flow = try flow(sb)
            let id = flow.sessionId
            flow.startPipeline()
            #expect(flow.step == .setup)
            #expect(flow.upload == .idle && flow.analysis == .idle)
            #expect(!flow.isBusy)
            #expect(flow.sessionId == id)
        }
    }

    @Test func aFileThatIsntAVideoIsRefusedKindly() async throws {
        try await withSandbox { sb in
            let flow = try flow(sb)
            let url = sb.root.appendingPathComponent("notes.mov")
            try Data("not a movie".utf8).write(to: url)
            await flow.importVideo(at: url)
            #expect(flow.video == nil)
            #expect(flow.importError?.hasPrefix("We couldn't read that video.") == true)
            #expect(!flow.isImporting)
            flow.go(to: .preview)
            #expect(flow.step == .setup)
        }
    }

    @Test func aTooShortVideoCanBePreviewedButNotAnalysed() async throws {
        try await withSandbox { sb in
            let flow = try flow(sb)
            let url = sb.root.appendingPathComponent("short.mov")
            try await TestVideo.make(at: url, seconds: 2)
            flow.go(to: .source)
            await flow.importVideo(at: url)
            let video = try #require(flow.video)
            #expect(flow.step == .preview)
            #expect(abs(video.metadata.durationSeconds - 2) < 0.2)
            #expect(video.report.issues.contains { $0.code == .tooShort })
            #expect(!video.report.canAnalyse)

            flow.go(to: .pipeline)
            #expect(flow.step == .preview)
            flow.startPipeline()
            #expect(flow.step == .preview)
            #expect(flow.upload == .idle)
            #expect(sb.sessionStore().all().isEmpty)

            // Discarding deletes the temporary copy and goes back to picking.
            flow.discardVideo()
            #expect(flow.video == nil)
            #expect(flow.step == .source)
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }
    }

    /// The whole pipeline against the simulated engine: the video moves into the store, the
    /// session is saved while uploading, and the result is stored when analysis finishes.
    @Test func anAnalysableVideoRunsThroughUploadAndAnalysis() async throws {
        try await withSandbox { sb in
            let auth = sb.auth()
            try auth.createAccount(Account(id: "acc_sam", displayName: "Sam"), legacyProfileExists: false)
            let env = try sb.environment(auth: auth)
            let flow = try flow(sb, env: env)
            let url = sb.root.appendingPathComponent("nets.mov")
            try await TestVideo.make(at: url, seconds: 21)
            await flow.importVideo(at: url)
            let video = try #require(flow.video)
            #expect(video.report.canAnalyse)
            #expect(video.metadata.fps >= 24)

            let sessionID = flow.sessionId
            flow.startPipeline()
            #expect(flow.step == .pipeline)
            // Busy while uploading: can't go back, and a second start does nothing.
            #expect(await waitUntil { flow.isBusy })
            flow.back()
            #expect(flow.step == .pipeline)
            flow.startPipeline()
            #expect(flow.sessionId == sessionID)

            let finished = await waitUntil(timeout: .seconds(20)) {
                if case .finished = flow.analysis { true } else { false }
            }
            #expect(finished, "analysis state: \(flow.analysis), upload: \(flow.upload)")
            #expect(flow.upload == .done)
            #expect(!flow.isBusy)

            let record = try #require(env.store.record(sessionID))
            #expect(record.stage == .done)
            #expect(record.accountID == "acc_sam")
            #expect(record.result?.sessionId == sessionID)
            #expect(record.result?.engine.isSimulated == true)
            #expect(record.videoFileName == "\(sessionID).mov")
            #expect(env.store.all().map(\.id) == [sessionID], "one session, however often Analyse is tapped")
            // Moved, not copied.
            #expect(!FileManager.default.fileExists(atPath: url.path))
            #expect(FileManager.default.fileExists(atPath: env.store.videoURL(for: record).path))
            #expect(env.sessionsVersion >= 2)

            // Another analysis starts clean but keeps the session setup.
            flow.setup.onTripod = false
            flow.startOver()
            #expect(flow.step == .source)
            #expect(flow.video == nil)
            #expect(flow.upload == .idle && flow.analysis == .idle)
            #expect(flow.sessionId != sessionID)
            #expect(flow.setup.onTripod == false)
            #expect(env.store.record(sessionID) != nil, "starting over never deletes a saved session")
        }
    }

    @Test func batterFollowsThisIsMeUntilTheUserChooses() throws {
        try withSandbox { sb in
            let scoring = sb.scoringStore()
            scoring.save(ScoringPlayer(id: "p_me", name: "Asha", battingHand: .left))
            scoring.save(ScoringPlayer(id: "p_other", name: "Ben", battingHand: .right))
            let env = try sb.environment(scoring: scoring)
            // A guest whose Me profile says "this is me: Asha".
            sb.profiles(accountID: nil).save(MeProfile(name: "Asha", linkedPlayerID: "p_me"))
            let flow = try flow(sb, env: env)
            #expect(flow.setup.batterID == "p_me")

            flow.chooseBatter("p_other")
            #expect(flow.setup.batterID == "p_other")
            #expect(flow.setup.battingHand == .right, "a player's known hand decides off and leg side")
            sb.withGlobals { flow.refreshBatter() }
            #expect(flow.setup.batterID == "p_other", "the user's choice sticks")

            // A batter removed from the roster is dropped.
            scoring.deletePlayer("p_other")
            sb.withGlobals { flow.refreshBatter() }
            #expect(flow.setup.batterID == nil)
        }
    }

    @Test func aPlayerProfileCanStartANewAnalysisForThatPlayer() throws {
        try withSandbox { sb in
            let scoring = sb.scoringStore()
            scoring.save(ScoringPlayer(id: "p_lefty", name: "Tom", battingHand: .left))
            let flow = try flow(sb, env: try sb.environment(scoring: scoring))
            flow.go(to: .source)
            flow.startNewAnalysis(batterID: "p_lefty")
            #expect(flow.step == .setup)
            #expect(flow.setup.batterID == "p_lefty")
            #expect(flow.setup.battingHand == .left)
        }
    }

    @Test func bowlersCanBeAddedButNeverAllRemoved() throws {
        try withSandbox { sb in
            let flow = try flow(sb)
            #expect(flow.setup.bowlers.count == 1)
            flow.removeBowler(flow.setup.bowlers[0].id)
            #expect(flow.setup.bowlers.count == 1)
            flow.addBowler(Bowler(id: "bwl_2", type: .spin, arm: .left, angle: .around))
            flow.removeBowler(SessionSetup.defaultBowler.id)
            #expect(flow.setup.bowlers.map(\.id) == ["bwl_2"])
        }
    }
}
