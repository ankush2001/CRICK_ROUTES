import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

/// Synthetic boxes shaped like the founder's 4K portrait match video (2160×3840, behind the
/// bowler): the striker about 0.075 of the frame tall at x ≈ 0.53, the keeper a step to their
/// left, and the bowler running past the lens several times taller.
enum Scene {
    static let w = 2160.0, h = 3840.0
    static let striker = PersonBox(rect: NormRect(x: 0.515, y: 0.40, width: 0.03, height: 0.075))
    static let keeper = PersonBox(rect: NormRect(x: 0.455, y: 0.395, width: 0.03, height: 0.072))
    static func bowler(x: Double) -> PersonBox { PersonBox(rect: NormRect(x: x, y: 0.05, width: 0.45, height: 0.9)) }
    static func tracker(_ hint: StrikerHint = StrikerHint(kind: .farEnd)) -> StrikerTracker {
        StrikerTracker(hint: hint, frameWidthPixels: w, frameHeightPixels: h)
    }
}

@Suite("Striker crop: picking the striker")
struct StrikerSelectionTests {
    @Test func behindTheBowlerPicksTheFarEndPersonNotTheBowler() {
        var t = Scene.tracker()
        let o = t.update([Scene.bowler(x: 0.0), Scene.keeper, Scene.striker], time: 0)
        #expect(o.gap == nil)
        #expect(o.box == Scene.striker.rect)
    }

    @Test func theBowlerRunningPastIsIgnored() {
        var t = Scene.tracker()
        _ = t.update([Scene.keeper, Scene.striker], time: 0)
        // The bowler crosses the frame, but never covers the striker's box.
        for (i, x) in [0.0, 0.02, -0.05].enumerated() {
            let o = t.update([Scene.bowler(x: x), Scene.keeper, Scene.striker], time: 0.5 * Double(i + 1))
            #expect(o.gap == nil)
            #expect(abs((o.box?.midX ?? 0) - Scene.striker.rect.midX) < 1e-9)
        }
    }

    @Test func calibrationPicksThePersonAtTheBattingCrease() {
        // Batting stumps at (0.53, 0.47), bowling stumps near the camera at (0.5, 0.95).
        let cal = Calibration(method: .tapStumpsBothEnds, imagePoints: [[0.53, 0.47], [0.5, 0.95]], homography: Array(repeating: 0, count: 9))
        let hint = StrikerHint.make(cameraPosition: .behindBowler, calibration: cal)
        guard case .calibrated(let foot, _) = hint.kind else { Issue.record("expected a calibrated hint"); return }
        #expect(foot.y > 0.47)   // the popping crease is in front of the stumps
        // The keeper stands behind the stumps (feet higher in the picture), the non-striker and
        // umpire near the camera.
        let keeper = PersonBox(rect: NormRect(x: 0.53, y: 0.385, width: 0.03, height: 0.07))
        let nonStriker = PersonBox(rect: NormRect(x: 0.6, y: 0.55, width: 0.08, height: 0.25))
        var t = Scene.tracker(hint)
        let o = t.update([keeper, nonStriker, Scene.striker, Scene.bowler(x: 0.1)], time: 0)
        #expect(o.box == Scene.striker.rect)
    }

    @Test func sideOnPicksTheBiggestPersonNearTheCentre() {
        var t = Scene.tracker(StrikerHint.make(cameraPosition: .sideOnOff, calibration: nil))
        let batter = PersonBox(rect: NormRect(x: 0.4, y: 0.3, width: 0.2, height: 0.5))
        let fielder = PersonBox(rect: NormRect(x: 0.9, y: 0.4, width: 0.05, height: 0.15))
        #expect(t.update([fielder, batter], time: 0).box == batter.rect)
    }

    @Test func aHiddenStrikerIsNotVisibleNotGuessed() {
        var t = Scene.tracker()
        _ = t.update([Scene.keeper, Scene.striker], time: 0)
        // At release the bowler's body covers the striker; only the keeper and the bowler are found.
        let o = t.update([Scene.keeper, Scene.bowler(x: 0.3)], time: 0.5)
        #expect(o.gap == .hidden)
    }

    @Test func theKeeperIsNotTakenForAMissingStriker() {
        var t = Scene.tracker()
        _ = t.update([Scene.keeper, Scene.striker], time: 0)
        // The striker bends over and isn't detected; the keeper a step away must not replace them.
        let o = t.update([Scene.keeper], time: 0.5)
        #expect(o.gap == .notFound)
        #expect(abs((o.box?.midX ?? 0) - Scene.striker.rect.midX) < 1e-9)
    }

    @Test func aTrackOnTheWrongPersonReturnsToTheStrikersSpot() {
        var t = Scene.tracker()
        for i in 0..<6 { _ = t.update([Scene.keeper, Scene.striker], time: 0.5 * Double(i)) }
        // Lost for longer than the coast time, then re-acquired with the keeper now standing
        // lower in the picture (which the far-end rule alone would prefer): the usual spot wins.
        let keeperForward = PersonBox(rect: NormRect(x: 0.455, y: 0.415, width: 0.03, height: 0.072))
        #expect(StrikerTracker(hint: StrikerHint(kind: .farEnd), frameWidthPixels: Scene.w, frameHeightPixels: Scene.h)
            .acquire(among: [keeperForward, Scene.striker]) == keeperForward)
        let o = t.update([keeperForward, Scene.striker], time: 10)
        #expect(o.box == Scene.striker.rect)
    }

    @Test func aStrikerUnder120SourcePixelsIsTooFar() {
        var t = Scene.tracker()
        // 0.025 × 3840 = 96 px tall.
        let small = PersonBox(rect: NormRect(x: 0.52, y: 0.42, width: 0.01, height: 0.025))
        let o = t.update([small], time: 0)
        #expect(o.gap == .tooSmall)
    }

    @Test func nobodyAtTheFarEndIsNotFound() {
        var t = Scene.tracker()
        #expect(t.update([Scene.bowler(x: 0.2)], time: 0) == StrikerObservation(box: nil, gap: .notFound))
    }
}

@Suite("Striker crop: geometry")
struct StrikerCropGeometryTests {
    @Test func cropIsPaddedSixtyPercentAndWideEnoughForAStride() {
        let box = Scene.striker.rect
        let r = StrikerCrop.region(around: box, frameWidthPixels: Scene.w, frameHeightPixels: Scene.h)
        #expect(abs(r.height - box.height * 1.6) < 1e-9)
        #expect(abs(r.midX - box.midX) < 1e-9 && abs(r.midY - box.midY) < 1e-9)
        // At least 0.75 as wide as tall, in pixels.
        #expect(r.width * Scene.w >= 0.75 * r.height * Scene.h - 1e-6)
    }

    @Test func cropAtTheEdgeSlidesInsideTheFrame() {
        let box = NormRect(x: 0.97, y: 0.0, width: 0.03, height: 0.1)
        let r = StrikerCrop.region(around: box, frameWidthPixels: Scene.w, frameHeightPixels: Scene.h)
        #expect(r.x >= 0 && r.maxX <= 1 + 1e-12 && r.y >= 0 && r.maxY <= 1 + 1e-12)
        #expect(r.x <= box.x && r.maxX >= box.maxX - 1e-12)
    }

    @Test func jointsInTheCropMapBackToTheWholeFrame() {
        let region = NormRect(x: 0.4, y: 0.3, width: 0.2, height: 0.25)
        // Vision: region-normalised, origin bottom-left. (0, 0) is the region's bottom-left corner.
        func near(_ a: PoseVector, _ x: Double, _ y: Double) -> Bool { abs(a.x - x) < 1e-12 && abs(a.y - y) < 1e-12 }
        #expect(near(StrikerCrop.toFrame(regionX: 0, regionY: 0, region: region), 0.4, 0.55))
        #expect(near(StrikerCrop.toFrame(regionX: 1, regionY: 1, region: region), 0.6, 0.3))
        let mid = StrikerCrop.toFrame(regionX: 0.5, regionY: 0.5, region: region)
        #expect(abs(mid.x - 0.5) < 1e-12 && abs(mid.y - 0.425) < 1e-12)
        // The whole frame as the region is the old full-frame mapping (y flipped only).
        let whole = StrikerCrop.toFrame(regionX: 0.3, regionY: 0.8, region: NormRect(x: 0, y: 0, width: 1, height: 1))
        #expect(abs(whole.x - 0.3) < 1e-12 && abs(whole.y - 0.2) < 1e-12)
    }

    @Test func regionOfInterestIsBottomLeft() {
        let r = StrikerCrop.visionRect(NormRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4))
        #expect(abs(r.x - 0.1) < 1e-12 && abs(r.y - 0.4) < 1e-12 && r.width == 0.3 && r.height == 0.4)
    }

    @Test func searchTilesCoverTheFarEndAndOverlap() {
        let tiles = StrikerCrop.searchTiles(hint: StrikerHint(kind: .farEnd), frameWidthPixels: Scene.w, frameHeightPixels: Scene.h)
        #expect(tiles.count > 1)
        // Every point of the far-end band is inside some tile, with room for a whole striker.
        for x in stride(from: 0.25, through: 0.75, by: 0.05) {
            for y in stride(from: 0.2, through: 0.7, by: 0.05) {
                #expect(tiles.contains { $0.x <= x && x <= $0.maxX && $0.y <= y && y <= $0.maxY })
            }
        }
        // Each tile is about a third of the long side, so a 7 %-tall striker is a fifth of it.
        for t in tiles { #expect(abs(t.height * Scene.h - 3840 / 3.5) < 1) }
    }

    @Test func personBoxGrowsJointExtentToTheWholeBody() {
        let e = NormRect(x: 0.5, y: 0.4, width: 0.02, height: 0.066)
        let b = StrikerCrop.personBox(jointExtent: e, frameWidthPixels: Scene.w, frameHeightPixels: Scene.h)
        #expect(b.y < e.y && b.maxY > e.maxY && abs(b.midX - e.midX) < 1e-12)
    }
}

@Suite("Striker crop: per-ball reasons")
struct StrikerGapTests {
    func frames(_ gap: (Double) -> StrikerGap?) -> [PoseFrame] {
        stride(from: 0.0, to: 20, by: 1.0 / 15).map { PoseFrame(time: $0, people: [], gap: gap($0)) }
    }

    @Test func aBallReleasedWhileTheBowlerCoversTheStrikerSaysHidden() {
        let f = frames { (9.6...10.6).contains($0) ? .hidden : nil }
        #expect(StrikerGaps.gap(at: 10, frames: f) == .batterHidden)
        #expect(StrikerGaps.gap(at: 5, frames: f) == nil)
    }

    @Test func aBallWithATinyStrikerSaysTooFar() {
        let f = frames { _ in .tooSmall }
        #expect(StrikerGaps.gap(at: 10, frames: f) == .batterTooFar)
    }

    @Test func fullFrameModeReportsNoReasons() {
        let f = frames { _ in nil }
        var r = PoseGoldenFixtureTests.goldenResult()
        let before = r
        StrikerGaps.annotate(&r, frames: f)
        #expect(r == before)
    }

    @Test func annotateLabelsBallsWithoutMovementAndNamesThem() {
        var r = PoseGoldenFixtureTests.goldenResult()
        // A ball-only delivery released at 10 s while the striker was hidden, and one at 15 s visible.
        r.deliveries.append(Delivery(id: "x1", index: 98, timing: .init(start: 9, release: 10, end: 11), overallConfidence: 0.5))
        r.deliveries.append(Delivery(id: "x2", index: 99, timing: .init(start: 14, release: 15, end: 16), overallConfidence: 0.5))
        StrikerGaps.annotate(&r, frames: frames { (9.5...10.5).contains($0) ? .hidden : nil })
        #expect(r.deliveries.first { $0.id == "x1" }?.movementGap == .batterHidden)
        #expect(r.deliveries.first { $0.id == "x2" }?.movementGap == nil)
        // Balls with body measurements never get a gap.
        #expect(r.deliveries.filter { $0.movement != nil }.allSatisfy { $0.movementGap == nil })
        let w = r.warnings.filter { $0.code == .batterNotVisible }
        #expect(w.count == 1)
        #expect(w.first?.message.hasPrefix("Ball 98: batter hidden at release") == true)
    }

    @Test func poseFramesWithoutAGapStillDecode() throws {
        let old = #"{"time": 1.5, "people": []}"#
        let f = try JSONDecoder().decode(PoseFrame.self, from: Data(old.utf8))
        #expect(f.gap == nil)
    }
}
