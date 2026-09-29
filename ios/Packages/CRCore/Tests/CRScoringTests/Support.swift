import Foundation
@testable import CRScoring

/// Repo-root `contract/` directory, found by walking up from this source file.
let contractDir: URL = {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/scoring").path) {
        let parent = dir.deletingLastPathComponent()
        precondition(parent != dir, "contract/scoring not found above \(#filePath)")
        dir = parent
    }
    return dir.appendingPathComponent("contract")
}()

let strikers: TeamID = "t1"
let titans: TeamID = "t2"

/// Strikers `a1…aN` v Titans `b1…bN`. `a` bats first unless the test says otherwise.
func makeMatch(overs: Int = 2, players: Int = 5, maxOversPerBowler: Int? = nil, ballsPerOver: Int = 6) -> Match {
    let a = (1...players).map { PlayerID("a\($0)") }
    let b = (1...players).map { PlayerID("b\($0)") }
    let config = MatchConfig(id: "m1", teamA: strikers, teamB: titans, oversPerInnings: overs, ballsPerOver: ballsPerOver,
                             playersPerSide: players, maxOversPerBowler: maxOversPerBowler,
                             date: Date(timeIntervalSince1970: 1_790_000_000), venue: "Test Ground")
    return Match(config: config,
                 teams: [ScoringTeam(id: strikers, name: "Strikers", shortName: "STR", colorHex: "#FF5500", playerIDs: a),
                         ScoringTeam(id: titans, name: "Titans", shortName: "TIT", colorHex: "#0055FF", playerIDs: b)],
                 players: (a + b).map { ScoringPlayer(id: $0, name: "Player \($0.rawValue)") })
}

/// A match with Strikers batting, a1 on strike, a2 at the other end, b1 bowling.
func startedMatch(overs: Int = 2, players: Int = 5, maxOversPerBowler: Int? = nil) throws -> Match {
    var m = makeMatch(overs: overs, players: players, maxOversPerBowler: maxOversPerBowler)
    try m.play(.toss(winner: strikers, decision: .bat),
               .startInnings(batting: strikers, striker: "a1", nonStriker: "a2", bowler: "b1"))
    return m
}

extension Match {
    mutating func play(_ events: MatchEvent...) throws {
        for e in events { try record(e) }
    }

    mutating func balls(_ balls: BallEvent...) throws {
        for b in balls { try record(.ball(b)) }
    }

    mutating func dots(_ n: Int) throws {
        for _ in 0..<n { try record(.ball(.dot)) }
    }

    /// Records `event` and returns the `ScoringError` it throws (nil if it was accepted).
    mutating func error(_ event: MatchEvent) -> ScoringError? {
        do { try record(event); return nil } catch let e as ScoringError { return e } catch { return nil }
    }

    var s: MatchState { try! state() }
    var inn: InningsState { s.innings.last! }
}

func approx(_ a: Double?, _ b: Double, tolerance: Double = 0.005) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= tolerance
}
