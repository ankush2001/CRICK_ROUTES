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

@Suite("Scoring JSON")
struct CodableTests {
    @Test func ballUsesTypeDiscriminatorWithFlatFields() throws {
        #expect(try json(MatchEvent.ball(.runs(1)))
            == #"{"batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"type":"ball","wicket":null}"#)
    }

    @Test func wicketBallEncodesFlat() throws {
        let e = MatchEvent.ball(.out(.caught, "p1", fielder: "p9"))
        #expect(try json(e)
            == #"{"batRuns":0,"extra":null,"extraRuns":0,"isBoundary":false,"type":"ball","wicket":{"batter":"p1","fielder":"p9","kind":"caught"}}"#)
    }

    @Test func playerEventsEncodeThePlayerAsAPlainString() throws {
        #expect(try json(MatchEvent.newBowler("p7")) == #"{"player":"p7","type":"newBowler"}"#)
        #expect(try json(MatchEvent.newBatter("p3")) == #"{"player":"p3","type":"newBatter"}"#)
        #expect(try json(MatchEvent.retiredHurt("p3")) == #"{"player":"p3","type":"retiredHurt"}"#)
        #expect(try json(MatchEvent.swapStrike) == #"{"type":"swapStrike"}"#)
        #expect(try json(MatchEvent.endInnings) == #"{"type":"endInnings"}"#)
        #expect(try json(MatchEvent.toss(winner: "t1", decision: .bowl)) == #"{"decision":"bowl","type":"toss","winner":"t1"}"#)
        #expect(try json(MatchEvent.startInnings(batting: "t1", striker: "p1", nonStriker: "p2", bowler: "p7"))
            == #"{"batting":"t1","bowler":"p7","nonStriker":"p2","striker":"p1","type":"startInnings"}"#)
    }

    @Test(arguments: [
        MatchEvent.toss(winner: "t2", decision: .bat),
        .startInnings(batting: "t1", striker: "a", nonStriker: "b", bowler: "c"),
        .ball(.dot), .ball(.four), .ball(.six), .ball(.wide(4)), .ball(.noBall(bat: 6, boundary: true)),
        .ball(.noBall(byes: 2)), .ball(.byes(3)), .ball(.legByes(1)),
        .ball(BallEvent(batRuns: 1, wicket: Wicket(kind: .runOut, batter: "b", fielder: nil))),
        .ball(.out(.stumped, "a", fielder: "k")),
        .newBatter("x"), .newBowler("y"), .retiredHurt("z"), .swapStrike, .endInnings,
    ])
    func everyEventRoundTrips(_ event: MatchEvent) throws {
        let data = try JSONEncoder().encode(event)
        #expect(try JSONDecoder().decode(MatchEvent.self, from: data) == event)
    }

    @Test func ballDecodesWithOmittedDefaults() throws {
        #expect(try decode(MatchEvent.self, #"{"type":"ball"}"#) == .ball(.dot))
        #expect(try decode(MatchEvent.self, #"{"type":"ball","batRuns":4,"isBoundary":true}"#) == .ball(.four))
        #expect(try decode(MatchEvent.self, #"{"type":"ball","extra":"legBye","extraRuns":2}"#) == .ball(.legByes(2)))
        #expect(try decode(MatchEvent.self, #"{"type":"ball","wicket":{"kind":"bowled","batter":"p1"}}"#) == .ball(.out(.bowled, "p1")))
    }

    @Test func unknownEventTypeFailsToDecode() {
        #expect(throws: DecodingError.self) { try decode(MatchEvent.self, #"{"type":"freeHit"}"#) }
        #expect(throws: DecodingError.self) { try decode(MatchEvent.self, #"{"batRuns":1}"#) }
        #expect(throws: DecodingError.self) { try decode(MatchEvent.self, #"{"type":"ball","extra":"penalty"}"#) }
    }

    @Test func idsEncodeAsPlainStrings() throws {
        #expect(try json(PlayerID("p1")) == #""p1""#)
        #expect(try json([TeamID("t1")]) == #"["t1"]"#)
        #expect(try decode(PlayerID.self, #""p9""#) == "p9")
    }

    @Test func configDateIsISO8601AndDefaultsApply() throws {
        let config = try decode(MatchConfig.self, #"""
            {"id":"m","teamA":"t1","teamB":"t2","oversPerInnings":20,"playersPerSide":11,"date":"2026-09-29T10:00:00Z"}
            """#)
        #expect(config.ballsPerOver == 6)
        #expect(config.wideRuns == 1 && config.noBallRuns == 1)
        #expect(config.maxOversPerBowler == nil && config.venue == nil)
        #expect(config.date == Date(timeIntervalSince1970: 1_790_676_000))
        #expect(try json(config).contains(#""date":"2026-09-29T10:00:00Z""#))
        #expect(try decode(MatchConfig.self, #"""
            {"id":"m","teamA":"t1","teamB":"t2","oversPerInnings":5,"playersPerSide":6,"date":"2026-09-29T10:00:00.250Z"}
            """#).date == Date(timeIntervalSince1970: 1_790_676_000.25))
    }

    @Test func playerUsesContractBattingHand() throws {
        let p = ScoringPlayer(id: "p1", name: "Asha", role: .allRounder, battingHand: .left, bowlingStyle: .spin)
        #expect(try json(p) == #"{"battingHand":"LEFT","bowlingStyle":"spin","id":"p1","name":"Asha","role":"allRounder"}"#)
        #expect(try decode(ScoringPlayer.self, #"{"id":"p2","name":"Batter 2"}"#) == ScoringPlayer(id: "p2", name: "Batter 2"))
    }

    @Test func matchRoundTripsWithEvents() throws {
        var m = makeMatch()
        try m.play(.toss(winner: titans, decision: .bowl),
                   .startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"),
                   .ball(.four), .ball(.wide(1)))
        let back = try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(m))
        #expect(back.events == m.events)
        #expect(back.config == m.config)
        #expect(back.teams == m.teams && back.players == m.players)
        #expect(try back.state() == m.state())
    }
}
