import Foundation
import Testing
@testable import CRContract

/// Repo-root `contract/` directory, found by walking up from this source file.
let contractDir: URL = {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/schema").path) {
        let parent = dir.deletingLastPathComponent()
        precondition(parent != dir, "contract/ not found above \(#filePath)")
        dir = parent
    }
    return dir.appendingPathComponent("contract")
}()

func fixtureURLs() throws -> [URL] {
    try FileManager.default
        .contentsOfDirectory(at: contractDir.appendingPathComponent("fixtures"), includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "json" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
}

func loadFixture(_ name: String) throws -> AnalysisResult {
    try AnalysisResult.decode(from: Data(contentsOf: contractDir.appendingPathComponent("fixtures/\(name).json")))
}

@Suite("Contract fixtures")
struct ContractFixtureTests {
    @Test func fixturesExist() throws {
        #expect(try fixtureURLs().count >= 8)
    }

    @Test(arguments: try fixtureURLs())
    func everyFixtureDecodes(url: URL) throws {
        let result = try AnalysisResult.decode(from: Data(contentsOf: url))
        #expect(["1.0", "1.1", "1.2", "1.3", "1.4"].contains(result.analysisVersion))
        // input.capture is a 1.3 field.
        if result.input.capture != nil { #expect(["1.3", "1.4"].contains(result.analysisVersion)) }
        // movementGap (1.4) only explains a missing movement.
        #expect(result.deliveries.allSatisfy { $0.movementGap == nil || ($0.movement == nil && result.analysisVersion == "1.4") })
        // Simulated results always say so; real ones never contain a simulated value.
        #expect(result.engine.isSimulated == result.warnings.contains { $0.code == .simulatedData })
        if !result.engine.isSimulated {
            #expect(result.deliveries.allSatisfy { d in
                [d.movement?.initial?.source, d.movement?.headStability?.source, d.movement?.balanceAtContact?.source,
                 d.movement?.frontFootStrideM?.source, d.movement?.frontFootStrideLegLengths?.source,
                 d.ball?.pitch?.source, d.ball?.speedKph?.source, d.ball?.lengthM?.source].allSatisfy { $0 != .simulated }
            })
        }
        #expect(result.deliveries.allSatisfy { $0.reviewState != .unknown })
    }

    @Test(arguments: try fixtureURLs())
    func roundTripIsLossless(url: URL) throws {
        let original = try AnalysisResult.decode(from: Data(contentsOf: url))
        let reencoded = try AnalysisResult.makeEncoder().encode(original)
        #expect(try AnalysisResult.decode(from: reencoded) == original)
    }

    @Test func mainSessionShape() throws {
        let r = try loadFixture("session-nets-pace-rhb")
        #expect(r.status == .completed)
        #expect(r.deliveries.count == 84)
        #expect(r.input.battingHand == .right)
        #expect(r.context.bowlers.count == 2)
        let first = try #require(r.deliveries.first)
        #expect(first.ball?.pitch?.source == .simulated)
        #expect(r.bowler(for: first) != nil)
    }

    @Test func onDevicePoseSessionShape() throws {
        // Written by the pose engine itself (CREnginesTests/PoseGoldenFixtureTests).
        let r = try loadFixture("session-ondevice-pose")
        #expect(r.analysisVersion == "1.4")
        #expect(r.input.capture == nil)
        #expect(r.engine.id == "ondevice-pose")
        #expect(Set(r.engine.capabilities) == [.pose, .deliverySegmentation])
        #expect(r.deliveries.allSatisfy { $0.ball == nil && $0.shot == nil && $0.contact == nil })
        #expect(r.deliveries.contains { $0.movement?.frontFootStrideLegLengths != nil })
        #expect(r.warnings.contains { $0.code == .ballNotDetected })
    }

    @Test func onDevicePoseAndBallSessionShape() throws {
        // Written by the combined engine (CREnginesTests/OnDeviceCombineTests): contract 1.3, length and speed.
        let r = try loadFixture("session-ondevice-pose-ball")
        #expect(r.analysisVersion == "1.4")
        #expect(r.engine.id == "ondevice-pose" && !r.engine.isSimulated)
        #expect(Set(r.engine.capabilities) == [.pose, .deliverySegmentation, .pitchLocation, .ballSpeed])
        #expect(r.input.calibration?.method == .tapStumpsBothEnds)
        #expect(r.input.calibration?.extraImagePoints?.count == 4)
        let lengths = r.deliveries.compactMap { $0.ball?.lengthM }
        #expect(lengths.count == 4 && lengths.allSatisfy { $0.source == .estimated && $0.confidence <= 0.8 })
        #expect(r.deliveries.allSatisfy { $0.ball?.pitch == nil })   // no line
        // Speed (1.3): never without its range and method, never above Medium.
        let speeds = r.deliveries.compactMap(\.ball).filter { $0.speedKph != nil }
        #expect(speeds.count == 3)
        #expect(speeds.allSatisfy { b in
            b.speedMethod == .bounceFit && b.speedKph!.source == .estimated && b.speedKph!.confidence <= 0.75
                && b.speedRange.map { $0.contains(b.speedKph!.value) } == true
        })
        #expect(r.warnings.contains { $0.code == .speedNotMeasurable })
        #expect(r.deliveries.allSatisfy { d in d.ball?.lengthM == nil || d.timing.bounce != nil })
        #expect(Set(r.warnings.map(\.code)).isSuperset(of: [.bounceNotFound, .ballOutOfFrame]))
        // `length` reads lengthM, or pitch.y for older results.
        #expect(r.deliveries.first { $0.ball != nil }?.ball?.length?.value == lengths.first?.value)
        #expect(try loadFixture("session-nets-pace-rhb").deliveries.first?.ball?.length != nil)
    }

    @Test func version10ResultsStillDecodeWithoutTheNewField() throws {
        let r = try loadFixture("session-nets-pace-rhb")
        #expect(r.analysisVersion == "1.0")
        #expect(r.deliveries.allSatisfy { $0.movement?.frontFootStrideLegLengths == nil })
    }

    @Test func failedSessionCarriesRecovery() throws {
        let r = try loadFixture("session-failed-unsupported")
        #expect(r.status == .failed)
        #expect(r.deliveries.isEmpty)
        #expect(r.failure?.code == .noBatterDetected)
        #expect(r.failure?.recovery.isEmpty == false)
    }

    @Test func broadcastSessionHasNoPitchData() throws {
        let r = try loadFixture("session-broadcast-partial")
        #expect(r.status == .partiallyAnalyzed)
        #expect(!r.engine.capabilities.contains(.pitchLocation))
        #expect(r.deliveries.allSatisfy { $0.ball?.pitch == nil })
    }
}

@Suite("Contract 1.3: capture (Camera Link)")
struct CaptureContractTests {
    @Test func importedNanoClipInTheFixture() throws {
        let r = try loadFixture("session-machine-lhb")
        #expect(r.analysisVersion == "1.3")
        let c = try #require(r.input.capture)
        #expect(c == CaptureInfo(source: .importedFile, cameraModel: "Osmo Nano", recordedFps: 240, fileFps: 30, lensMode: .standard))
        #expect(c.slowMotionFactor == 8)
        #expect(r.input.fps == c.recordedFps)   // input.fps is the true rate
    }

    @Test func olderResultsHaveNoCapture() throws {
        #expect(try loadFixture("session-nets-pace-rhb").input.capture == nil)
    }

    @Test func roundTripKeepsEveryField() throws {
        let c = CaptureInfo(source: .phone, cameraModel: "iPhone", recordedFps: 240, fileFps: 240, lensMode: .standard)
        let back = try JSONDecoder().decode(CaptureInfo.self, from: JSONEncoder().encode(c))
        #expect(back == c)
        #expect(back.slowMotionFactor == 1)
        let minimal = try JSONDecoder().decode(CaptureInfo.self, from: Data(#"{"source":"IMPORT"}"#.utf8))
        #expect(minimal == CaptureInfo(source: .importedFile))
        #expect(minimal.slowMotionFactor == 1)
    }

    @Test func unknownCaptureValuesDecodeAsUnknown() throws {
        let c = try JSONDecoder().decode(CaptureInfo.self, from: Data(#"{"source":"DRONE","lensMode":"ANAMORPHIC"}"#.utf8))
        #expect(c.source == .unknown)
        #expect(c.lensMode == .unknown)
        let w = try JSONDecoder().decode(AnalysisWarning.self, from: Data(#"{"code":"LENS_NOT_CORRECTED","message":"m"}"#.utf8))
        #expect(w.code == .lensNotCorrected)
    }

    @Test func encodedResultWritesCaptureUnderInput() throws {
        var r = try loadFixture("session-insufficient-data")
        r.analysisVersion = AnalysisResult.currentVersion
        r.input.capture = CaptureInfo(source: .importedFile, cameraModel: "Osmo Nano", recordedFps: 120, fileFps: 30, lensMode: .wide)
        let json = try #require(try JSONSerialization.jsonObject(with: AnalysisResult.makeEncoder().encode(r)) as? [String: Any])
        let capture = try #require((json["input"] as? [String: Any])?["capture"] as? [String: Any])
        #expect(capture["source"] as? String == "IMPORT")
        #expect(capture["lensMode"] as? String == "WIDE")
        #expect(capture["recordedFps"] as? Double == 120)
        #expect(try AnalysisResult.decode(from: AnalysisResult.makeEncoder().encode(r)) == r)
    }
}

@Suite("Forward compatibility")
struct ForwardCompatibilityTests {
    @Test func unknownEnumValuesDecodeAsUnknown() throws {
        let json = #"{"value":"SWITCH_HIT","confidence":0.7,"source":"FUTURE_SOURCE"}"#
        let m = try JSONDecoder().decode(Measured<ShotType>.self, from: Data(json.utf8))
        #expect(m.value == .unknown)
        #expect(m.source == .unknown)
    }

    @Test func minorVersionBumpIsAccepted() throws {
        var raw = try String(contentsOf: contractDir.appendingPathComponent("fixtures/session-insufficient-data.json"), encoding: .utf8)
        raw = raw.replacingOccurrences(of: #""analysisVersion": "1.0""#, with: #""analysisVersion": "1.3""#)
        #expect(try AnalysisResult.decode(from: Data(raw.utf8)).analysisVersion == "1.3")
    }

    @Test func majorVersionBumpIsRejected() throws {
        var raw = try String(contentsOf: contractDir.appendingPathComponent("fixtures/session-insufficient-data.json"), encoding: .utf8)
        raw = raw.replacingOccurrences(of: #""analysisVersion": "1.0""#, with: #""analysisVersion": "2.0""#)
        #expect(throws: ContractError.unsupportedVersion("2.0")) { try AnalysisResult.decode(from: Data(raw.utf8)) }
    }

    @Test func knownCasesExcludeUnknown() {
        #expect(!ShotType.knownCases.contains(.unknown))
        #expect(ShotType.knownCases.count == ShotType.allCases.count - 1)
    }
}


@Suite("Contract 1.3: ball speed round trip")
struct SpeedContractTests {
    @Test func speedFieldsRoundTripAndOlderResultsStillDecode() throws {
        let ball = Delivery.Ball(speedKph: Measured(112.4, confidence: 0.62, source: .estimated),
                                 speedRangeKph: [103.9, 120.9], speedMethod: .bounceFit)
        let data = try AnalysisResult.makeEncoder().encode(ball)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("\"speedMethod\":\"BOUNCE_FIT\"") && json.contains("\"speedRangeKph\":[103.9,120.9]"))
        let back = try AnalysisResult.makeDecoder().decode(Delivery.Ball.self, from: data)
        #expect(back == ball)
        #expect(back.speedRange == 103.9...120.9)
        // A 1.2 ball (no range, no method) decodes with both nil; an unknown method decodes as UNKNOWN.
        let old = try AnalysisResult.makeDecoder().decode(Delivery.Ball.self, from: Data(#"{"speedKph":{"value":90,"confidence":0.5,"source":"SIMULATED"}}"#.utf8))
        #expect(old.speedRangeKph == nil && old.speedMethod == nil && old.speedRange == nil)
        let future = try AnalysisResult.makeDecoder().decode(Delivery.Ball.self, from: Data(#"{"speedMethod":"DOPPLER"}"#.utf8))
        #expect(future.speedMethod == .unknown)
        #expect(Delivery.Ball(speedRangeKph: [120, 100]).speedRange == nil, "a reversed range is not a range")
        #expect(WarningCode(rawValue: "SPEED_NOT_MEASURABLE") == .speedNotMeasurable)
        #expect(["1.3", "1.4"].contains(AnalysisResult.currentVersion))
    }
}

@Suite("Contract 1.4: why a ball has no body movement")
struct MovementGapContractTests {
    @Test func movementGapRoundTripsAndOlderResultsStillDecode() throws {
        #expect(AnalysisResult.currentVersion == "1.4")
        let d = Delivery(id: "d001", index: 1, timing: .init(start: 1, end: 2), overallConfidence: 0.4, movementGap: .batterHidden)
        let json = String(decoding: try AnalysisResult.makeEncoder().encode(d), as: UTF8.self)
        #expect(json.contains(#""movementGap":"BATTER_HIDDEN""#) || json.contains(#""movementGap" : "BATTER_HIDDEN""#))
        #expect(try AnalysisResult.makeDecoder().decode(Delivery.self, from: Data(json.utf8)) == d)
        // Without the field (1.3 and older) it is nil; a future reason decodes as unknown.
        let old = try AnalysisResult.makeDecoder().decode(Delivery.self, from: Data(#"{"id":"d1","index":1,"timing":{"start":0,"end":1},"overallConfidence":0.5,"reviewState":"UNREVIEWED"}"#.utf8))
        #expect(old.movementGap == nil)
        let future = try AnalysisResult.makeDecoder().decode(Delivery.self, from: Data(#"{"id":"d1","index":1,"timing":{"start":0,"end":1},"overallConfidence":0.5,"reviewState":"UNREVIEWED","movementGap":"BATTER_BLURRED"}"#.utf8))
        #expect(future.movementGap == .unknown)
        #expect(WarningCode(rawValue: "BATTER_NOT_VISIBLE") == .batterNotVisible)
    }
}
