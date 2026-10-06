import Foundation
import Testing
import CRContract
@testable import CRCamera

@Suite("Capture rate of conformed slow motion")
struct CaptureRateTests {
    // Ported from the spike.
    @Test func eightTimesSlowMotion() {
        let r = CaptureRate(fileFPS: 30, slowMotionFactor: 8)
        #expect(r.captureFPS == 240)
        // A ball that takes 0.4 s of real flight lasts 3.2 s in the conformed file.
        #expect(abs(r.realSeconds(fromFileSeconds: 3.2) - 0.4) < 1e-9)
        #expect(abs(r.fileSeconds(fromRealSeconds: 0.4) - 3.2) < 1e-9)
    }

    @Test func fourTimesSlowMotion() {
        let r = CaptureRateResolver.rate(fileFPS: 30, answer: .fourTimes)
        #expect(r.captureFPS == 120)
        #expect(abs(r.realSeconds(fromFileSeconds: 2) - 0.5) < 1e-9)
    }

    @Test func normalVideoIsRealTime() {
        #expect(CaptureRate(fileFPS: 60).captureFPS == 60)
        #expect(CaptureRate(fileFPS: 60, slowMotionFactor: 0).slowMotionFactor == 1)
        #expect(CaptureRateResolver.rate(fileFPS: 30, answer: .normal).captureFPS == 30)
        #expect(CaptureRateResolver.rate(fileFPS: 30, answer: .notSure).captureFPS == 30)
    }

    // MARK: Deciding

    private func dji(_ fps: Double, audio: Bool, hint: Double? = nil) -> ClipFacts {
        ClipFacts(fileName: "DJI_20261004101500_0001_D.MP4", fileFPS: fps, hasAudio: audio, captureFPSHint: hint)
    }

    @Test func silentThirtyFromDJIAsks() {
        #expect(CaptureRateResolver.resolve(dji(30, audio: false), camera: .osmoNano, remembered: nil) == .ask(fileFPS: 30))
        #expect(CaptureRateResolver.resolve(dji(29.97, audio: false), camera: .djiCamera, remembered: nil) == .ask(fileFPS: 29.97))
        #expect(CaptureRateResolver.resolve(dji(25, audio: false), camera: .osmoAction, remembered: nil) == .ask(fileFPS: 25))
    }

    @Test func djiWithSoundOrAtSixtyIsRealTime() {
        #expect(CaptureRateResolver.resolve(dji(30, audio: true), camera: .osmoNano, remembered: nil) == .known(CaptureRate(fileFPS: 30), .file))
        #expect(CaptureRateResolver.resolve(dji(60, audio: false), camera: .osmoNano, remembered: nil) == .known(CaptureRate(fileFPS: 60), .file))
    }

    @Test func rememberedAnswerIsUsedForTheSameCamera() {
        let d = CaptureRateResolver.resolve(dji(30, audio: false), camera: .osmoNano, remembered: .eightTimes)
        #expect(d == .known(CaptureRate(fileFPS: 30, slowMotionFactor: 8), .remembered))
        // "Not sure" is never applied again: still ask.
        #expect(CaptureRateResolver.resolve(dji(30, audio: false), camera: .osmoNano, remembered: .notSure) == .ask(fileFPS: 30))
    }

    @Test func metadataRateWinsAndSnaps() {
        let d = CaptureRateResolver.resolve(dji(30, audio: false, hint: 239.76), camera: .osmoNano, remembered: .normal)
        #expect(d == .known(CaptureRate(fileFPS: 30, slowMotionFactor: 8), .metadata))
        // A hint no higher than the file's own rate says nothing.
        #expect(CaptureRateResolver.resolve(dji(30, audio: false, hint: 30), camera: .osmoNano, remembered: nil) == .ask(fileFPS: 30))
    }

    @Test func fpsHintFromMetadataText() {
        #expect(CaptureRateResolver.fpsHint(in: ["Slow Motion 8x", "1080p 240fps"]) == 240)
        #expect(CaptureRateResolver.fpsHint(in: ["120 FPS"]) == 120)
        #expect(CaptureRateResolver.fpsHint(in: ["30fps", "60 fps", "2400fps", "abc240fpsx"]) == nil)
        #expect(CaptureRateResolver.fpsHint(in: []) == nil)
    }

    @Test func phonesGoProAndUnknownFilesAreNeverAsked() {
        let silent30 = ClipFacts(fileFPS: 30, hasAudio: false)
        for camera in [CameraModel.iPhone, .gopro, .unknown] {
            #expect(CaptureRateResolver.resolve(silent30, camera: camera, remembered: nil) == .known(CaptureRate(fileFPS: 30), .file))
        }
        #expect(CaptureRateResolver.resolve(ClipFacts(fileFPS: 240, hasAudio: true), camera: .iPhone, remembered: nil)
                == .known(CaptureRate(fileFPS: 240), .file))
    }

    // MARK: Memory

    @Test func memoryIsPerCameraAndIgnoresNotSure() {
        var m = SlowMotionMemory()
        m.remember(.eightTimes, for: .osmoNano)
        m.remember(.notSure, for: .osmoAction)
        m.remember(.fourTimes, for: .unknown)
        #expect(m.answer(for: .osmoNano) == .eightTimes)
        #expect(m.answer(for: .osmoAction) == nil)
        #expect(m.answer(for: .unknown) == nil)
        m.forget(.osmoNano)
        #expect(m.answer(for: .osmoNano) == nil)
    }

    @Test func memoryRoundTripsThroughJSON() throws {
        var m = SlowMotionMemory()
        m.remember(.fourTimes, for: .djiCamera)
        let back = try JSONDecoder().decode(SlowMotionMemory.self, from: JSONEncoder().encode(m))
        #expect(back == m)
    }

    @Test func closestAnswer() {
        #expect(SlowMotionAnswer.closest(to: 8) == .eightTimes)
        #expect(SlowMotionAnswer.closest(to: 4) == .fourTimes)
        #expect(SlowMotionAnswer.closest(to: 1) == .normal)
    }

    // MARK: Clip info → contract

    @Test func clipInfoForAnEightTimesNanoClip() {
        let facts = dji(30, audio: false)
        let info = CapturedClipInfo.imported(
            facts: facts, recognition: CameraRecognition(model: .osmoNano, evidence: .metadata, fileName: nil),
            rate: CaptureRateResolver.rate(fileFPS: 30, answer: .eightTimes), rateSource: .userAnswer)
        #expect(info.source == .osmoNanoImport)
        #expect(info.recordedFPS == 240)
        #expect(info.summary == "Osmo Nano · Slow motion 8× → 240 fps")
        #expect(info.rateExplanation == "From your answer.")
        let c = info.contractCapture
        #expect(c == CaptureInfo(source: .importedFile, cameraModel: "Osmo Nano", recordedFps: 240, fileFps: 30, lensMode: .unknown))
        #expect(c.slowMotionFactor == 8)
    }

    @Test func clipInfoForANormalFile() {
        let facts = ClipFacts(fileName: "nets.mov", fileFPS: 60, hasAudio: true)
        let info = CapturedClipInfo.imported(facts: facts, recognition: CameraRecognizer.recognize(facts),
                                             rate: CaptureRate(fileFPS: 60), rateSource: .file)
        #expect(info.source == .importedFile)
        #expect(info.summary == "Imported video · 60 fps")
        #expect(info.rateExplanation == nil)
        #expect(info.contractCapture.cameraModel == nil)
        #expect(info.contractCapture.slowMotionFactor == 1)
        #expect(info.lensNote == nil)
    }
}
