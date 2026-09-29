import Foundation
import Testing
@testable import CRScoring

/// A 1-over first innings with its own match id: Strikers bat, b1 bowls.
private func innings(_ id: String, _ balls: BallEvent...) throws -> Match {
    var m = makeMatch(overs: 1)
    m.config.id = id
    try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
    for b in balls { try m.record(.ball(b)) }
    return m
}

@Suite("Stats cache")
struct StatsCacheTests {
    private func matches() throws -> [Match] {
        [
            try innings("m1", .four, .runs(2), .out(.bowled, "a1")),
            try innings("m2", .six, .four, .dot, .dot, .dot),       // one ball left in the over
            try innings("m3", .out(.caught, "a1", fielder: "b2")),
        ]
    }

    @Test func matchesCareerStatsExactly() throws {
        let ms = try matches()
        let players = makeMatch().players
        var cache = StatsCache()
        for p in players {
            #expect(cache.batting(p.id, in: ms) == CareerStats.batting(p.id, in: ms))
            #expect(cache.bowling(p.id, in: ms) == CareerStats.bowling(p.id, in: ms))
        }
        for metric in LeaderboardMetric.allCases {
            let cached = cache.leaderboard(metric, players: players, matches: ms, limit: 5)
            let direct = CareerStats.leaderboard(metric, players: players, matches: ms, limit: 5)
            #expect(cached.map(\.0) == direct.map(\.0) && cached.map(\.1) == direct.map(\.1), "\(metric)")
        }
    }

    @Test func replaysEachMatchOnceAcrossQueries() throws {
        let ms = try matches()
        var cache = StatsCache()
        for _ in 0..<10 {
            _ = cache.batting("a1", in: ms)
            _ = cache.leaderboard(.runs, players: makeMatch().players, matches: ms, limit: 5)
            for m in ms { _ = cache.state(of: m) }
        }
        #expect(cache.replays == 3)
    }

    @Test func invalidatingAMatchReplaysOnlyThatMatch() throws {
        var ms = try matches()
        var cache = StatsCache()
        #expect(cache.batting("a1", in: ms).runs == 16)
        // The user scores another ball in m2 and the store saves it.
        try ms[1].record(.ball(.four))
        cache.invalidate(matchID: "m2")
        #expect(cache.batting("a1", in: ms).runs == 20)
        #expect(cache.state(of: ms[1])?.innings[0].runs == 14)
        #expect(cache.replays == 4)
    }

    @Test func aChangedMatchSetRebuildsCareersEvenWithoutInvalidation() throws {
        let ms = try matches()
        var cache = StatsCache()
        #expect(cache.batting("a1", in: ms).innings == 3)
        #expect(cache.batting("a1", in: Array(ms.dropLast())).innings == 2)   // a match was deleted
        #expect(cache.replays == 3)                                            // states are still reused
    }

    @Test func staleStateIsServedUntilInvalidated() throws {
        var m = try innings("m1", .four)
        var cache = StatsCache()
        #expect(cache.state(of: m)?.innings[0].runs == 4)
        try m.record(.ball(.six))
        #expect(cache.state(of: m)?.innings[0].runs == 4)                      // why the store must invalidate on save
        cache.invalidate(matchID: "m1")
        #expect(cache.state(of: m)?.innings[0].runs == 10)
        cache.invalidateAll()
        _ = cache.state(of: m)
        #expect(cache.replays == 3)
    }

    @Test func unreplayableMatchesAreRememberedAndSkipped() throws {
        var bad = try innings("bad", .four)
        let json = try JSONEncoder().encode(bad)
        var object = try JSONSerialization.jsonObject(with: json) as! [String: Any]
        object["events"] = [["type": "ball"]]
        bad = try JSONDecoder().decode(Match.self, from: JSONSerialization.data(withJSONObject: object))
        var cache = StatsCache()
        #expect(cache.state(of: bad) == nil)
        #expect(cache.state(of: bad) == nil)
        #expect(cache.replays == 1)
        #expect(cache.batting("a1", in: [bad, try innings("ok", .four)]).runs == 4)
    }

    @Test func cachedLeaderboardsAreMuchCheaperThanReplaying() throws {
        // 20 two-over matches, 5 boards each asked 10 times (ten renders of the Leaderboards view).
        var ms: [Match] = []
        for i in 0..<20 {
            var m = makeMatch(overs: 2)
            m.config.id = "p\(i)"
            try m.play(.startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
            try m.balls(.four, .runs(1), .dot, .six, .runs(2), .dot)
            ms.append(m)
        }
        let players = makeMatch().players
        let clock = ContinuousClock()
        let direct = clock.measure {
            for _ in 0..<10 { for metric in LeaderboardMetric.allCases { _ = CareerStats.leaderboard(metric, players: players, matches: ms, limit: 5) } }
        }
        var cache = StatsCache()
        let cached = clock.measure {
            for _ in 0..<10 { for metric in LeaderboardMetric.allCases { _ = cache.leaderboard(metric, players: players, matches: ms, limit: 5) } }
        }
        print("Leaderboards x50: direct \(direct), cached \(cached)")
        #expect(cache.replays == 20)                                           // vs 1,000 replays directly
    }
}
