import Foundation
import Testing
import CRContract
@testable import CRCamera

@Suite("Lens profiles: undistorting points")
struct LensProfileTests {
    /// A made-up test lens (not a real camera): fx = fy = 1000 px on a 1920×1080 frame.
    private func lens(k1: Double = 0, k2: Double = 0, k3: Double = 0, p1: Double = 0, p2: Double = 0) -> LensProfile {
        LensProfile(id: "test", name: "Test lens", lensMode: .wide, status: .validated, referenceWidth: 1920, referenceHeight: 1080,
                    fx: 1000, fy: 1000, cx: 960, cy: 540, k1: k1, k2: k2, k3: k3, p1: p1, p2: p2, note: "test only")
    }

    private func px(_ x: Double, _ y: Double) -> ImagePoint { ImagePoint(x: x / 1920, y: y / 1080) }

    @Test func identityChangesNothing() {
        let p = ImagePoint(x: 0.13, y: 0.87)
        #expect(LensProfile.identity.undistort(p) == p)
        #expect(LensProfile.identity.distort(p) == p)
        #expect(LensProfile.identity.isUsableForMeasurement)
    }

    @Test func radialForwardMatchesTheHandCalculation() {
        // x = (1460 − 960) / 1000 = 0.5, y = 0: r² = 0.25, 1 + k1·r² = 1 − 0.3·0.25 = 0.925,
        // so x_d = 0.4625 → 960 + 462.5 = 1422.5 px.
        let d = lens(k1: -0.3).distort(px(1460, 540))
        #expect(abs(d.x * 1920 - 1422.5) < 1e-9)
        #expect(abs(d.y * 1080 - 540) < 1e-9)
    }

    @Test func radialInverseRecoversTheIdealPoint() {
        let u = lens(k1: -0.3).undistort(px(1422.5, 540))
        #expect(abs(u.x * 1920 - 1460) < 1e-4)
        #expect(abs(u.y * 1080 - 540) < 1e-6)
    }

    @Test func tangentialForwardMatchesTheHandCalculation() {
        // x = 0.2, y = 0.1, p1 = 0.01: r² = 0.05, Δx = 2·p1·x·y = 0.0004, Δy = p1·(r² + 2y²) = 0.0007.
        let d = lens(p1: 0.01).distort(px(1160, 640))
        #expect(abs(d.x * 1920 - 1160.4) < 1e-9)
        #expect(abs(d.y * 1080 - 640.7) < 1e-9)
    }

    @Test(arguments: [(100.0, 80.0), (960.0, 540.0), (1800.0, 1000.0), (300.0, 900.0), (1500.0, 120.0)])
    func roundTripAcrossTheFrame(_ point: (Double, Double)) {
        // A strong barrel lens with every coefficient in use.
        let l = lens(k1: -0.28, k2: 0.09, k3: -0.012, p1: 0.0008, p2: -0.0005)
        let ideal = px(point.0, point.1)
        let back = l.undistort(l.distort(ideal))
        #expect(abs(back.x - ideal.x) * 1920 < 0.01)
        #expect(abs(back.y - ideal.y) * 1080 < 0.01)
    }

    @Test func barrelDistortionPullsCornersInAndUndistortPushesThemOut() {
        let l = lens(k1: -0.25)
        let corner = px(1800, 1000)
        #expect(l.distort(corner).x < corner.x)
        #expect(l.undistort(corner).x > corner.x)
    }

    @Test func batchUndistortKeepsOrder() {
        let l = lens(k1: -0.2)
        let pts = [px(100, 100), px(960, 540), px(1800, 900)]
        #expect(l.undistort(pts) == pts.map { l.undistort($0) })
    }

    @Test func resolutionIndependent() {
        // Normalised points mean the same profile works on a 4K copy of the same view.
        let l = lens(k1: -0.3)
        let p = ImagePoint(x: 0.76, y: 0.5)
        var scaled = l
        scaled.referenceWidth *= 2; scaled.referenceHeight *= 2
        scaled.fx *= 2; scaled.fy *= 2; scaled.cx *= 2; scaled.cy *= 2
        let a = l.undistort(p), b = scaled.undistort(p)
        #expect(abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9)
    }

    @Test func nanoWidePlaceholderIsUnvalidatedAndChangesNothing() {
        let p = LensProfile.osmoNanoWidePlaceholder
        #expect(p.status == .unvalidated)
        #expect(!p.isUsableForMeasurement)
        #expect(!p.hasDistortion)   // no invented numbers
        #expect(p.lensMode == .wide)
        #expect(p.note.contains("T9"))
        #expect(LensProfile.profile(for: .osmoNano, lens: .wide) == p)
        #expect(LensProfile.profile(for: .osmoNano, lens: .standard) == .identity)
        #expect(LensProfile.profile(for: .gopro, lens: .wide) == .identity)
    }

    @Test func profileRoundTripsThroughJSON() throws {
        let l = lens(k1: -0.28, k2: 0.09, p2: 0.001)
        #expect(try JSONDecoder().decode(LensProfile.self, from: JSONEncoder().encode(l)) == l)
    }
}

@Suite("Lens mode from the file")
struct LensModeClassifierTests {
    @Test func phonesAreStandardAndUnknownFilesUnknown() {
        #expect(LensModeClassifier.classify(ClipFacts(fileFPS: 240, hasAudio: true), camera: .iPhone) == .standard)
        #expect(LensModeClassifier.classify(ClipFacts(fileFPS: 30, hasAudio: true), camera: .unknown) == .unknown)
    }

    @Test func wordsInTheMetadata() {
        #expect(LensModeClassifier.classify(ClipFacts(otherMetadata: ["FOV: Wide"], fileFPS: 30, hasAudio: false), camera: .osmoNano) == .wide)
        #expect(LensModeClassifier.classify(ClipFacts(otherMetadata: ["Dewarp on"], fileFPS: 30, hasAudio: false), camera: .osmoNano) == .standard)
        #expect(LensModeClassifier.classify(ClipFacts(software: "HERO13 Linear", fileFPS: 240, hasAudio: true), camera: .gopro) == .standard)
        #expect(LensModeClassifier.classify(ClipFacts(otherMetadata: ["SuperView"], fileFPS: 240, hasAudio: true), camera: .gopro) == .wide)
    }

    @Test func djiGyroTrackMeansWide() {
        // DJI records gyro data only in Wide with EIS off (Osmo Nano manual p.15).
        #expect(LensModeClassifier.classify(ClipFacts(fileFPS: 30, hasAudio: false, hasTimedMetadataTrack: true), camera: .osmoNano) == .wide)
        #expect(LensModeClassifier.classify(ClipFacts(fileFPS: 30, hasAudio: false), camera: .osmoNano) == .unknown)
    }

    @Test func notesSayItPlainly() {
        #expect(LensModeClassifier.note(for: .wide, camera: .osmoNano)?.contains("less accurate") == true)
        #expect(LensModeClassifier.note(for: .unknown, camera: .djiCamera)?.contains("Standard (Dewarp)") == true)
        #expect(LensModeClassifier.note(for: .standard, camera: .osmoNano) == nil)
        #expect(LensModeClassifier.note(for: .unknown, camera: .iPhone) == nil)
    }
}
