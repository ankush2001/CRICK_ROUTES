import Foundation
import Testing
@testable import CameraFileNames

// Examples come from the Open GoPro HTTP spec ("Media › Chapters": GH010078.MP4 … GL040078.LRV,
// 100GOPRO/GOPR0002.JPG) and a DJI file name quoted publicly (DJI_20250731171839_0066_D.MOV/.LRF).
// None is an Osmo Nano file: replace the DJI examples with real Nano names after founder test T1.

@Suite("GoPro names (Open GoPro spec)")
struct GoProNameTests {
    @Test func chapteredVideo() throws {
        let f = try #require(CameraFileName.parse("GH020078.MP4"))
        #expect(f.brand == .gopro)
        #expect(f.kind == .video)
        #expect(f.goproQuality == "H")
        #expect(f.chapter == 2)
        #expect(f.number == 78)
        #expect(f.recordingKey == "gopro-78")
    }

    @Test func proxyThumbnailAndPhoto() throws {
        #expect(CameraFileName.parse("GL010078.LRV")?.kind == .proxy)
        #expect(CameraFileName.parse("GH010078.THM")?.kind == .thumbnail)
        let photo = try #require(CameraFileName.parse("100GOPRO/GOPR0002.JPG"))
        #expect(photo.kind == .photo)
        #expect(photo.number == 2)
    }

    @Test func lowerCaseAndPaths() {
        #expect(CameraFileName.parse("/private/var/mobile/tmp/gx010001.mp4")?.goproQuality == "X")
    }

    @Test(arguments: ["GZ010078.MP4", "GH000078.MP4", "GH010000.MP4", "GH01078.MP4", "GH010078.MOV", "IMG_1234.MOV", "GH010078", ".MP4"])
    func rejects(_ name: String) {
        #expect(CameraFileName.parse(name) == nil)
    }
}

@Suite("DJI names (observed pattern, not yet a Nano file)")
struct DJINameTests {
    @Test func currentPattern() throws {
        let f = try #require(CameraFileName.parse("DJI_20250731171839_0066_D.MP4"))
        #expect(f.brand == .dji)
        #expect(f.kind == .video)
        #expect(f.number == 66)
        #expect(f.djiSuffix == "D")
        #expect(f.recordedAt?.year == 2025)
        #expect(f.recordedAt?.month == 7)
        #expect(f.recordedAt?.hour == 17)
        #expect(f.recordedAt?.second == 39)
        #expect(f.recordingKey == "dji-20250731171839-0066")
    }

    @Test func proxySharesTheKey() {
        let video = CameraFileName.parse("DJI_20250731171839_0066_D.MOV")
        let proxy = CameraFileName.parse("DJI_20250731171839_0066_D.LRF")
        #expect(proxy?.kind == .proxy)
        #expect(video?.recordingKey == proxy?.recordingKey)
    }

    @Test func olderPattern() {
        let f = CameraFileName.parse("DJI_0042.MP4")
        #expect(f?.number == 42)
        #expect(f?.recordedAt == nil)
    }

    @Test(arguments: ["DJI_20251332171839_0066_D.MP4", "DJI_20250731171839_66_D.MP4", "DJI_20250731171839_0066_.MP4",
                      "DJI_2025073117183_0066_D.MP4", "DJI_20250731171839_0066_D.TXT", "DJIX_0001.MP4"])
    func rejects(_ name: String) {
        #expect(CameraFileName.parse(name) == nil)
    }
}

@Suite("Grouping files into recordings")
struct GroupingTests {
    @Test func goproChaptersInOrderWithProxies() {
        let names = ["GH030078.MP4", "GH010078.MP4", "GL010078.LRV", "GH010078.THM", "GH020078.MP4",
                     "GL020078.LRV", "GL030078.LRV", "notes.txt", "GH010079.MP4"]
        let recs = CameraRecording.group(names)
        #expect(recs.count == 2)
        let first = recs.first { $0.key == "gopro-78" }
        #expect(first?.videos == ["GH010078.MP4", "GH020078.MP4", "GH030078.MP4"])
        #expect(first?.proxies == ["GL010078.LRV", "GL020078.LRV", "GL030078.LRV"])
    }

    @Test func djiRecordingsOldestFirst() {
        let recs = CameraRecording.group(["DJI_20251004101500_0002_D.MP4", "DJI_20251004100000_0001_D.MP4",
                                          "DJI_20251004100000_0001_D.LRF"])
        #expect(recs.map(\.key) == ["dji-20251004100000-0001", "dji-20251004101500-0002"])
        #expect(recs.first?.proxies == ["DJI_20251004100000_0001_D.LRF"])
    }
}

@Suite("Capture rate of conformed slow motion")
struct CaptureRateTests {
    @Test func eightTimesSlowMotion() {
        let r = CaptureRate(fileFPS: 30, slowMotionFactor: 8)
        #expect(r.captureFPS == 240)
        // A ball that takes 0.4 s of real flight lasts 3.2 s in the conformed file.
        #expect(abs(r.realSeconds(fromFileSeconds: 3.2) - 0.4) < 1e-9)
    }

    @Test func normalVideoIsRealTime() {
        #expect(CaptureRate(fileFPS: 60).captureFPS == 60)
        #expect(CaptureRate(fileFPS: 60, slowMotionFactor: 0).slowMotionFactor == 1)
    }

    @Test func guessOnlyWhenSure() {
        #expect(CaptureRate.djiSlowMotionFactor(fileFPS: 60, hasAudio: true) == 1)
        #expect(CaptureRate.djiSlowMotionFactor(fileFPS: 29.97, hasAudio: true) == 1)
        // 30 fps and silent: could be 4× or 8× slow motion, so the app must ask.
        #expect(CaptureRate.djiSlowMotionFactor(fileFPS: 30, hasAudio: false) == nil)
    }
}
