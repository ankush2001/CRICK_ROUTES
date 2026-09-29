import Testing
@testable import CRContract
@testable import CRDomain

@Suite("Zones")
struct ZoneTests {
    @Test(arguments: [
        (1.0, LengthZone.yorker), (2.0, .full), (3.99, .full), (4.0, .good), (6.9, .good),
        (7.0, .backOfLength), (9.0, .short), (15.0, .short), (-0.5, .yorker),
    ])
    func paceLengthBands(y: Double, expected: LengthZone) throws {
        #expect(try defaultClassifier().pace.lengthZone(for: PitchPoint(x: 0, y: y)) == expected)
    }

    @Test(arguments: [
        (-0.4, LineZone.downLeg), (-0.2, .legStump), (-0.05, .middle), (0.0, .middle),
        (0.05, .offStump), (0.2, .outsideOff), (0.49, .outsideOff), (0.5, .wideOutsideOff),
    ])
    func lineBands(x: Double, expected: LineZone) throws {
        #expect(try defaultClassifier().pace.lineZone(for: PitchPoint(x: x, y: 5)) == expected)
    }

    @Test func spinUsesShorterLengths() throws {
        let c = try defaultClassifier()
        let p = PitchPoint(x: 0, y: 6.0)
        #expect(c.config(for: .pace).lengthZone(for: p) == .good)
        #expect(c.config(for: .spin).lengthZone(for: p) == .backOfLength)
        #expect(c.config(for: .machine).id == c.pace.id)
        #expect(c.config(for: nil).id == c.pace.id)
    }

    @Test func deliveryWithoutPitchHasNoZones() throws {
        let r = try fixture("session-broadcast-partial")
        let c = try defaultClassifier()
        #expect(r.deliveries.allSatisfy { c.zones(of: $0, bowler: r.bowler(for: $0)) == nil })
    }

    @Test func everyPitchedFixtureBallGetsAZone() throws {
        let r = try fixture("session-nets-mixed-rhb")
        let c = try defaultClassifier()
        #expect(r.deliveries.allSatisfy { c.zones(of: $0, bowler: r.bowler(for: $0)) != nil })
    }
}

@Suite("Handedness & geometry")
struct GeometryTests {
    let outsideOff = PitchPoint(x: 0.3, y: 5)

    @Test func rightHanderOffSideIsScreenLeftFromBowler() {
        #expect(PitchGeometry.screenX(outsideOff, hand: .right, viewpoint: .fromBowler) < 0)
    }

    @Test func leftHanderMirrors() {
        let r = PitchGeometry.screenX(outsideOff, hand: .right, viewpoint: .fromBowler)
        let l = PitchGeometry.screenX(outsideOff, hand: .left, viewpoint: .fromBowler)
        #expect(l == -r)
    }

    @Test func viewpointFlips() {
        let bowler = PitchGeometry.screenX(outsideOff, hand: .right, viewpoint: .fromBowler)
        let batter = PitchGeometry.screenX(outsideOff, hand: .right, viewpoint: .fromBatter)
        #expect(batter == -bowler)
    }

    @Test func coverDriveGoesRightForRHBFromBehindBatter() {
        #expect(PitchGeometry.wagonWheelScreenDegrees(55, hand: .right) > 0)
        #expect(PitchGeometry.wagonWheelScreenDegrees(55, hand: .left) < 0)
    }

    @Test func leftHandedFixtureStillClassifiesInBatterFrame() throws {
        // Batter-frame x means an LHB ball outside off is still +x → same zone logic.
        let r = try fixture("session-machine-lhb")
        let c = try defaultClassifier()
        let offSide = r.deliveries.filter { ($0.ball?.pitch?.value.x ?? 0) > 0.2 }
        #expect(!offSide.isEmpty)
        #expect(offSide.allSatisfy {
            let z = c.zones(of: $0, bowler: r.bowler(for: $0))?.line
            return z == .outsideOff || z == .wideOutsideOff
        })
    }
}
