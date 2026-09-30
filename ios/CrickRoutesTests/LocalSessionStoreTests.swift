import Foundation
import Testing
import CRContract
import CRDomain
@testable import CrickRoutes

@Suite("Local session store")
struct LocalSessionStoreTests {
    func record(_ id: String, minutesAgo: Double = 0, result: AnalysisResult? = nil, accountID: String? = nil,
                batter: String? = nil, video: String? = nil) -> SessionRecord {
        SessionRecord(id: id, createdAt: Date(timeIntervalSince1970: 1_790_000_000 - minutesAgo * 60),
                      setup: SessionSetup(battingHand: .left, batterID: batter), video: .sample,
                      videoFileName: video ?? "\(id).mov", stage: result == nil ? .uploading : .done,
                      result: result, accountID: accountID)
    }

    /// A file standing in for a picked or recorded video.
    func tempVideo(_ sb: TestSandbox, bytes: Int = 1_000, ext: String = "MOV") throws -> URL {
        let url = sb.root.appendingPathComponent("picked-\(UUID().uuidString).\(ext)")
        try Data(repeating: 7, count: bytes).write(to: url)
        return url
    }

    @Test func adoptingAVideoMovesItIntoTheStore() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            let picked = try tempVideo(sb, bytes: 2_048)
            let name = try store.adoptVideo(at: picked, sessionId: "ses_1")
            #expect(name == "ses_1.mov")
            #expect(!FileManager.default.fileExists(atPath: picked.path))
            let stored = store.videoURL(for: record("ses_1", video: name))
            #expect(try Data(contentsOf: stored).count == 2_048)

            // Adopting again for the same session replaces the old file.
            let second = try tempVideo(sb, bytes: 10, ext: "mov")
            #expect(try store.adoptVideo(at: second, sessionId: "ses_1") == "ses_1.mov")
            #expect(try Data(contentsOf: stored).count == 10)

            // No extension: stored as .mov.
            let bare = sb.root.appendingPathComponent("bare")
            try Data([1, 2, 3]).write(to: bare)
            #expect(try store.adoptVideo(at: bare, sessionId: "ses_2") == "ses_2.mov")
        }
    }

    @Test func recordsRoundTripNewestFirst() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            let result = try Contract.result()
            try store.save(record("ses_old", minutesAgo: 30))
            try store.save(record("ses_new", minutesAgo: 1, result: result, accountID: "acc_1", batter: "p_7"))
            try store.save(record("ses_mid", minutesAgo: 10))

            let reopened = sb.sessionStore()
            #expect(reopened.all().map(\.id) == ["ses_new", "ses_mid", "ses_old"])
            let loaded = try #require(reopened.record("ses_new"))
            #expect(loaded.accountID == "acc_1")
            #expect(loaded.setup.batterID == "p_7")
            #expect(loaded.setup.battingHand == .left)
            #expect(loaded.stage == .done)
            #expect(loaded.result?.deliveries.count == result.deliveries.count)
            #expect(reopened.record("ses_missing") == nil)
        }
    }

    @Test func savingAReviewedResultReplacesTheStoredOne() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            var result = try Contract.result()
            result.sessionId = "ses_1"
            try store.save(record("ses_1", result: result))
            let first = result.deliveries[0].id
            try store.saveResult(result.applying(.reject, to: first))
            #expect(store.record("ses_1")?.result?.deliveries.first { $0.id == first }?.reviewState == .rejected)

            var other = result
            other.sessionId = "ses_unknown"
            #expect(throws: CocoaError.self) { try store.saveResult(other) }
        }
    }

    @Test func deletingASessionRemovesItsVideoToo() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            for id in ["ses_1", "ses_2"] {
                let name = try store.adoptVideo(at: try tempVideo(sb), sessionId: id)
                try store.save(record(id, video: name))
            }
            store.delete("ses_1")
            #expect(store.all().map(\.id) == ["ses_2"])
            #expect(!sb.exists("Videos/ses_1.mov"))
            #expect(!sb.exists("Sessions/ses_1.json"))
            #expect(sb.exists("Videos/ses_2.mov"))
        }
    }

    @Test func deleteAllEmptiesSessionsAndVideosIncludingStrayFiles() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            let name = try store.adoptVideo(at: try tempVideo(sb), sessionId: "ses_1")
            try store.save(record("ses_1", video: name))
            try Data(repeating: 1, count: 100).write(to: sb.file("Videos/orphan.mp4"))
            try Data("junk".utf8).write(to: sb.file("Sessions/junk.json"))

            store.deleteAll()
            #expect(store.all().isEmpty)
            #expect(store.unreadableCount() == 0)
            #expect(store.totalStorageBytes() == 0)
            #expect(try FileManager.default.contentsOfDirectory(atPath: sb.file("Videos").path).isEmpty)
        }
    }

    @Test func storageCountsVideosRecordsAndStrayFiles() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            let name = try store.adoptVideo(at: try tempVideo(sb, bytes: 5_000), sessionId: "ses_1")
            let rec = record("ses_1", video: name)
            try store.save(rec)
            let recordBytes = Int64(try Data(contentsOf: sb.file("Sessions/ses_1.json")).count)
            #expect(store.storageBytes(for: rec) == 5_000 + recordBytes)

            try Data(repeating: 1, count: 700).write(to: sb.file("Videos/orphan.mp4"))
            #expect(store.totalStorageBytes() == 5_000 + recordBytes + 700)

            // A record whose video is gone counts only itself.
            let noVideo = record("ses_2", video: "ses_2.mov")
            try store.save(noVideo)
            #expect(store.storageBytes(for: noVideo) == Int64(try Data(contentsOf: sb.file("Sessions/ses_2.json")).count))
        }
    }

    @Test func unreadableRecordsAreCountedSkippedAndKept() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            try store.save(record("ses_ok"))
            try Data("{\"id\": 3}".utf8).write(to: sb.file("Sessions/bad1.json"))
            try Data("not json".utf8).write(to: sb.file("Sessions/bad2.json"))
            try Data("ignored".utf8).write(to: sb.file("Sessions/notes.txt"))
            #expect(store.all().map(\.id) == ["ses_ok"])
            #expect(store.unreadableCount() == 2)
            #expect(sb.exists("Sessions/bad1.json"))
        }
    }

    /// Sessions saved before accounts and batter linking existed must keep opening.
    @Test func legacyRecordsWithoutAccountOrBatterStillDecode() throws {
        try withSandbox { sb in
            let store = sb.sessionStore()
            try store.save(record("ses_legacy", result: try Contract.result(), accountID: "acc_x", batter: "p_1"))
            let url = sb.file("Sessions/ses_legacy.json")
            var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            json.removeValue(forKey: "accountID")
            var setup = try #require(json["setup"] as? [String: Any])
            setup.removeValue(forKey: "batterID")
            json["setup"] = setup
            try JSONSerialization.data(withJSONObject: json).write(to: url)
            #expect(!String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("accountID"))

            let legacy = try #require(store.record("ses_legacy"))
            #expect(legacy.accountID == nil)
            #expect(legacy.setup.batterID == nil)
            #expect(legacy.result != nil)
            #expect(store.unreadableCount() == 0)
        }
    }
}

@Suite("Session repository (own sessions + bundled examples)")
struct SessionRepositoryTests {
    @Test func ownSessionsComeFirstThenTheExamples() async throws {
        try await withSandbox { sb in
            let store = sb.sessionStore()
            var result = try Contract.result()
            result.sessionId = "ses_mine"
            try store.save(SessionRecord(id: "ses_mine", createdAt: Date(timeIntervalSince1970: 1), setup: SessionSetup(batterID: "p_1"),
                                         video: .sample, videoFileName: "ses_mine.mov", stage: .done, result: result))
            try store.save(SessionRecord(id: "ses_stuck", createdAt: Date(timeIntervalSince1970: 0), setup: SessionSetup(),
                                         video: .sample, videoFileName: "ses_stuck.mov", stage: .analysing))
            let repo = CombinedSessionRepository(local: store, demos: FixtureSessionRepository())
            let all = try await repo.sessions()
            #expect(all.prefix(2).map(\.id) == ["ses_mine", "ses_stuck"])
            #expect(all[0].batterID == "p_1" && !all[0].isDemo && all[0].deliveryCount == result.deliveries.count)
            #expect(all[1].status == .processing && all[1].title == "Your video")
            #expect(all.dropFirst(2).allSatisfy { $0.isDemo })
            #expect(all.contains { $0.id == "ses_nets_pace_01" })

            // Own sessions save to disk; examples only in memory.
            #expect(repo.persistsEdits(for: "ses_mine"))
            #expect(!repo.persistsEdits(for: "ses_nets_pace_01"))
            // No video file yet: no URL.
            #expect(repo.videoURL(for: "ses_mine") == nil)
            // A session that never finished has no result to open.
            await #expect(throws: (any Error).self) { try await repo.result(for: "ses_stuck") }
        }
    }

    @Test func reviewingAnExampleKeepsTheChangeForThisRunOnly() async throws {
        let demos = FixtureSessionRepository()
        let original = try await demos.result(for: "ses_nets_pace_01")
        let id = original.deliveries[0].id
        try await demos.save(original.applying(.reject, to: id))
        #expect(try await demos.result(for: "ses_nets_pace_01").deliveries.first { $0.id == id }?.reviewState == .rejected)
        let fresh = FixtureSessionRepository()
        #expect(try await fresh.result(for: "ses_nets_pace_01").deliveries.first { $0.id == id }?.reviewState != .rejected)
    }
}
