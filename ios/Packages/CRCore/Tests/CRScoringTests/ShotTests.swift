import Foundation
import Testing
import CRContract
@testable import CRScoring

private func json<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

private func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(text.utf8))
}

@Suite("Shot placement")
struct ShotTests {
    // MARK: Contract

    @Test func ballWithoutShotEncodesExactlyAsBefore() throws {
        #expect(try json(MatchEvent.ball(.four))
            == #"{"batRuns":4,"extra":null,"extraRuns":0,"isBoundary":true,"type":"ball","wicket":null}"#)
    }

    @Test func ballWithShotEncodesFlatWithANestedShot() throws {
        var ball = BallEvent.four
        ball.shot = ShotPlacement(angleDeg: 58, distance: .boundary, type: .drive)
        #expect(try json(MatchEvent.ball(ball))
            == #"{"batRuns":4,"extra":null,"extraRuns":0,"isBoundary":true,"shot":{"angleDeg":58,"distance":"boundary","type":"drive"},"type":"ball","wicket":null}"#)
    }

    @Test(arguments: [
        ShotPlacement(angleDeg: 0, distance: .inner, type: .defence),
        ShotPlacement(angleDeg: -100, distance: .outer, type: .pull),
        ShotPlacement(angleDeg: 180, distance: .boundary, type: .edge),
        ShotPlacement(angleDeg: 140, distance: .outer, type: nil),
        ShotPlacement(angleDeg: -30, distance: .boundary, type: .reverseSweep),
    ])
    func shotRoundTrips(_ shot: ShotPlacement) throws {
        let event = MatchEvent.ball(BallEvent(batRuns: 2, shot: shot))
        #expect(try JSONDecoder().decode(MatchEvent.self, from: JSONEncoder().encode(event)) == event)
    }

    @Test func legacyBallsDecodeWithoutAShot() throws {
        let e = try decode(MatchEvent.self, #"{"type":"ball","batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null}"#)
        guard case let .ball(ball) = e else { Issue.record("not a ball"); return }
        #expect(ball.shot == nil)
        #expect(try decode(MatchEvent.self, #"{"type":"ball","shot":null}"#) == .ball(.dot))
    }

    @Test func shotTypeIsOptionalAndUnknownTypesReadAsOther() throws {
        #expect(try decode(ShotPlacement.self, #"{"angleDeg":10,"distance":"inner"}"#) == ShotPlacement(angleDeg: 10, distance: .inner))
        #expect(try decode(ShotPlacement.self, #"{"angleDeg":10,"distance":"inner","type":"scoop"}"#).type == .other)
        #expect(try decode(ShotPlacement.self, #"{"angleDeg":-45.6,"distance":"outer","type":null}"#).angleDeg == -46)
        #expect(throws: DecodingError.self) { try decode(ShotPlacement.self, #"{"angleDeg":10,"distance":"deep"}"#) }
        #expect(throws: DecodingError.self) { try decode(ShotPlacement.self, #"{"distance":"inner"}"#) }
    }

    @Test func anglesWrapIntoMinus179Through180() {
        #expect(ShotPlacement.normalize(0) == 0)
        #expect(ShotPlacement.normalize(180) == 180)
        #expect(ShotPlacement.normalize(-180) == 180)
        #expect(ShotPlacement.normalize(190) == -170)
        #expect(ShotPlacement.normalize(-190) == 170)
        #expect(ShotPlacement.normalize(720 + 45) == 45)
        #expect(ShotPlacement(angle: 359.6, distance: .inner).angleDeg == 0)
    }

    // MARK: Left-handers

    @Test func leftHandersAreMirroredOnTheDrawingOnly() {
        let cover = ShotPlacement(angleDeg: 58, distance: .outer)
        #expect(cover.viewAngle(for: .right) == 58)
        #expect(cover.viewAngle(for: nil) == 58)
        #expect(cover.viewAngle(for: .unknown) == 58)
        #expect(cover.viewAngle(for: .left) == -58)
        // Same region either way: the batter frame doesn't change.
        #expect(cover.region == .cover)
    }

    @Test(arguments: [-179.0, -90, -12.5, 0, 33, 90, 180])
    func mirroringIsItsOwnInverse(_ angle: Double) {
        for hand in [BattingHand.left, .right, nil] {
            let view = ShotPlacement.viewAngle(batterAngle: angle, hand: hand)
            #expect(ShotPlacement.batterAngle(viewAngle: view, hand: hand) == angle)
        }
    }

    @Test func aLeftHandersTapOnTheRightIsTheLegSide() {
        // Tapping 60° to the right of straight on a left-hander's (mirrored) field.
        let batter = ShotPlacement.batterAngle(viewAngle: 60, hand: .left)
        #expect(ShotPlacement(angle: batter, distance: .outer).region == .midWicket)
        #expect(ShotPlacement(angle: ShotPlacement.batterAngle(viewAngle: 60, hand: .right), distance: .outer).region == .cover)
    }

    // MARK: Regions

    @Test func everyAngleHasExactlyOneRegion() {
        for a in -179...180 {
            let r = ShotRegion(angleDeg: a)
            let containing = ShotRegion.allCases.filter { $0.range.lowerBound <= Double(a) && Double(a) < $0.range.upperBound }
            #expect(containing.count <= 1, "\(a)°")
            if a != 180 { #expect(containing == [r], "\(a)°") }
        }
        #expect(ShotRegion(angleDeg: 180) == .thirdMan)
        #expect(ShotRegion(angleDeg: -179) == .fineLeg)
    }

    @Test func regionCentresClassifyBackToTheirRegion() {
        for r in ShotRegion.allCases {
            #expect(ShotRegion(angleDeg: r.centreAngle) == r)
            #expect(ShotPlacement(angleDeg: r.centreAngle, distance: .outer).isOffSide == r.isOffSide)
        }
    }

    @Test func defaultShotsFollowTheRegion() {
        #expect(ShotRegion.cover.defaultShot == .drive)
        #expect(ShotRegion.point.defaultShot == .cut)
        #expect(ShotRegion.squareLeg.defaultShot == .pull)
        #expect(ShotRegion.fineLeg.defaultShot == .glance)
    }

    // MARK: In a match

    @Test func setShotAnnotatesWithoutChangingTheScore() throws {
        var m = try startedMatch()
        try m.balls(.four, .runs(1), .wide(0))
        let before = m.s
        let placed = m.setShot(ShotPlacement(angleDeg: 58, distance: .boundary, type: .drive), forEventAt: 2)
        #expect(placed)
        // Only the stored ball changes: every number on the scorecard is the same.
        #expect(m.inn.runs == before.innings[0].runs && m.inn.legalBalls == before.innings[0].legalBalls)
        #expect(m.inn.batting == before.innings[0].batting && m.inn.bowling == before.innings[0].bowling)
        #expect(m.inn.extras == before.innings[0].extras && m.s.striker == before.striker)
        guard case let .ball(ball) = m.events[2] else { Issue.record("not a ball"); return }
        #expect(ball.shot?.region == .cover)
        let anywhere = ShotPlacement(angleDeg: 0, distance: .inner)
        let onWide = m.setShot(anywhere, forEventAt: 4), onToss = m.setShot(anywhere, forEventAt: 0), outOfRange = m.setShot(anywhere, forEventAt: 99)
        #expect(!onWide, "a wide can't be placed")
        #expect(!onToss, "the toss isn't a ball")
        #expect(!outOfRange)
        let cleared = m.setShot(nil, forEventAt: 2)
        #expect(cleared)
        #expect(m.placedShots().isEmpty)
    }

    @Test func placedShotsKnowWhoFacedThem() throws {
        var m = try startedMatch()
        try m.balls(BallEvent(batRuns: 1, shot: ShotPlacement(angleDeg: -100, distance: .inner, type: .pull)),
                    BallEvent(batRuns: 4, isBoundary: true, shot: ShotPlacement(angleDeg: 58, distance: .boundary, type: .drive)),
                    .dot)
        let shots = m.placedShots()
        #expect(shots.map(\.batter) == ["a1", "a2"])
        #expect(shots.map(\.bowler) == ["b1", "b1"])
        #expect(shots.map(\.runs) == [1, 4])
        #expect(shots.allSatisfy { $0.innings == 0 && $0.matchID == "m1" })
    }

    @Test func matchesWithShotsRoundTrip() throws {
        var m = try startedMatch()
        try m.balls(BallEvent(batRuns: 6, isBoundary: true, shot: ShotPlacement(angleDeg: -28, distance: .boundary, type: .loft)))
        let back = try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(m))
        #expect(back.events == m.events)
        #expect(back.placedShots() == m.placedShots())
    }

    @Test func zonesSumRunsPerRegion() {
        func shot(_ angle: Int, _ runs: Int, boundary: Bool = false) -> PlacedShot {
            PlacedShot(matchID: "m", innings: 0, batter: "a1", bowler: nil, runs: runs, isBoundary: boundary,
                       shot: ShotPlacement(angleDeg: angle, distance: boundary ? .boundary : .outer))
        }
        let zones = ShotZones([shot(58, 4, boundary: true), shot(60, 1), shot(-100, 6, boundary: true), shot(0, 0)])
        #expect(zones.totalShots == 4 && zones.totalRuns == 11)
        #expect(zones.zones.count == ShotRegion.allCases.count)
        #expect(zones.ranked.map(\.region) == [.squareLeg, .cover])
        let cover = zones.zones.first { $0.region == .cover }!
        #expect(cover.shots == 2 && cover.runs == 5 && cover.fours == 1 && cover.sixes == 0)
        #expect(abs(zones.offSideShare! - 5.0 / 11.0) < 1e-9)
        #expect(ShotZones([]).offSideShare == nil)
    }
}

@Suite("Match roles")
struct RolesTests {
    private func config(owner: String? = nil, scorers: [String]? = nil) -> MatchConfig {
        MatchConfig(id: "m", teamA: "t1", teamB: "t2", oversPerInnings: 5, playersPerSide: 6,
                    date: Date(timeIntervalSince1970: 1_790_676_000), ownerAccountID: owner, scorerAccountIDs: scorers)
    }

    @Test func legacyConfigsDecodeWithoutRolesAndEncodeWithoutTheKeys() throws {
        let c = try decode(MatchConfig.self, #"""
            {"id":"m","teamA":"t1","teamB":"t2","oversPerInnings":5,"playersPerSide":6,"date":"2026-09-29T10:00:00Z"}
            """#)
        #expect(c.ownerAccountID == nil && c.scorerAccountIDs == nil)
        let text = try json(c)
        #expect(!text.contains("ownerAccountID") && !text.contains("scorerAccountIDs"))
    }

    @Test func rolesRoundTrip() throws {
        let c = config(owner: "acc_1", scorers: ["acc_1", "acc_2"])
        let text = try json(c)
        #expect(text.contains(#""ownerAccountID":"acc_1""#))
        #expect(text.contains(#""scorerAccountIDs":["acc_1","acc_2"]"#))
        #expect(try decode(MatchConfig.self, text) == c)
    }

    @Test func onlyListedScorersMayScore() {
        #expect(config().canScore(accountID: "anyone"))
        #expect(config().canScore(accountID: nil))
        #expect(config(owner: "acc_1", scorers: []).canScore(accountID: "acc_9"))
        let c = config(owner: "acc_1", scorers: ["acc_2"])
        #expect(c.canScore(accountID: "acc_2"))
        #expect(!c.canScore(accountID: "acc_1"), "the owner handed scoring over")
        #expect(c.canScore(accountID: nil), "no account: nothing to check against in V1")
    }
}
