import Foundation
import Testing
import CRContract
@testable import CRScoring

/// A finished two-innings match exercising every event kind, extras, wickets and shots.
private func richMatch(overs: Int = 2, withShots: Bool = true) throws -> Match {
    var m = makeMatch(overs: overs, players: 5)
    func shot(_ a: Int, _ d: ShotDistance, _ t: StrokeType?) -> ShotPlacement? { withShots ? ShotPlacement(angleDeg: a, distance: d, type: t) : nil }
    try m.play(.toss(winner: titans, decision: .bowl),
               .startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
    try m.balls(BallEvent(batRuns: 4, isBoundary: true, shot: shot(58, .boundary, .drive)),
                BallEvent(batRuns: 1, shot: shot(-100, .inner, nil)),
                .wide(1), .noBall(bat: 6, boundary: true), .byes(2), .legByes(1),
                BallEvent(batRuns: 0, wicket: Wicket(kind: .caught, batter: "a2", fielder: "b3"), shot: shot(180, .inner, .edge)))
    try m.play(.newBatter("a3"), .swapStrike)
    try m.balls(.dot)
    try m.play(.newBowler("b2"))
    try m.balls(BallEvent(batRuns: 2, shot: shot(-179, .outer, .sweep)))
    try m.play(.retiredHurt("a1"), .newBatter("a4"), .endInnings,
               .startInnings(batting: titans, striker: "b1", nonStriker: "b2", bowler: "a5"))
    try m.balls(.out(.runOut, "b2", fielder: "a1"))
    try m.play(.newBatter("b3"))
    try m.balls(.out(.stumped, "b1", fielder: "a4"))
    return m
}

private func sameMatch(_ a: Match, _ b: Match) throws {
    #expect(a.config == b.config)
    #expect(a.teams == b.teams)
    #expect(a.players == b.players)
    #expect(a.events == b.events)
    #expect(try a.state() == b.state())
}

@Suite("Share codes")
struct SharePayloadTests {
    private let team = ScoringTeam(id: "t_home", name: "Riverside CC", shortName: "RIV", colorHex: "#F97316", playerIDs: ["p1", "p2", "p3"])
    private let players = [
        ScoringPlayer(id: "p1", name: "Asha", role: .batter, battingHand: .left),
        ScoringPlayer(id: "p2", name: "Ben", bowlingStyle: .spin),
        ScoringPlayer(id: "p3", name: "Chen", role: .wicketKeeper),
        ScoringPlayer(id: "p9", name: "Not in the team"),
    ]

    // MARK: Round trips

    @Test func teamRoundTrips() throws {
        let share = TeamShare(team: team, players: players)
        #expect(share.players.map(\.id) == ["p1", "p2", "p3"], "only the team's players, in batting order")
        let code = try ShareCode.encode(.team(share))
        #expect(code.hasPrefix("crickroutes://import?v=1&k=team&d="))
        guard case let .team(back) = try ShareCode.decode(code) else { Issue.record("wrong kind"); return }
        #expect(back == share)
    }

    @Test func matchSnapshotRoundTripsEveryEventKind() throws {
        let m = try richMatch()
        let code = try ShareCode.encode(.match(m))
        guard case let .match(back) = try ShareCode.decode(code) else { Issue.record("wrong kind"); return }
        try sameMatch(back, m)
        #expect(back.placedShots() == m.placedShots())
    }

    @Test func handoverRoundTripsWithItsInfo() throws {
        var m = try richMatch()
        m.config.ownerAccountID = "acc_1"
        m.config.scorerAccountIDs = ["acc_1"]
        let info = HandoverInfo(fromAccountID: "acc_1", issuedAt: Date(timeIntervalSince1970: 1_790_676_000))
        let code = try ShareCode.encode(.handover(m, info))
        guard case let .handover(back, backInfo) = try ShareCode.decode(code) else { Issue.record("wrong kind"); return }
        try sameMatch(back, m)
        #expect(backInfo == info)
        #expect(HandoverInfo(fromAccountID: nil).fromAccountID == nil)
    }

    @Test func surroundingWhitespaceIsIgnored() throws {
        let code = try ShareCode.encode(.team(TeamShare(team: team, players: players)))
        guard case .team = try ShareCode.decode("\n  \(code)\n") else { Issue.record("wrong kind"); return }
    }

    @Test func aFullT20FitsInOneQRCode() throws {
        // 20 overs a side, 11 players, a placement on every scoring shot.
        let a = (1...11).map { PlayerID("p_1790000000_a\($0)") }
        let b = (1...11).map { PlayerID("p_1790000000_b\($0)") }
        let config = MatchConfig(id: "m_1790000000_beef", teamA: "t_1790000000_aa", teamB: "t_1790000000_bb", oversPerInnings: 20,
                                 playersPerSide: 11, maxOversPerBowler: 4, date: Date(timeIntervalSince1970: 1_790_000_000), venue: "Riverside Oval")
        var m = Match(config: config,
                      teams: [ScoringTeam(id: config.teamA, name: "Riverside Cricket Club", shortName: "RCC", colorHex: "#F97316", playerIDs: a),
                              ScoringTeam(id: config.teamB, name: "Hillside Titans", shortName: "HT", colorHex: "#38BDF8", playerIDs: b)],
                      players: zip(a + b, ["Asha Kumar", "Ben Walker", "Chen Li", "Dev Patel", "Eli Brown", "Farah Khan", "Gus Hart",
                                           "Hana Ito", "Ivan Petrov", "Jai Singh", "Kofi Mensah", "Leo Grant", "Mira Shah", "Nate Cole",
                                           "Omar Aziz", "Priya Nair", "Quinn Ross", "Ravi Das", "Sam Lee", "Tara Bell", "Uma Rao", "Vik Sen"])
                        .map { ScoringPlayer(id: $0, name: $1, role: .allRounder, battingHand: .right, bowlingStyle: .pace) })
        let runs = [1, 0, 2, 4, 1, 0, 6, 1, 3, 0, 1, 2]
        try m.play(.startInnings(batting: config.teamA, striker: a[0], nonStriker: a[1], bowler: b[10]))
        var n = 0
        for innings in 0..<2 {
            while let inn = m.s.currentInnings, !inn.isComplete {
                switch m.s.prompt {
                case .newBowler: try m.play(.newBowler(m.s.eligibleBowlers.last!))
                case .newBatter: try m.play(.newBatter(m.s.yetToBat[0]))
                default:
                    let r = runs[n % runs.count]
                    n += 1
                    let shot = r == 0 ? nil : ShotPlacement(angleDeg: (n * 37) % 360 - 179, distance: r >= 4 ? .boundary : .outer,
                                                            type: StrokeType.allCases[n % StrokeType.allCases.count])
                    try m.balls(BallEvent(batRuns: r, isBoundary: r >= 4, shot: shot))
                }
            }
            if innings == 0 { try m.play(.startInnings(batting: config.teamB, striker: b[0], nonStriker: b[1], bowler: a[10])) }
        }
        #expect(m.events.count > 240)
        let code = try ShareCode.encode(.handover(m, HandoverInfo(fromAccountID: "acc_1")))
        #expect(code.utf8.count <= ShareCode.qrCapacity, "\(code.utf8.count) characters")
        guard case let .handover(back, _) = try ShareCode.decode(code) else { Issue.record("wrong kind"); return }
        try sameMatch(back, m)
    }

    // MARK: Failures

    @Test func badChecksumIsRejected() throws {
        let code = try ShareCode.encode(.team(TeamShare(team: team, players: players)))
        let flipped = String(code.dropLast()) + (code.last == "0" ? "1" : "0")
        #expect(throws: ShareCodeError.checksumMismatch) { try ShareCode.decode(flipped) }
        // A damaged data field fails the checksum too.
        let damaged = code.replacingOccurrences(of: "&d=", with: "&d=A")
        #expect(throws: ShareCodeError.checksumMismatch) { try ShareCode.decode(damaged) }
    }

    @Test func otherVersionsAreRejected() throws {
        let code = try ShareCode.encode(.team(TeamShare(team: team, players: players)))
        let v2 = code.replacingOccurrences(of: "v=1&", with: "v=2&")
        #expect(throws: ShareCodeError.unsupportedVersion(2)) { try ShareCode.decode(v2) }
        #expect(throws: ShareCodeError.malformed) { try ShareCode.decode(code.replacingOccurrences(of: "v=1&", with: "v=x&")) }
    }

    @Test func tooLargePayloadsAreRejected() throws {
        let many = (0..<400).map { ScoringPlayer(id: PlayerID("player_\($0)_\(UUID().uuidString)"), name: "Player \(UUID().uuidString)") }
        let big = TeamShare(team: ScoringTeam(id: "t", name: "Big", shortName: "BIG", colorHex: "#000000", playerIDs: many.map(\.id)), players: many)
        #expect {
            try ShareCode.encode(.team(big))
        } throws: { error in
            guard case let .tooLarge(length, limit)? = error as? ShareCodeError else { return false }
            return length > limit && limit == ShareCode.qrCapacity
        }
        // Without a limit (a link shared as text) it encodes and decodes.
        let code = try ShareCode.encode(.team(big), maxLength: nil)
        guard case let .team(back) = try ShareCode.decode(code) else { Issue.record("wrong kind"); return }
        #expect(back.players.count == 400)
        // An absurdly long paste is refused before decompressing.
        let huge = ShareCode.prefix + String(repeating: "x", count: ShareCode.maxPasteLength)
        #expect(throws: ShareCodeError.tooLarge(length: huge.utf8.count, limit: ShareCode.maxPasteLength)) { try ShareCode.decode(huge) }
    }

    @Test func foreignAndBrokenCodesAreRejected() throws {
        #expect(throws: ShareCodeError.notACrickRoutesCode) { try ShareCode.decode("https://example.com") }
        #expect(throws: ShareCodeError.notACrickRoutesCode) { try ShareCode.decode("") }
        #expect(throws: ShareCodeError.malformed) { try ShareCode.decode("crickroutes://import?v=1&k=team") }
        #expect(throws: ShareCodeError.malformed) { try ShareCode.decode("crickroutes://import?garbage") }
        // Right checksum, but not zlib data.
        let d = "bm90IHpsaWI"
        let c = ShareCode.checksum(version: 1, kind: "team", data: d)
        #expect(throws: ShareCodeError.malformed) { try ShareCode.decode("crickroutes://import?v=1&k=team&d=\(d)&c=\(c)") }
        let k = ShareCode.checksum(version: 1, kind: "poster", data: d)
        #expect(throws: ShareCodeError.unknownKind("poster")) { try ShareCode.decode("crickroutes://import?v=1&k=poster&d=\(d)&c=\(k)") }
    }

    @Test func crcMatchesTheStandardCheckValue() {
        #expect(ShareCode.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
    }

    // MARK: Privacy

    @Test func teamPayloadsCarryOnlyNamesAndRoles() throws {
        let data = try JSONEncoder().encode(TeamShare(team: team, players: players))
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        #expect(Set(object.keys) == ["team", "players"])
        let keys = (object["players"] as! [[String: Any]]).reduce(into: Set<String>()) { $0.formUnion($1.keys) }
        #expect(keys.isSubset(of: ["id", "name", "role", "battingHand", "bowlingStyle"]))
    }

    // MARK: Importing a team

    @Test func importAsANewTeamAddsEveryone() {
        let share = TeamShare(team: team, players: players)
        let plan = share.plan(.newTeam, roster: [], teams: [], newTeamID: { "t_new" })
        #expect(plan.team.id == "t_home")
        #expect(plan.team.playerIDs == ["p1", "p2", "p3"])
        #expect(plan.newPlayers.map(\.name) == ["Asha", "Ben", "Chen"])
        #expect(plan.matched.isEmpty)
    }

    @Test func importingTheSameTeamAgainReusesPlayersAndGetsANewTeamID() {
        let share = TeamShare(team: team, players: players)
        let plan = share.plan(.newTeam, roster: Array(players.prefix(3)), teams: [team], newTeamID: { "t_new" })
        #expect(plan.team.id == "t_new")
        #expect(plan.newPlayers.isEmpty)
        #expect(plan.matched == ["p1": "p1", "p2": "p2", "p3": "p3"])
    }

    @Test func mergeMatchesByNameWithinTheTeamAndAppendsTheRest() {
        let mine = [ScoringPlayer(id: "m1", name: "asha "), ScoringPlayer(id: "m2", name: "Zed"), ScoringPlayer(id: "m3", name: "Ben")]
        let myTeam = ScoringTeam(id: "t_mine", name: "Mine", shortName: "MIN", colorHex: "#FFFFFF", playerIDs: ["m1", "m2"])
        let plan = TeamShare(team: team, players: players).plan(.merge(into: "t_mine"), roster: mine, teams: [myTeam], newTeamID: { "unused" })
        #expect(plan.team.id == "t_mine")
        #expect(plan.team.name == "Mine")
        // Asha matched by name in the team; Ben isn't in the team, so he's a new player.
        #expect(plan.matched == ["p1": "m1"])
        #expect(plan.newPlayers.map(\.id) == ["p2", "p3"])
        #expect(plan.team.playerIDs == ["m1", "m2", "p2", "p3"])
    }
}
