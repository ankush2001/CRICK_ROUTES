import Foundation
import Testing
@testable import CRContract
@testable import CRDomain

@Suite("Speed summary (contract 1.3)")
struct SpeedSummaryTests {
    @Test func theOnDeviceGoldenHasThreeSpeedsAndSaysWhyTheRestHaveNone() throws {
        let r = try fixture("session-ondevice-pose-ball")
        let s = try #require(SpeedSummary.make(result: r))
        #expect(s.measuredCount == 3)
        #expect(s.fastest?.index == 1)
        #expect(s.median?.sampleSize == 3)
        #expect(Set(s.unmeasuredByReason.map(\.reason)).isSuperset(of: [.bounceNotFound, .rangeTooWide, .ballOutOfFrame]))
        #expect(s.readings.allSatisfy { $0.method == .bounceFit })
    }

    @Test func simulatedSpeedsWithoutARangeAreNeverSummarised() throws {
        let mock = try fixture("session-nets-pace-rhb")
        #expect(mock.deliveries.contains { $0.ball?.speedKph != nil })
        #expect(SpeedSummary.make(result: mock) == nil)
    }

    @Test func aRealSpeedWithoutARangeIsLeftOut() throws {
        var r = try fixture("session-ondevice-pose-ball")
        r.input.cameraPosition = .behindBowler
        for i in r.deliveries.indices { r.deliveries[i].ball?.speedRangeKph = nil }
        let s = try #require(SpeedSummary.make(result: r))
        #expect(s.measuredCount == 0 && s.median == nil && s.fastest == nil)
    }

    @Test func confidenceIsCappedEvenForOlderOrForeignResults() throws {
        var r = try fixture("session-ondevice-pose-ball")
        for i in r.deliveries.indices where r.deliveries[i].ball?.speedKph != nil { r.deliveries[i].ball?.speedKph?.confidence = 0.97 }
        let s = try #require(SpeedSummary.make(result: r))
        #expect(s.readings.allSatisfy { $0.confidence == SpeedSummary.confidenceCap })
        #expect(s.median?.level != .high)
    }

    @Test func wordsAlwaysCarryTheRange() {
        #expect(SpeedSummary.text(kph: 112.4, low: 103.9, high: 120.9) == "≈ 112 km/h · 104–121")
        #expect(SpeedSummary.spoken(kph: 112.4, low: 103.9, high: 120.9) == "About 112 kilometres per hour, likely between 104 and 121")
    }

    @Test func reasonsRoundTripThroughTheWarningText() {
        for reason in SpeedGapReason.allCases {
            #expect(SpeedGapReason.from(warning: "Balls 2 and 3: \(reason.warningText).") == reason)
        }
        #expect(SpeedGapReason.from(warning: "Something else entirely") == nil)
    }

    @Test func theAccuracyCardSaysSpeedIsNotCheckedAgainstARadarGun() throws {
        let report = try loadJSON(AccuracyReport.self, "config/accuracy.v1.json")
        for r in [report, nil] as [AccuracyReport?] {
            let lines = try #require(AccuracyCardText.lines(.ballSpeed, report: r, simulated: false))
            #expect(lines.first?.hasPrefix("Not checked against a radar gun yet") == true)
            #expect(lines.joined().contains("30 balls"))
        }
        #expect(AccuracyCardText.lines(.ballSpeed, report: report, simulated: true) == nil)
        #expect(AccuracyMetricID.ballSpeed.unit == "km/h" && AccuracyMetricID.ballSpeed.tolerance == 5)
    }
}
