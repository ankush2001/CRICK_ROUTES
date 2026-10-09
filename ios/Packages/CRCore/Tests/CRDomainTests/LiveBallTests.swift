import Foundation
import Testing
@testable import CRContract
@testable import CRDomain

/// Live mode's words, running list, reconciliation and setup fields (docs/LIVE_SPEED.md).
@Suite("Live mode: HUD words, summary and reconciliation")
struct LiveBallTests {
    static let measured = LiveBallResult(number: 4, release: 10.2, bounce: 10.62, speedKph: 112.4, speedLowKph: 104.2, speedHighKph: 120.1,
                                         speedConfidence: 0.9, lengthM: 6.24, lengthZone: .good, lengthConfidence: 0.7, publishedAt: 10.71)
    static let noSpeed = LiveBallResult(number: 5, release: 40.0, speedGap: .bounceNotFound, publishedAt: 40.9)

    // MARK: Words

    @Test func theCardNeverShowsASpeedWithoutItsRangeAndBeta() {
        #expect(LiveBallText.headline(Self.measured) == "Ball 4 · ≈ 112 km/h · 104–120 · Beta")
        #expect(LiveBallText.length(Self.measured) == "Good length · 6.2 m")
        #expect(LiveBallText.fix(Self.measured) == nil)
        // A speed without its range is not a speed.
        var bare = Self.measured
        bare.speedLowKph = nil
        #expect(!bare.hasSpeed)
        #expect(LiveBallText.headline(bare) == "Ball 4 · Speed not measurable")
    }

    @Test func notMeasurableSaysWhyAndTheFixInOneLine() {
        #expect(LiveBallText.headline(Self.noSpeed) == "Ball 5 · Speed not measurable")
        #expect(LiveBallText.fix(Self.noSpeed) == "Bounce not seen: raise the phone")
        #expect(LiveBallText.length(Self.noSpeed) == "Length not measurable")
        for reason in SpeedGapReason.allCases {
            let line = LiveBallText.shortFix(reason)
            #expect(line.contains(":") && line.count < 60, "one short line: \(line)")
        }
    }

    @Test func voiceOverReadsTheRangeTheLengthAndBeta() {
        #expect(LiveBallText.accessibility(Self.measured)
                == "Ball 4: About 112 kilometres per hour, likely between 104 and 120. Good length, 6.2 metres. Beta: not checked against a radar gun yet.")
        #expect(LiveBallText.accessibility(Self.noSpeed)
                == "Ball 5: speed not measurable. Bounce not seen: raise the phone. Length not measurable.")
    }

    @Test func theVoiceIsShort() {
        #expect(LiveBallText.callout(Self.measured) == "Ball 4, about 112")
        #expect(LiveBallText.callout(Self.noSpeed) == "Ball 5, no speed")
        #expect(LiveBallText.skipped(LiveSkip(time: 3, reason: .fellBehind)).contains("measured after recording"))
    }

    @Test func confidenceIsCappedLikeEveryUnvalidatedSpeed() {
        #expect(Self.measured.speedConfidence == SpeedSummary.confidenceCap)
        #expect(abs((Self.measured.latency ?? 0) - 0.09) < 1e-9)
        #expect(Self.noSpeed.latency == nil)
    }

    // MARK: Running list

    @Test func theRunningListHasTheMedianAndFastestWithTheirRanges() {
        let balls = [
            LiveBallResult(number: 1, release: 1, speedKph: 100, speedLowKph: 92, speedHighKph: 108, publishedAt: 2),
            LiveBallResult(number: 2, release: 30, speedKph: 116, speedLowKph: 108, speedHighKph: 124, publishedAt: 31),
            LiveBallResult(number: 3, release: 60, speedGap: .rangeTooWide, publishedAt: 61),
            LiveBallResult(number: 4, release: 90, speedKph: 108, speedLowKph: 101, speedHighKph: 115, publishedAt: 91),
        ]
        let s = LiveBallSummary(balls)
        #expect(s.measuredCount == 3)
        #expect(s.medianText == "Median ≈ 108 km/h · 100–116 · 3 balls")
        #expect(s.fastestText == "Fastest ≈ 116 km/h · 108–124 · Ball 2")
        #expect(s.recent(2).map(\.number) == [4, 3])
        #expect(s.medianAccessibility?.contains("likely between") == true)
        #expect(LiveBallSummary([]).medianText == nil && LiveBallSummary([Self.noSpeed]).fastest == nil)
    }

    // MARK: Reconciliation

    /// The golden on-device result: balls 1, 2 and 15 have speeds; 3 and 5 no bounce / out of frame; 4 a length only.
    func live(_ number: Int, _ release: Double, kph: Double? = nil, low: Double = 0, high: Double = 0, zone: LengthZone? = nil,
              length: Double? = nil, gap: SpeedGapReason? = nil) -> LiveBallResult {
        LiveBallResult(number: number, release: release, speedKph: kph, speedLowKph: kph == nil ? nil : low,
                       speedHighKph: kph == nil ? nil : high, speedGap: kph == nil ? (gap ?? .bounceNotFound) : nil,
                       lengthM: length, lengthZone: zone, publishedAt: release + 1)
    }

    @Test func liveBallsAreMatchedByReleaseAndFlaggedWhenTheFullAnalysisDisagrees() throws {
        let post = try fixture("session-ondevice-pose-ball")
        let zones = try defaultClassifier()
        let rows = [
            live(1, 3.40, kph: 110, low: 102, high: 118, zone: .good, length: 6.1),   // 112.4 inside → confirmed
            live(2, 7.70, kph: 120, low: 114, high: 126, zone: .backOfLength, length: 8.3), // 96.1 outside → updated
            live(3, 12.10, kph: 99, low: 90, high: 108),                                // post: no speed → updated
            live(4, 16.60, zone: .full, length: 3.0, gap: .fitFailed),                  // no speed either side, zone same
            live(5, 40.00, kph: 101, low: 93, high: 109),                               // nothing near 40 s → not confirmed
            live(6, 63.95, zone: .good, length: 5.2),                                   // post measured 88 → now measured
        ]
        let r = LiveReconciliation.make(live: rows, post: post, zones: zones)
        #expect(r.rows.count == 6)
        #expect(r.rows[0].isConfirmed && !r.rows[0].isUpdated)
        #expect(r.rows[1].changes == [.speed(liveKph: 120, postKph: 96.1, postLowKph: 87.6, postHighKph: 104.6)])
        #expect(r.rows[2].changes == [.speedNowNotMeasurable(.bounceNotFound)])
        #expect(r.rows[3].changes.isEmpty && r.rows[3].postIndex == 4)
        #expect(!r.rows[4].isConfirmed && r.rows[4].isUpdated)
        #expect(r.rows[5].changes.contains(.speedNowMeasured(postKph: 88, postLowKph: 79.5, postHighKph: 96.5)))
        #expect(r.updated.map(\.live.number) == [2, 3, 5, 6])
        // Ball 5 (out of frame) was never shown live.
        #expect(r.postOnlyBallCount == 1)
        #expect(LiveReconciliation.text(r.rows[1]) == "Ball 2 updated after full analysis: ≈ 96 km/h · 88–105 (live ≈ 120)")
        #expect(LiveReconciliation.text(r.rows[4]) == "Ball 5: not confirmed by the full analysis")
        #expect(LiveReconciliation.text(r.rows[0]) == "Ball 1: confirmed by the full analysis")
    }

    @Test func aDifferentLengthZoneIsAnUpdate() throws {
        let post = try fixture("session-ondevice-pose-ball")
        let r = LiveReconciliation.make(live: [live(1, 3.37, kph: 112, low: 104, high: 121, zone: .full, length: 3.9)],
                                        post: post, zones: try defaultClassifier())
        #expect(r.rows[0].changes == [.zone(live: .full, post: .good)])
        #expect(LiveReconciliation.text(r.rows[0]).contains("Good length (live Full)"))
    }

    @Test func liveNumbersThatDifferFromTheFullAnalysisAreNamedBoth() throws {
        let post = try fixture("session-ondevice-pose-ball")
        let r = LiveReconciliation.make(live: [live(14, 63.93, kph: 120, low: 112, high: 128)], post: post, zones: try defaultClassifier())
        #expect(LiveReconciliation.text(r.rows[0]).hasPrefix("Ball 14 → Ball 15 updated after full analysis"))
    }

    // MARK: Setup and segments

    @Test func theBallTypeIsSavedWithTheSetupAndOlderSessionsStillOpen() throws {
        let setup = SessionSetup(battingHand: .right, cameraPosition: .behindBowler, ballType: .tennis)
        let back = try JSONDecoder().decode(SessionSetup.self, from: JSONEncoder().encode(setup))
        #expect(back.ballType == .tennis)
        let old = try JSONDecoder().decode(SessionSetup.self, from: Data(#"{"mode":"NETS","battingHand":"RIGHT"}"#.utf8))
        #expect(old.ballType == nil)
        let newer = try JSONDecoder().decode(SessionSetup.self, from: Data(#"{"mode":"NETS","ballType":"PINK_LEATHER"}"#.utf8))
        #expect(newer.ballType == nil, "an unknown ball reads as not sure")
        let video = VideoMetadata(durationSeconds: 10, width: 1080, height: 1920, fps: 240, fileSizeBytes: 1)
        #expect(setup.context(sessionId: "s", video: video).ballType == .tennis)
    }

    @Test func calibrationSegmentsCoverTheVideoInOrder() {
        let cal = Calibration(method: .tapStumpsBothEnds, imagePoints: [], homography: [])
        let segs = [CalibrationSegment(start: 95, calibration: cal), CalibrationSegment(start: 0, calibration: cal, gravity: [0, 1, 0]),
                    CalibrationSegment(start: 60, calibration: nil)]
        let r = CalibrationSegment.ranges(segs)
        #expect(r.map(\.range.lowerBound) == [0, 60, 95])
        #expect(r[0].range.upperBound == 60 && r[1].segment.calibration == nil && r[2].range.upperBound == .infinity)
        #expect(r[0].segment.gravity == [0, 1, 0])
    }

    @Test func liveResultsRoundTripForTheLiveLog() throws {
        let data = try JSONEncoder().encode([Self.measured, Self.noSpeed])
        #expect(try JSONDecoder().decode([LiveBallResult].self, from: data) == [Self.measured, Self.noSpeed])
    }
}
