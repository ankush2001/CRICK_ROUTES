import Foundation
import Testing
import CRContract
import CRDomain
@testable import CrickRoutes

/// "How accurate is this?" (Cycle 2 #1): which results get the card, and that the bundled
/// accuracy.v1.json reads. The wording itself is tested in CRDomain (`AccuracyCardTextTests`).
@Suite("Accuracy card")
struct AccuracyCardTests {
    func result(_ name: String) throws -> AnalysisResult {
        try AnalysisResult.decode(from: BundledContract.fixture(name))
    }

    @Test func theBundledReportReads() throws {
        let report = try #require(AccuracyCard.report)
        #expect(report.engine?.id == "ondevice-pose")
        #expect(report.metric(.headStability) != nil && report.metric(.balance) != nil && report.metric(.lengthBand) != nil)
    }

    @Test func onDeviceResultsGetTheMeasuredNumbersOrSayNotChecked() throws {
        let onDevice = try result("session-ondevice-pose-ball")
        let lines = try #require(AccuracyCard.lines(.balance, for: onDevice))
        #expect(!lines.isEmpty)
        let m = try #require(AccuracyCard.report?.metric(.balance))
        if m.n > 0 {
            #expect(lines[0].contains("\(m.agreed) of \(m.n) labelled"))
            #expect(lines[0].contains("small sample"))
        } else {
            #expect(lines[0].hasPrefix("Not checked yet"))
        }
        let unchecked = try #require(AccuracyCard.lines(.headStability, for: onDevice, report: nil))
        #expect(unchecked == ["Not checked yet: we haven't compared head stability with a person's labels, so we can't say how often it's right."])
    }

    @Test func simulatedAndOtherEnginesGetNoCard() throws {
        #expect(AccuracyCard.lines(.headStability, for: try result("session-nets-pace-rhb")) == nil)
        var spoofed = try result("session-ondevice-pose")
        spoofed.engine.isSimulated = true
        #expect(AccuracyCard.lines(.headStability, for: spoofed) == nil)
    }

    @Test func skillsMapToTheirEvaluatedMetric() {
        #expect(AccuracyCard.metric(forSkill: "head_stability") == .headStability)
        #expect(AccuracyCard.metric(forSkill: "balance") == .balance)
        #expect(AccuracyCard.metric(forSkill: "footwork") == .firstMovement)
        #expect(AccuracyCard.metric(forSkill: "contact_quality") == nil)
    }
}
