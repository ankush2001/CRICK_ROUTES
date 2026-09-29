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
        #expect(try fixtureURLs().count >= 7)
    }

    @Test(arguments: try fixtureURLs())
    func everyFixtureDecodes(url: URL) throws {
        let result = try AnalysisResult.decode(from: Data(contentsOf: url))
        #expect(result.analysisVersion == "1.0")
        #expect(result.engine.isSimulated)
        #expect(result.warnings.contains { $0.code == .simulatedData })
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
