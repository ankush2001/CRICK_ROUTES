import Foundation
import Testing
@testable import CRScoring

/// Plays a full 50-over, 11-a-side match by answering every prompt, using a fixed cycle of
/// outcomes (dots, singles, boundaries, extras and a wicket every 37 deliveries).
func fiftyOverMatch() throws -> Match {
    var m = makeMatch(overs: 50, players: 11, maxOversPerBowler: 10)
    let cycle: [BallEvent] = [.dot, .runs(1), .four, .dot, .runs(2), .wide(), .runs(1), .six, .dot, .legByes(1),
                              .runs(3), .dot, .noBall(bat: 1), .runs(1), .byes(2), .dot, .runs(1), .dot]
    var n = 0
    try m.record(.toss(winner: strikers, decision: .bat))
    while true {
        let state = try m.state()
        switch state.prompt {
        case .matchOver:
            return m
        case .toss:
            preconditionFailure("toss already recorded")
        case .openers:
            let first = state.innings.isEmpty
            let batting = first ? strikers : titans
            let side = first ? ("a", "b") : ("b", "a")
            try m.record(.startInnings(batting: batting, striker: PlayerID("\(side.0)1"), nonStriker: PlayerID("\(side.0)2"),
                                       bowler: PlayerID("\(side.1)1")))
        case .newBatter:
            try m.record(.newBatter(state.yetToBat[0]))
        case .newBowler:
            // Five bowlers in rotation: never consecutive, 10 overs each.
            let overs = state.innings.last!.overs.count
            let prefix = state.innings.count == 1 ? "b" : "a"
            try m.record(.newBowler(PlayerID("\(prefix)\(overs % 5 + 1)")))
        case nil:
            n += 1
            if n % 37 == 0, let striker = state.striker {
                try m.record(.ball(.out(.bowled, striker)))
            } else {
                try m.record(.ball(cycle[n % cycle.count]))
            }
        }
    }
}

@Suite("Replay performance")
struct PerformanceTests {
    @Test func fiftyOverMatchReplaysFiftyTimesQuickly() throws {
        let match = try fiftyOverMatch()
        let state = try match.state()
        #expect(match.events.count > 600)
        #expect(state.innings.count == 2 && state.result != nil)
        #expect(state.innings[0].legalBalls == 300 && state.innings[0].wickets == 9)

        let clock = ContinuousClock()
        let elapsed = try clock.measure {
            for _ in 0..<50 { _ = try match.state() }
        }
        // ~40k events in all; about 0.15 s in a debug build on an M-series Mac.
        #expect(elapsed < .seconds(3), "50 replays of \(match.events.count) events took \(elapsed)")
    }
}
