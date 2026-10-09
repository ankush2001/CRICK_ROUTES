import Foundation
import Testing
@testable import CRContract
@testable import CRDomain

/// Speed gun mode (Cycle 3 #5): the bowler's HUD, the voice and the spell summary, under Maya's
/// honest-speed rules (never a bare speed; "clearly" only when ranges don't overlap; the full
/// analysis replaces live values and marks them "updated").
@Suite("Speed gun: HUD, voice and spell summary")
struct SpeedGunTests {
    static func ball(_ n: Int, _ kph: Double?, _ low: Double = 0, _ high: Double = 0, gap: SpeedGapReason? = nil,
                     zone: LengthZone? = nil, release: Double? = nil) -> LiveBallResult {
        LiveBallResult(number: n, release: release ?? Double(n) * 30, bounce: kph == nil ? nil : (release ?? Double(n) * 30) + 0.4,
                       speedKph: kph, speedLowKph: kph == nil ? nil : low, speedHighKph: kph == nil ? nil : high,
                       speedConfidence: kph == nil ? nil : 0.7, speedGap: kph == nil ? (gap ?? .bounceNotFound) : nil,
                       lengthM: zone == nil ? nil : 6.4, lengthZone: zone, publishedAt: (release ?? Double(n) * 30) + 1)
    }

    /// Live mode's seeded stream (`LiveModeDebug.demoBalls`): 104, no bounce, 112.
    static let seeded = [ball(1, 104.3, 96.2, 112.5, zone: .good), ball(2, nil), ball(3, 112.4, 104.2, 120.1, zone: .backOfLength)]

    // MARK: HUD

    @Test func theBigLineIsAlwaysARangeWithBeta() {
        let hud = SpeedGunHUD(results: Self.seeded)
        #expect(hud.bigLine == "≈ 112")
        #expect(hud.rangeLine == "km/h · 104–120 · Beta")
        #expect(hud.headline == "≈ 112 km/h · 104–120 · Beta")
        #expect(hud.ballLine == "Ball 3 · Back of length")
        #expect(hud.missLine == nil)
        #expect(hud.accessibility?.contains("likely between 104 and 120") == true && hud.accessibility?.contains("Beta") == true)
        // A speed without its range never reaches the big line.
        var bare = Self.seeded[2]
        bare.speedHighKph = nil
        let noRange = SpeedGunHUD(results: [bare])
        #expect(noRange.bigLine == nil && noRange.rangeLine == nil && noRange.headline == "Not measured")
        #expect(noRange.missLine == "Not measured: keep the ball in view to the bounce")
    }

    @Test func aMissIsShownAsPlainlyAsASpeed() {
        let hud = SpeedGunHUD(results: Array(Self.seeded.prefix(2)))
        #expect(hud.headline == "Not measured" && hud.bigLine == nil)
        #expect(hud.missLine == "Bounce not seen: raise the phone")
        #expect(hud.ballLine == "Ball 2")
        #expect(hud.accessibility?.hasPrefix("Ball 2: speed not measurable") == true)
    }

    @Test func overCountMedianAndFastestAreRanges() {
        let hud = SpeedGunHUD(results: Self.seeded, skipped: 4)
        #expect(hud.ballsSeen == 7 && hud.measuredCount == 2)
        #expect(hud.overText == "Over 2 · ball 1")
        #expect(SpeedGunHUD.overText(6) == "Over 1 · ball 6" && SpeedGunHUD.overText(12) == "Over 2 · ball 6")
        #expect(SpeedGunHUD.overText(0) == nil)
        #expect(hud.medianText == "Median ≈ 108 km/h · 100–116 · 2 balls")
        #expect(hud.fastestText == "Fastest ≈ 112 km/h · 104–120 · ball 3")
        #expect(hud.medianAccessibility?.contains("likely between") == true)
        #expect(hud.fastestAccessibility?.contains("likely between 104 and 120") == true)
        // Every line that names a speed carries its range.
        for line in [hud.headline, hud.medianText, hud.fastestText, hud.trendText].compactMap({ $0 }) where line.contains("km/h") {
            #expect(line.contains("–"), "a speed without its range: \(line)")
        }
        let empty = SpeedGunHUD(results: [])
        #expect(empty.medianText == nil && empty.fastestText == nil && empty.overText == nil && empty.trend.isEmpty)
    }

    @Test func clearlyFasterOnlyWhenTheRangesDontOverlap() {
        let slow = SpeedEstimate(kph: 100, lowKph: 95, highKph: 104)
        #expect(SpeedComparison.compare(SpeedEstimate(kph: 110, lowKph: 105, highKph: 115), to: slow) == .clearlyFaster)
        #expect(SpeedComparison.compare(slow, to: SpeedEstimate(kph: 110, lowKph: 105, highKph: 115)) == .clearlySlower)
        // Touching ranges overlap: no claim.
        #expect(SpeedComparison.compare(SpeedEstimate(kph: 110, lowKph: 104, highKph: 116), to: slow) == .noClearDifference)
        // 12 km/h apart, but the ranges overlap: still no claim.
        #expect(SpeedComparison.compare(SpeedEstimate(kph: 112, lowKph: 103, highKph: 121), to: slow) == .noClearDifference)
        // Exhaustive over a grid: "clearly" exactly when the ranges are apart.
        for a in stride(from: 80.0, through: 130, by: 5) {
            for b in stride(from: 80.0, through: 130, by: 5) {
                let x = SpeedEstimate(kph: a, lowKph: a - 8, highKph: a + 8), y = SpeedEstimate(kph: b, lowKph: b - 8, highKph: b + 8)
                let apart = x.lowKph > y.highKph || x.highKph < y.lowKph
                #expect((SpeedComparison.compare(x, to: y) != .noClearDifference) == apart)
            }
        }
    }

    @Test func theTrendShowsTheLastSixAndOnlySaysClearlyWhenItIs() {
        // Eight balls: the trend keeps 3–8; ball 5 had no bounce.
        let balls = (1...8).map { n in n == 5 ? Self.ball(n, nil) : Self.ball(n, 100 + Double(n), 92 + Double(n), 108 + Double(n)) }
        let hud = SpeedGunHUD(results: balls)
        #expect(hud.trend.map(\.number) == [3, 4, 5, 6, 7, 8])
        #expect(hud.trend[2].speed == nil && hud.trend[2].gap == .bounceNotFound)
        #expect(hud.trendComparison?.comparison == .noClearDifference)
        #expect(hud.trendText == "No clear change over the last 6 balls")
        #expect(hud.trendAccessibility.hasPrefix("Last 6 balls: ball 3 103, 95 to 111;"))
        #expect(hud.trendAccessibility.contains("ball 5 not measured"))
        // Ball 8's range sits above ball 3's: now it may say so.
        var faster = balls
        faster[7] = Self.ball(8, 124, 116, 132)
        #expect(SpeedGunHUD(results: faster).trendText == "Ball 8 clearly faster than ball 3")
        faster[7] = Self.ball(8, 80, 72, 88)
        #expect(SpeedGunHUD(results: faster).trendText == "Ball 8 clearly slower than ball 3")
        // One measured ball: nothing to compare.
        #expect(SpeedGunHUD(results: [Self.seeded[0], Self.seeded[1]]).trendText == nil)
    }

    // MARK: Voice

    @Test func theVoiceSaysAboutAndTheRangeOrJustAbout() {
        let b = Self.ball(4, 112.4, 104.2, 120.1)
        #expect(SpeedGunVoice.callout(b, style: .full) == "Ball 4: about 112, between 104 and 120.")
        #expect(SpeedGunVoice.callout(b, style: .short) == "About 112.")
        #expect(SpeedGunVoice.intro.contains("beta") && SpeedGunVoice.intro.contains("range"))
    }

    @Test func aMissIsSpokenWithItsReason() {
        let miss = Self.ball(5, nil, gap: .bounceNotFound)
        #expect(SpeedGunVoice.callout(miss, style: .full) == "Ball 5: not measured: bounce not seen.")
        #expect(SpeedGunVoice.callout(miss, style: .short) == "Not measured: bounce not seen.")
        for reason in SpeedGapReason.allCases {
            let line = SpeedGunVoice.callout(Self.ball(2, nil, gap: reason), style: .full)
            #expect(line.hasPrefix("Ball 2: not measured: ") && SpeedGunVoice.spokenReason(reason).count < 25, "\(line)")
        }
        // Never a record, a comparison or a bare number.
        for style in SpeedGunVoice.Style.allCases {
            for r in Self.seeded {
                let line = SpeedGunVoice.callout(r, style: style).lowercased()
                #expect(!line.contains("record") && !line.contains("fastest") && !line.contains("faster"))
                if r.hasSpeed { #expect(line.contains("about")) }
            }
        }
    }

    // MARK: Spell summary

    @Test func theLiveSpellCountsSkippedBallsAndSaysItIsUnchecked() {
        let spell = SpeedGunSpell.live(Self.seeded, skipped: 1, recordedAt: Date(timeIntervalSince1970: 0), bowlerName: "Jas", ballType: .leather)
        #expect(!spell.isReconciled && spell.balls.allSatisfy { $0.check == .live })
        #expect(spell.ballCount == 4 && spell.sizeText == "4 balls · 0.4 overs")
        #expect(spell.measured.count == 2)
        #expect(spell.medianText == "Median ≈ 108 km/h · 100–116 · 2 measured balls")
        #expect(spell.fastestText == "Fastest ≈ 112 km/h · 104–120 · ball 3 · 2 measured balls")
        #expect(spell.notMeasured.map(\.reason) == [.bounceNotFound] && spell.notMeasured[0].balls == [2])
        #expect(spell.checkText.contains("hasn't checked"))
        #expect(spell.balls.allSatisfy { $0.confidence ?? 0 <= SpeedSummary.confidenceCap })
    }

    /// Live rows against the on-device golden (as `LiveBallTests`): 1 confirmed, 2 out of its live
    /// range, 3 lost its speed, 4 no speed either side, a live ball at 40 s that doesn't exist, and
    /// one measured only after recording.
    static let liveRows = [
        ball(1, 110, 102, 118, release: 3.40),
        ball(2, 120, 114, 126, release: 7.70),
        ball(3, 99, 90, 108, release: 12.10),
        ball(4, nil, gap: .fitFailed, release: 16.60),
        ball(5, 101, 93, 109, release: 40.00),
        ball(6, nil, release: 63.95),
    ]

    @Test func theFullAnalysisReplacesLiveValuesAndMarksThem() throws {
        let post = try fixture("session-ondevice-pose-ball")
        let speeds = try #require(SpeedSummary.make(result: post))
        let spell = try #require(SpeedGunSpell.reconciled(live: Self.liveRows, post: post, zones: try defaultClassifier(),
                                                          recordedAt: .now, bowlerName: "Jas", bowlerPlayerID: "ply_1"))
        #expect(spell.isReconciled && spell.bowlerPlayerID == "ply_1")
        let byNumber = Dictionary(uniqueKeysWithValues: spell.counted.map { ($0.number, $0) })
        // Ball 1: the full analysis's own value (112.4, inside the live range): confirmed, not "updated".
        let one = try #require(byNumber[1])
        #expect(one.check == .confirmed && one.speed?.kph == speeds.reading(for: one.id)?.kph && one.liveSpeed == nil)
        // Ball 2: 96 is outside 114–126: the full analysis's value, marked, with what was shown live.
        let two = try #require(byNumber[2])
        #expect(two.check == .updated && two.speed == SpeedEstimate(kph: 96.1, lowKph: 87.6, highKph: 104.6))
        #expect(two.liveSpeed == SpeedEstimate(kph: 120, lowKph: 114, highKph: 126))
        #expect(SpeedGunSpell.note(two) == "Updated after full analysis (live ≈ 120 · 114–126)")
        #expect(SpeedGunSpell.line(two) == "Ball 2 · ≈ 96 km/h · 88–105")
        // Ball 3 lost its speed: updated, and listed under its reason.
        let three = try #require(byNumber[3])
        #expect(three.check == .updated && three.speed == nil && three.gap == .bounceNotFound)
        #expect(spell.notMeasured.first { $0.reason == .bounceNotFound }?.balls.contains(3) == true)
        // Ball 4: no speed either side: confirmed.
        #expect(byNumber[4]?.check == .confirmed && byNumber[4]?.speed == nil)
        // Live ball 6 became ball 15, measured after recording.
        let fifteen = try #require(byNumber[15])
        #expect(fifteen.check == .updated && fifteen.liveNumber == 6 && fifteen.speed?.kph == 88)
        // The live ball at 40 s isn't counted.
        #expect(spell.notConfirmed.map(\.liveNumber) == [5] && byNumber.values.allSatisfy { $0.liveNumber != 5 })
        #expect(SpeedGunSpell.note(spell.notConfirmed[0]) == "Not confirmed by the full analysis: not counted")
        // Every ball the full analysis kept is in the spell, the rest marked "after recording".
        #expect(spell.counted.count == speeds.deliveryCount && spell.ballCount == speeds.deliveryCount)
        #expect(spell.afterRecording.allSatisfy { $0.liveNumber == nil })
        // The numbers are the full analysis's: same median and fastest as the result screen.
        #expect(spell.median?.sampleSize == speeds.median?.sampleSize)
        #expect(spell.median?.speed == speeds.median.map { SpeedEstimate(kph: $0.kph, lowKph: $0.lowKph, highKph: $0.highKph) })
        #expect(spell.fastest?.ball == speeds.fastest?.index && spell.fastest?.speed.kph == speeds.fastest?.kph)
        #expect(spell.median?.level != .high, "capped confidence and a small sample are never High")
        #expect(spell.checkText.hasPrefix("Checked with the full analysis: 2 of 6 live balls confirmed, 3 updated"))
        #expect(spell.checkText.contains("1 not confirmed (not counted)"))
    }

    @Test func aSimulatedResultChecksNothing() throws {
        let mock = try fixture("session-nets-pace-rhb")
        #expect(SpeedGunSpell.reconciled(live: Self.seeded, post: mock, zones: nil, recordedAt: .now) == nil)
    }

    @Test func aSavedSpellRoundTrips() throws {
        let post = try fixture("session-ondevice-pose-ball")
        var spell = try #require(SpeedGunSpell.reconciled(live: Self.liveRows, skipped: 2, post: post, zones: nil, recordedAt: Date(timeIntervalSince1970: 1_790_000_000),
                                                          bowlerName: "Jas", ballType: .tennis))
        spell.savedAt = Date(timeIntervalSince1970: 1_790_000_100)
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        #expect(try d.decode(SpeedGunSpell.self, from: e.encode(spell)) == spell)
    }
}
