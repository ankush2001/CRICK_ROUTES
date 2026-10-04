import Foundation
import Testing
@testable import CRContract
@testable import CRDomain

// Cycle 2 #1: the evaluation set's label format, the agreement maths, accuracy.v1.json and the
// "How accurate is this?" wording.

private let repoDir = contractDir.deletingLastPathComponent()

private func labelJSON(_ deliveries: String, version: Int = 1, schema: String = "crickroutes.eval-labels") -> Data {
    Data("""
    {"schema": "\(schema)", "version": \(version),
     "clip": {"file": "x.mov", "fps": 240, "width": 1080, "height": 1920},
     "setup": {"cameraPosition": "BEHIND_BOWLER", "battingHand": "RIGHT", "bowlerType": "PACE", "captureProfile": "TRIPOD_NETS", "mode": "NETS"},
     "calibrations": [],
     "labelling": {"by": "test", "date": "2026-10-05", "reviewedByFounder": false, "blind": true},
     "deliveries": [\(deliveries)]}
    """.utf8)
}

@Suite("Evaluation labels")
struct EvalLabelTests {
    @Test func readsTheCommittedSyntheticExample() throws {
        let f = try EvalLabelFile.decode(Data(contentsOf: repoDir.appendingPathComponent("ml/eval/example.labels.json")))
        #expect(f.clip.fps == 240 && f.clip.width == 1080)
        #expect(f.setup.cameraPosition == .behindBowler && f.setup.bowlerType == .pace)
        #expect(f.deliveries.count == 3)
        let d1 = f.deliveries[0]
        #expect(d1.releaseFrame == .value(808))
        #expect(d1.bounce == .seen(frame: 878, u: 530.5, v: 1004))
        #expect(d1.firstMovement == .value(.forward) && d1.headMoved == .value(.no))
        #expect(d1.balanceAtContact == .value(.balanced) && d1.lengthBand == .value(.good))
        #expect(f.deliveries[1].bounce == .notVisible && f.deliveries[1].firstMovement == .cantTell)
        #expect(f.deliveries[2].releaseFrame == .cantTell && f.deliveries[2].bounce == .cantTell)
        #expect(f.deliveries[2].lengthM == 9.6)
        #expect(f.seconds(240) == 1)
    }

    @Test func missingFieldsAreCantTell() throws {
        let f = try EvalLabelFile.decode(labelJSON(#"{"id": "d1"}"#))
        let d = try #require(f.deliveries.first)
        #expect(d.releaseFrame == .cantTell && d.bounce == .cantTell && d.headMoved == .cantTell)
        #expect(d.firstMovement == .cantTell && d.balanceAtContact == .cantTell && d.lengthBand == .cantTell && d.lengthM == nil)
    }

    @Test func refusesOtherFilesAndNewerVersions() {
        #expect(throws: EvalLabelFile.ReadError.unsupportedVersion(2)) { try EvalLabelFile.decode(labelJSON("", version: 2)) }
        #expect(throws: EvalLabelFile.ReadError.unsupportedVersion(0)) { try EvalLabelFile.decode(labelJSON("", version: 0)) }
        #expect(throws: EvalLabelFile.ReadError.notALabelFile("something.else")) {
            try EvalLabelFile.decode(labelJSON("", schema: "something.else"))
        }
        // A value outside the allowed set is an error, not silently "can't tell".
        #expect(throws: (any Error).self) { try EvalLabelFile.decode(labelJSON(#"{"id": "d1", "headMoved": "MAYBE"}"#)) }
        #expect(throws: (any Error).self) { try EvalLabelFile.decode(labelJSON(#"{"id": "d1", "bounce": "SOMEWHERE"}"#)) }
    }

    @Test func roundTrips() throws {
        let f = EvalLabelFile(
            clip: .init(file: "a.mov", fps: 240, width: 1080, height: 1920),
            setup: .init(cameraPosition: .sideOnOff, battingHand: .left, bowlerType: .spin),
            calibrations: [.init(fromSeconds: 0, taps: [.nearStumps: (1, 2)], note: "n")],
            labelling: .init(by: "founder", date: "2026-10-05", reviewedByFounder: true, blind: true),
            deliveries: [
                LabelledDelivery(id: "d1", releaseFrame: .value(10), bounce: .seen(frame: 90, u: 1.5, v: 2),
                                 firstMovement: .value(.none), headMoved: .value(.yes), balanceAtContact: .value(.fallingAway),
                                 lengthBand: .value(.yorker), lengthM: 1.2, notes: "x"),
                LabelledDelivery(id: "d2", releaseFrame: .cantTell, bounce: .notVisible),
            ])
        let back = try EvalLabelFile.decode(f.encoded())
        #expect(back == f)
        let text = String(decoding: try f.encoded(), as: UTF8.self)
        #expect(text.contains("\"CANT_TELL\"") && text.contains("\"NOT_VISIBLE\"") && text.contains("\"version\" : 1"))
    }

    @Test func calibrationForTheEngine() throws {
        let taps: [EvalLabelFile.CalibrationSegment.Tap: (Double, Double)] = [
            .nearStumps: (540, 1500), .nearCreaseLeft: (180, 1380), .nearCreaseRight: (900, 1380),
            .farStumps: (540, 900), .farCreaseLeft: (465, 908), .farCreaseRight: (615, 908),
            .nearStumpsTop: (540, 1250), .farStumpsTop: (540, 870)]
        let seg = EvalLabelFile.CalibrationSegment(fromSeconds: 0, taps: taps)
        let right = try #require(seg.contractCalibration(width: 1080, height: 1920, battingHand: .right))
        #expect(right.method == .tapStumpsBothEnds)
        // Batting stumps, bowling stumps, then the batting crease off and leg ends (off is image-left for a right-hander).
        let h = 1920.0, w = 1080.0
        let expected: [[Double]] = [[0.5, 900 / h], [0.5, 1500 / h], [465 / w, 908 / h], [615 / w, 908 / h]]
        #expect(right.imagePoints == expected)
        #expect(right.extraImagePoints?.count == 4)
        #expect(right.extraImagePoints?[0] == [180.0 / 1080, 1380.0 / 1920])
        #expect(right.extraImagePoints?[2] == [0.5, 870.0 / 1920])   // batting stumps top, then bowling
        let left = try #require(seg.contractCalibration(width: 1080, height: 1920, battingHand: .left))
        #expect(left.imagePoints[2] == [615.0 / 1080, 908.0 / 1920])
        #expect(left.extraImagePoints?[0] == [900.0 / 1080, 1380.0 / 1920])
        var noTops = taps
        noTops[.nearStumpsTop] = nil
        #expect(EvalLabelFile.CalibrationSegment(fromSeconds: 0, taps: noTops)
            .contractCalibration(width: 1080, height: 1920, battingHand: .right)?.extraImagePoints?.count == 2)
        var missing = taps
        missing[.farStumps] = nil
        #expect(EvalLabelFile.CalibrationSegment(fromSeconds: 0, taps: missing).contractCalibration(width: 1080, height: 1920, battingHand: .right) == nil)
    }

    @Test func calibrationSegmentsCoverTheClip() throws {
        var f = try EvalLabelFile.decode(labelJSON(""))
        f.calibrations = [.init(fromSeconds: 50, taps: [:], note: "b"), .init(fromSeconds: 0, taps: [:], note: "a")]
        #expect(f.calibrationSegment(at: 10)?.note == "a")
        #expect(f.calibrationSegment(at: 50)?.note == "b")
        #expect(f.calibrationSegment(at: 500)?.note == "b")
        #expect(f.calibrationRanges.map(\.range) == [0..<50, 50..<Double.infinity])
    }
}

@Suite("Evaluation statistics")
struct EvalStatsTests {
    @Test func wilsonKnownValues() throws {
        let a = try #require(EvalStats.wilson(5, 7))
        #expect(abs(a.lowerBound - 0.3589) < 0.001 && abs(a.upperBound - 0.9178) < 0.001)
        let none = try #require(EvalStats.wilson(0, 10))
        #expect(none.lowerBound == 0 && abs(none.upperBound - 0.2775) < 0.001)
        let all = try #require(EvalStats.wilson(10, 10))
        #expect(abs(all.lowerBound - 0.7225) < 0.001 && abs(all.upperBound - 1) < 1e-9)
        let half = try #require(EvalStats.wilson(20, 40))
        #expect(abs(half.lowerBound - 0.3520) < 0.001 && abs(half.upperBound - 0.6480) < 0.001)
        #expect(EvalStats.wilson(0, 0) == nil)
        #expect(EvalStats.wilson(3, 2) == nil)
    }

    @Test func meansMediansAndTIntervals() throws {
        #expect(EvalStats.median([3, 1, 2]) == 2 && EvalStats.median([4, 1, 2, 3]) == 2.5 && EvalStats.median([]) == nil)
        #expect(EvalStats.sd([1, 2, 3]) == 1 && EvalStats.sd([1]) == nil)
        let ci = try #require(EvalStats.meanInterval95([1, 2, 3]))   // 2 ± 4.303 / √3
        #expect(abs(ci.lowerBound - (2 - 4.303 / 3.0.squareRoot())) < 1e-9 && abs(ci.upperBound - (2 + 4.303 / 3.0.squareRoot())) < 1e-9)
        #expect(EvalStats.meanInterval95([1, 2, 3], nonNegative: true)?.lowerBound == 0)
        #expect(EvalStats.meanInterval95([5]) == nil)
        #expect(EvalStats.tCritical95(df: 6) == 2.447 && EvalStats.tCritical95(df: 100) == EvalStats.z95)
    }
}

@Suite("Evaluation comparison and accuracy.v1.json")
struct EvalComparisonTests {
    /// Labels against the on-device fixture (15 deliveries; d001 released 3.367 s, bounce 3.659 s,
    /// 6.2 m, head 0.98, balance 1, FORWARD; d002 7.767 s, bounce 8.059 s, 8.4 m; d003 12.167 s, no
    /// bounce, BACK).
    func comparison() throws -> EvalComparison {
        let labels = try EvalLabelFile.decode(labelJSON("""
        {"id": "d1", "releaseFrame": 808, "bounce": {"frame": 880, "u": 1, "v": 2}, "firstMovement": "FORWARD",
         "headMoved": "NO", "balanceAtContact": "BALANCED", "lengthBand": "GOOD"},
        {"id": "d2", "releaseFrame": 1864, "bounce": {"frame": 1930, "u": 1, "v": 2}, "firstMovement": "BACK",
         "headMoved": "YES", "balanceAtContact": "CANT_TELL", "lengthBand": "SHORT"},
        {"id": "d3", "releaseFrame": 2920, "bounce": "NOT_VISIBLE", "firstMovement": "BACK", "headMoved": "CANT_TELL",
         "balanceAtContact": "FALLING_AWAY", "lengthBand": "CANT_TELL"},
        {"id": "d4", "releaseFrame": "CANT_TELL"},
        {"id": "d5", "releaseFrame": 24000, "lengthBand": "GOOD"}
        """))
        let result = try fixture("session-ondevice-pose-ball")
        return EvalComparison.compare(labels: labels, runs: [.init(range: 0..<Double.infinity, result: result)],
                                      zones: try defaultClassifier()) { _, _, _ in 6.0 }
    }

    @Test func countsAgreementCantTellAndNotMeasurable() throws {
        let c = try comparison()
        func t(_ id: AccuracyMetricID) -> EvalTally { c.tallies[id] ?? EvalTally() }
        #expect(c.clips == 1 && c.labelledDeliveries == 5)
        #expect(t(.deliveriesFound).labelled == 5 && t(.deliveriesFound).labelCantTell == 1)
        #expect(t(.deliveriesFound).compared == 4 && t(.deliveriesFound).agreed == 3)
        #expect(t(.deliveryPrecision).compared == 15 && t(.deliveryPrecision).agreed == 3)
        #expect(t(.releaseFrame).compared == 3 && t(.releaseFrame).agreed == 3 && t(.releaseFrame).engineNotMeasurable == 1)
        #expect(t(.bounceFound).compared == 3 && t(.bounceFound).agreed == 3 && t(.bounceFound).labelCantTell == 1)
        #expect(t(.bounceFrame).compared == 2 && t(.bounceFrame).agreed == 1)
        #expect(t(.bounceFrame).errors == [-1.84, 4.16])
        #expect(t(.bouncePointLength).errors == [0.2, 2.4] && t(.bouncePointLength).agreed == 1)
        #expect(t(.lengthBand).compared == 2 && t(.lengthBand).agreed == 1)
        #expect(t(.lengthBand).labelCantTell == 1 && t(.lengthBand).engineNotMeasurable == 1)
        #expect(t(.firstMovement).compared == 3 && t(.firstMovement).agreed == 2 && t(.firstMovement).labelCantTell == 1)
        #expect(t(.headStability).compared == 2 && t(.headStability).agreed == 1 && t(.headStability).labelCantTell == 2)
        #expect(t(.balance).compared == 2 && t(.balance).agreed == 1 && t(.balance).labelCantTell == 2)
        #expect(t(.lengthTape).labelled == 0)
        #expect(c.rows.first?.engineId == "d001" && c.rows.last?.engineId == nil)
    }

    @Test func aRunOnlyCountsItsOwnStretchOfTheClip() throws {
        let labels = try EvalLabelFile.decode(labelJSON(#"{"id": "d1", "releaseFrame": 808}"#))
        let result = try fixture("session-ondevice-pose-ball")
        // The run covers 5 s onwards: d001 (3.4 s) is outside it, so the labelled ball isn't found.
        let c = EvalComparison.compare(labels: labels, runs: [.init(range: 5..<Double.infinity, result: result)], zones: nil)
        #expect(c.tallies[.deliveriesFound]?.agreed == 0)
        #expect(c.tallies[.deliveryPrecision]?.compared == 14)
    }

    @Test func acrossNeverAgreesAndUnknownIsNotMeasurable() {
        #expect(EvalComparison.movementLabel(.forward) == .some(.forward))
        #expect(EvalComparison.movementLabel(.across) == .some(nil))
        #expect(EvalComparison.movementLabel(.unknown) == nil)
        #expect(EvalComparison.movementLabel(nil) == nil)
    }

    @Test func reportRoundTripsAndCarriesIntervals() throws {
        let report = AccuracyReport.make(from: try comparison(), date: "2026-10-05",
                                         engine: .init(id: "ondevice-pose", version: "0.2.0"), summary: "a test clip",
                                         labelsReviewed: false, labelledBy: "test")
        let back = try JSONDecoder().decode(AccuracyReport.self, from: report.encoded())
        #expect(back == report)
        let head = try #require(back.metric(.headStability))
        #expect(head.kind == .agreement && head.n == 2 && head.agreed == 1 && head.agreement == 0.5)
        #expect(head.low == 0.095 && head.high == 0.905)
        let bounce = try #require(back.metric(.bounceFrame))
        #expect(bounce.kind == .error && bounce.unit == "frames" && bounce.tolerance == 2)
        #expect(bounce.meanAbsError == 3 && bounce.medianAbsError == 3 && bounce.bias == 1.16)
        #expect(back.metrics.count == AccuracyMetricID.allCases.count)
        // The labels say behind the bowler: pose results carry the caveat, ball results don't.
        #expect(head.caveat == "All 2 balls were filmed from behind the bowler, where the app may be following the bowler or the non-striker rather than the batter, so this says little about how well it reads the batter.")
        #expect(back.metric(.lengthBand)?.caveat == nil && back.metric(.bounceFrame)?.caveat == nil)
        #expect(back.metric(.lengthTape)?.n == 0 && back.metric(.lengthTape)?.low == nil)
    }

    @Test func theCommittedFileReads() throws {
        let data = try Data(contentsOf: contractDir.appendingPathComponent("config/accuracy.v1.json"))
        let report = try JSONDecoder().decode(AccuracyReport.self, from: data)
        #expect(report.engine?.id == "ondevice-pose")
        #expect(report.metrics.allSatisfy { $0.n <= $0.labelled || $0.id == AccuracyMetricID.deliveryPrecision.rawValue })
        #expect(report.metrics.allSatisfy { $0.agreed <= $0.n })
    }

    @Test func markdownTableReplacesOnlyTheMarkedBlock() throws {
        let report = AccuracyReport.make(from: try comparison(), date: "2026-10-05", engine: .init(id: "ondevice-pose", version: "0.2.0"),
                                         summary: "a test clip", labelsReviewed: false, labelledBy: "test")
        let doc = "# Title\n<!-- eval:start -->\nold\n<!-- eval:end -->\nafter\n"
        let out = try #require(report.replacingTable(in: doc))
        #expect(out.hasPrefix("# Title\n<!-- eval:start -->\nRun **2026-10-05**"))
        #expect(out.hasSuffix("<!-- eval:end -->\nafter\n") && !out.contains("old"))
        #expect(out.contains("| Head stability | 1 of 2 | 2 | 10%–91% |"), "0.095 shows as 10%")
        #expect(out.contains("| Bounce frame | 1 of 2 within ±2.0 frames | 2 |"))
        #expect(report.replacingTable(in: "no markers") == nil)
    }
}

@Suite("How accurate is this? wording")
struct AccuracyCardTextTests {
    func report(head: AccuracyReport.Metric?, reviewed: Bool = false) -> AccuracyReport {
        AccuracyReport(date: "2026-10-05", engine: .init(id: "ondevice-pose", version: "0.2.0"),
                       sample: .init(clips: 1, labelledDeliveries: 7, summary: "one founder clip", labelsReviewed: reviewed),
                       metrics: [head].compactMap { $0 })
    }

    @Test func withData() throws {
        let m = AccuracyReport.Metric(id: "head_stability", kind: .agreement, labelled: 7, n: 7, agreed: 5, low: 0.359, high: 0.918)
        let lines = try #require(AccuracyCardText.lines(.headStability, report: report(head: m), simulated: false))
        #expect(lines == [
            "Head stability agreed with a person on 5 of 7 labelled balls (one founder clip; small sample).",
            "With so few balls the true rate could be anywhere from 36% to 92% (95% range).",
            "The labels are a first pass and haven't been double-checked yet.",
            "Last checked 5 Oct 2026.",
        ])
    }

    @Test func aCaveatIsSaidRightAfterTheNumber() throws {
        let m = AccuracyReport.Metric(id: "balance", kind: .agreement, labelled: 7, n: 3, agreed: 3, low: 0.44, high: 1,
                                      caveat: "All 3 balls were filmed from behind the bowler.")
        let r = AccuracyReport(date: nil, engine: nil,
                               sample: .init(clips: 1, labelledDeliveries: 7, summary: "one founder clip", labelsReviewed: true),
                               metrics: [m])
        let lines = try #require(AccuracyCardText.lines(.balance, report: r, simulated: false))
        #expect(lines[0] == "Balance at contact agreed with a person on 3 of 3 labelled balls (one founder clip; small sample).")
        #expect(lines[1] == "All 3 balls were filmed from behind the bowler.")
        #expect(!lines.contains { $0.hasPrefix("Last checked") })
    }

    @Test func skippedBallsAndReviewedLabels() throws {
        let m = AccuracyReport.Metric(id: "head_stability", kind: .agreement, labelled: 50, n: 45, agreed: 40, low: 0.77, high: 0.95,
                                      labelCantTell: 3, engineNotMeasurable: 2)
        let lines = try #require(AccuracyCardText.lines(.headStability, report: report(head: m, reviewed: true), simulated: false))
        #expect(lines[0] == "Head stability agreed with a person on 40 of 45 labelled balls (one founder clip).")
        #expect(lines.contains("5 more balls aren't counted: the person or the app couldn't tell."))
        #expect(!lines.contains { $0.contains("first pass") })
    }

    @Test func withoutData() throws {
        #expect(AccuracyCardText.lines(.balance, report: nil, simulated: false)
            == ["Not checked yet: we haven't compared balance at contact with a person's labels, so we can't say how often it's right."])
        let none = try #require(AccuracyCardText.lines(.balance, report: report(head: nil), simulated: false))
        #expect(none.first?.hasPrefix("Not checked yet") == true)
        let nothingToCompare = AccuracyReport.Metric(id: "head_stability", kind: .agreement, labelled: 7, n: 0, agreed: 0, labelCantTell: 7)
        let lines = try #require(AccuracyCardText.lines(.headStability, report: report(head: nothingToCompare), simulated: false))
        #expect(lines.first == "Not checked yet: on the 7 balls labelled so far, a person or the app couldn't tell, so there's nothing to compare.")
        #expect(!lines.joined().contains("%"))
    }

    @Test func lengthSaysTapeMarksAreStillToCome() throws {
        let band = AccuracyReport.Metric(id: "length_band", kind: .agreement, labelled: 7, n: 3, agreed: 2, low: 0.2, high: 0.94)
        let r = AccuracyReport(date: "2026-10-05", engine: nil,
                               sample: .init(clips: 1, labelledDeliveries: 7, summary: "one founder clip", labelsReviewed: false),
                               metrics: [band])
        let lines = try #require(AccuracyCardText.lines(.lengthBand, report: r, simulated: false))
        #expect(lines[0].hasPrefix("The length zone agreed with a person on 2 of 3 labelled balls"))
        #expect(lines.contains("Not yet checked against tape marks on a real pitch."))
    }

    @Test func simulatedNeverGetsANumber() {
        let m = AccuracyReport.Metric(id: "head_stability", kind: .agreement, labelled: 7, n: 7, agreed: 5, low: 0.359, high: 0.918)
        #expect(AccuracyCardText.lines(.headStability, report: report(head: m), simulated: true) == nil)
        #expect(AccuracyCardText.lines(.headStability, report: nil, simulated: true) == nil)
    }
}
