import Foundation
import Testing
import CRContract
@testable import CRCamera

@Suite("Import card: new camera clips since the last check")
struct ImportCardTests {
    private let lastCheck = Date(timeIntervalSince1970: 1_000_000)

    private func clip(_ name: String, after seconds: Double, bytes: Int64? = 1_000) -> CameraClipCandidate {
        CameraClipCandidate(id: name, fileName: name, createdAt: lastCheck.addingTimeInterval(seconds), durationSeconds: 60, bytes: bytes)
    }

    @Test func showsOnlyWhenOptedInWithAccess() {
        let clips = [clip("DJI_20261004101500_0001_D.MP4", after: 60)]
        #expect(ImportCardPlanner.card(candidates: clips, lastCheck: lastCheck, optedIn: false, access: .granted) == nil)
        #expect(ImportCardPlanner.card(candidates: clips, lastCheck: lastCheck, optedIn: true, access: .denied) == nil)
        #expect(ImportCardPlanner.card(candidates: clips, lastCheck: lastCheck, optedIn: true, access: .notAsked) == nil)
        #expect(ImportCardPlanner.card(candidates: clips, lastCheck: nil, optedIn: true, access: .granted) == nil)
        #expect(ImportCardPlanner.card(candidates: clips, lastCheck: lastCheck, optedIn: true, access: .granted) != nil)
    }

    @Test func onlyClipsNewerThanTheLastCheck() {
        let clips = [clip("DJI_20261004101500_0001_D.MP4", after: -60), clip("DJI_20261004101500_0002_D.MP4", after: 0)]
        #expect(ImportCardPlanner.card(candidates: clips, lastCheck: lastCheck, optedIn: true, access: .granted) == nil)
    }

    @Test func onlyRecognisedCameraVideos() {
        let clips = [clip("IMG_0001.MOV", after: 10), clip("DJI_20261004101500_0001_D.LRF", after: 20),
                     clip("Screen Recording.mov", after: 30)]
        #expect(ImportCardPlanner.card(candidates: clips, lastCheck: lastCheck, optedIn: true, access: .granted) == nil)
    }

    @Test func newestFirstWithATitle() throws {
        let clips = [clip("DJI_20261004101500_0001_D.MP4", after: 10), clip("DJI_20261004102000_0002_D.MP4", after: 20),
                     clip("IMG_0003.MOV", after: 30)]
        let card = try #require(ImportCardPlanner.card(candidates: clips, lastCheck: lastCheck, optedIn: true, access: .granted,
                                                       djiModel: .osmoNano))
        #expect(card.clips.map(\.fileName) == ["DJI_20261004102000_0002_D.MP4", "DJI_20261004101500_0001_D.MP4"])
        #expect(card.newest.fileName == "DJI_20261004102000_0002_D.MP4")
        #expect(card.title == "2 new Osmo Nano clips — analyse the latest?")
        #expect(card.totalBytes == 2_000)
        #expect(ImportCardPlanner.lastCheck(after: card, previous: lastCheck) == lastCheck.addingTimeInterval(20))
    }

    @Test func singleClipTitleAndUnknownModel() throws {
        let one = [clip("DJI_20261004101500_0001_D.MP4", after: 10, bytes: nil)]
        let card = try #require(ImportCardPlanner.card(candidates: one, lastCheck: lastCheck, optedIn: true, access: .granted))
        #expect(card.title == "New DJI camera clip — analyse?")
        #expect(card.totalBytes == nil)
        let named = try #require(ImportCardPlanner.card(candidates: one, lastCheck: lastCheck, optedIn: true, access: .granted, djiModel: .osmoNano))
        #expect(named.title == "New Osmo Nano clip — analyse?")
    }

    @Test func goproClipsAreNamedGoPro() throws {
        let card = try #require(ImportCardPlanner.card(candidates: [clip("GH010078.MP4", after: 5)], lastCheck: lastCheck,
                                                       optedIn: true, access: .granted, djiModel: .osmoNano))
        #expect(card.camera == .gopro)
        #expect(card.title == "New GoPro clip — analyse?")
    }

    @Test func turningItOnCountsTodaysClips() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let enabled = Date(timeIntervalSince1970: 1_791_300_000)   // an afternoon
        let start = ImportCardPlanner.initialLastCheck(enabledAt: enabled, calendar: cal)
        #expect(start <= enabled)
        #expect(cal.isDate(start, inSameDayAs: enabled))
        #expect(cal.component(.hour, from: start) == 0)
    }
}

@Suite("Keep only the deliveries: cut planning")
struct DeliveryCutPlanTests {
    private func delivery(_ id: String, start: Double, release: Double?, bounce: Double? = nil, end: Double) -> Delivery {
        Delivery(id: id, index: 1, timing: Delivery.Timing(start: start, release: release, bounce: bounce, end: end), overallConfidence: 0.8)
    }

    @Test func realTimePaddingAroundTheRelease() {
        let plan = DeliveryCutPlanner.plan(deliveries: [delivery("d001", start: 8, release: 10, end: 13)], fileDuration: 240)
        #expect(plan.segments == [ClipSegment(start: 9, end: 12, deliveryIDs: ["d001"])])
        #expect(plan.keptSeconds == 3)
    }

    @Test func eightTimesSlowMotionPadsInRealSeconds() {
        // 1 s before and 2 s after the release are 8 s and 16 s of the conformed file.
        let plan = DeliveryCutPlanner.plan(deliveries: [delivery("d001", start: 60, release: 80, end: 110)], fileDuration: 1_000,
                                           slowMotionFactor: 8)
        #expect(plan.segments == [ClipSegment(start: 72, end: 96, deliveryIDs: ["d001"])])
    }

    @Test func aLateBounceExtendsTheClip() {
        let plan = DeliveryCutPlanner.plan(deliveries: [delivery("d001", start: 8, release: 10, bounce: 11.2, end: 13)], fileDuration: 60)
        #expect(plan.segments.first?.end == 12.7)
    }

    @Test func closeBallsJoinAndClipsStayInsideTheFile() {
        let plan = DeliveryCutPlanner.plan(deliveries: [
            // d001 keeps 0 (clamped from −0.6) to 2.4; d002 keeps 2 to 5, so they overlap and join.
            delivery("d002", start: 2.5, release: 3, end: 5),
            delivery("d001", start: 0, release: 0.4, end: 2),
            delivery("d003", start: 58, release: 59, end: 60),
        ], fileDuration: 60)
        #expect(plan.segments == [
            ClipSegment(start: 0, end: 5, deliveryIDs: ["d001", "d002"]),
            ClipSegment(start: 58, end: 60, deliveryIDs: ["d003"]),
        ])
    }

    @Test func poseOnlyDeliveriesKeepTheirWindow() {
        let plan = DeliveryCutPlanner.plan(deliveries: [delivery("d001", start: 20, release: nil, end: 24.5)], fileDuration: 60)
        #expect(plan.segments == [ClipSegment(start: 20, end: 24.5, deliveryIDs: ["d001"])])
    }

    @Test func savingsForAFourMinuteClipWithSevenBalls() {
        // CAMERA_LINK.md §11: 7 balls × 3 s of a 4-minute clip is about 8.75 % kept.
        let deliveries = (0..<7).map { i in delivery("d\(i)", start: Double(i) * 30 + 9, release: Double(i) * 30 + 10, end: Double(i) * 30 + 13) }
        let plan = DeliveryCutPlanner.plan(deliveries: deliveries, fileDuration: 240)
        #expect(plan.segments.count == 7)
        #expect(abs(plan.keptFraction - 21.0 / 240) < 1e-9)
        #expect(plan.estimatedSavedBytes(originalBytes: 3_800_000_000) == 3_467_500_000)
    }

    @Test func noDeliveriesKeepsNothing() {
        let plan = DeliveryCutPlanner.plan(deliveries: [], fileDuration: 120)
        #expect(plan.segments.isEmpty)
        #expect(plan.keptFraction == 0)
    }
}
