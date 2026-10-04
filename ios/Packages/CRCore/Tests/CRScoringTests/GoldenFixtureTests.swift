import Foundation
import Testing
@testable import CRScoring

/// Any JSON value, so fixture expectations can be matched structurally (see
/// contract/scoring/README.md, "Matching rules"). The Kotlin suite implements the same rules.
indirect enum JSON: Decodable, Equatable, CustomStringConvertible {
    case null, bool(Bool), number(Double), string(String), array([JSON]), object([String: JSON])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSON].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSON].self)) }
    }

    var description: String {
        switch self {
        case .null: "null"
        case let .bool(b): "\(b)"
        case let .number(n): n == n.rounded() ? "\(Int(n))" : "\(n)"
        case let .string(s): "\"\(s)\""
        case let .array(a): "[\(a.map(\.description).joined(separator: ","))]"
        case let .object(o): "{\(o.keys.sorted().map { "\($0):\(o[$0]!)" }.joined(separator: ","))}"
        }
    }
}

struct FixtureStep: Decodable {
    var op: String
    var event: MatchEvent?
    var expectError: String?
}

struct Fixture: Decodable {
    var description: String
    var match: Match
    var then: [FixtureStep]?
    var expected: JSON
}

private let fixturesDir = contractDir.appendingPathComponent("scoring/fixtures")

private func fixtureNames() -> [String] {
    let files = (try? FileManager.default.contentsOfDirectory(atPath: fixturesDir.path)) ?? []
    return files.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.sorted()
}

private func load(_ name: String) throws -> (Fixture, Data) {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("\(name).json"))
    return (try JSONDecoder().decode(Fixture.self, from: data), data)
}

// MARK: Projection of the engine's state into the fixture vocabulary

private func id(_ p: PlayerID?) -> JSON { p.map { .string($0.rawValue) } ?? .null }
private func num(_ n: Int) -> JSON { .number(Double(n)) }
private func num(_ n: Int?) -> JSON { n.map { .number(Double($0)) } ?? .null }
private func num(_ d: Double?) -> JSON { d.map { .number($0) } ?? .null }

func project(_ s: MatchState, teams: [ScoringTeam]) -> JSON {
    .object([
        "prompt": s.prompt.map { .string($0.rawValue) } ?? .null,
        "result": s.result.map { .string($0.text(teams: teams)) } ?? .null,
        "striker": id(s.striker), "nonStriker": id(s.nonStriker), "bowler": id(s.bowler),
        "yetToBat": .array(s.yetToBat.map { id($0) }),
        "eligibleBowlers": .array(s.eligibleBowlers.map { id($0) }),
        "isFreeHit": .bool(s.isFreeHit), "lastManStanding": .bool(s.lastManStanding),
        "innings": .array(s.innings.map(project)),
    ])
}

private func project(_ i: InningsState) -> JSON {
    .object([
        "battingTeam": .string(i.battingTeam.rawValue), "bowlingTeam": .string(i.bowlingTeam.rawValue),
        "runs": num(i.runs), "wickets": num(i.wickets), "legalBalls": num(i.legalBalls),
        "oversText": .string(i.oversText), "isComplete": .bool(i.isComplete), "target": num(i.target),
        "runRate": num(i.runRate), "requiredRunRate": num(i.requiredRunRate), "runsNeeded": num(i.runsNeeded),
        "extras": .object(["wides": num(i.extras.wides), "noBalls": num(i.extras.noBalls), "byes": num(i.extras.byes),
                           "legByes": num(i.extras.legByes), "total": num(i.extras.total)]),
        "battingOrder": .array(i.batting.map { id($0.player) }),
        "bowlingOrder": .array(i.bowling.map { id($0.player) }),
        "batting": .array(i.batting.map { b in .object([
            "player": id(b.player), "runs": num(b.runs), "balls": num(b.balls), "fours": num(b.fours), "sixes": num(b.sixes),
            "out": .bool(b.isOut), "dismissal": b.dismissal.map { .string($0.kind.rawValue) } ?? .null,
            "fielder": id(b.dismissal?.fielder), "dismissedBy": id(b.dismissedBy), "retiredHurt": .bool(b.retiredHurt),
            "strikeRate": num(b.strikeRate), "retiredAtCap": .bool(b.retiredAtCap),
        ]) }),
        "bowling": .array(i.bowling.map { b in .object([
            "player": id(b.player), "oversText": .string(b.oversText), "legalBalls": num(b.legalBalls),
            "maidens": num(b.maidens), "runs": num(b.runsConceded), "wickets": num(b.wickets),
            "wides": num(b.wides), "noBalls": num(b.noBalls), "economy": num(b.economy),
        ]) }),
        "fallOfWickets": .array(i.fallOfWickets.map { f in .object([
            "wicketNumber": num(f.wicketNumber), "runs": num(f.runs), "ballsIntoInnings": num(f.ballsIntoInnings),
            "batter": id(f.batter),
        ]) }),
        "overs": .array(i.overs.map { o in .object([
            "number": num(o.number), "bowler": id(o.bowler), "runs": num(o.runs), "wickets": num(o.wickets),
            "isComplete": .bool(o.isComplete), "legalBalls": num(o.legalBalls),
        ]) }),
    ])
}

/// Every key in `expected` must match `actual`: objects are subsets, `batting`/`bowling` rows
/// are matched by `player`, other arrays element by element, numbers within 0.01.
func mismatches(_ expected: JSON, _ actual: JSON, at path: String = "expected") -> [String] {
    switch (expected, actual) {
    case let (.object(e), .object(a)):
        return e.keys.sorted().flatMap { k in
            guard let av = a[k] else { return ["\(path).\(k): not a known key"] }
            return mismatches(e[k]!, av, at: "\(path).\(k)")
        }
    case let (.array(e), .array(a)) where path.hasSuffix(".batting") || path.hasSuffix(".bowling"):
        return e.enumerated().flatMap { n, row -> [String] in
            guard case let .object(o) = row, let player = o["player"] else { return ["\(path)[\(n)]: needs a player"] }
            guard let match = a.first(where: { if case let .object(x) = $0 { x["player"] == player } else { false } }) else {
                return ["\(path)[\(player)]: no such row"]
            }
            return mismatches(row, match, at: "\(path)[\(player)]")
        }
    case let (.array(e), .array(a)):
        guard e.count == a.count else { return ["\(path): expected \(e.count) items, got \(a.count): \(actual)"] }
        return zip(e, a).enumerated().flatMap { n, pair in mismatches(pair.0, pair.1, at: "\(path)[\(n)]") }
    case let (.number(e), .number(a)):
        return abs(e - a) <= 0.01 ? [] : ["\(path): expected \(expected), got \(actual)"]
    default:
        return expected == actual ? [] : ["\(path): expected \(expected), got \(actual)"]
    }
}

@Suite("Golden fixtures (contract/scoring/fixtures)")
struct GoldenFixtureTests {
    @Test func fixturesCoverEverySpecScenario() {
        // docs/SCORING.md §7
        let required = ["limited-overs-innings-pair", "wides-and-no-balls", "byes-and-leg-byes", "run-out-non-striker",
                        "caught-strike-change", "maiden-overs", "all-out", "target-reached-mid-over", "tie",
                        "consecutive-overs-blocked", "undo",
                        // v0.3 corrections (idea #4)
                        "correction-ball-edit", "correction-dismissal", "correction-over-bowler-and-swap",
                        // v0.4 box cricket and house rules (Cycle 2 #6)
                        "box-cricket", "gully-cricket"]
        #expect(Set(required).isSubset(of: fixtureNames()), "missing: \(Set(required).subtracting(fixtureNames()))")
    }

    @Test(arguments: fixtureNames())
    func fixture(_ name: String) throws {
        let (fixture, data) = try load(name)
        #expect(!fixture.description.isEmpty)
        var match = fixture.match

        for (n, step) in (fixture.then ?? []).enumerated() {
            switch step.op {
            case "undo":
                match.undo()
            case "record":
                let event = try #require(step.event, "\(name) then[\(n)]: record needs an event")
                if let code = step.expectError {
                    let before = match.events
                    do {
                        try match.record(event)
                        Issue.record("\(name) then[\(n)]: expected \(code), but \(event) was accepted")
                    } catch let error as ScoringError {
                        #expect(error.code == code, "\(name) then[\(n)]")
                    }
                    #expect(match.events == before)
                } else {
                    try match.record(event)
                }
            default:
                Issue.record("\(name) then[\(n)]: unknown op \(step.op)")
            }
        }

        let actual = project(try match.state(), teams: match.teams)
        let problems = mismatches(fixture.expected, actual)
        #expect(problems.isEmpty, "\(name):\n\(problems.joined(separator: "\n"))")

        // Events re-encode to exactly the canonical JSON in the file.
        let raw = try JSONDecoder().decode([String: JSON].self, from: data)
        guard case let .object(m)? = raw["match"], let events = m["events"] else { Issue.record("no events"); return }
        let reencoded = try JSONDecoder().decode(JSON.self, from: JSONEncoder().encode(fixture.match.events))
        #expect(reencoded == events, "\(name): events don't round-trip canonically")
    }

    @Test func matcherReportsDifferences() {
        let actual = JSON.object(["runs": .number(5), "batting": .array([.object(["player": .string("a"), "runs": .number(3)])])])
        #expect(mismatches(.object(["runs": .number(5)]), actual).isEmpty)
        #expect(mismatches(.object(["runs": .number(6)]), actual).count == 1)
        #expect(mismatches(.object(["wickets": .number(0)]), actual) == ["expected.wickets: not a known key"])
        #expect(mismatches(.object(["batting": .array([.object(["player": .string("b")])])]), actual).count == 1)
        #expect(mismatches(.object(["batting": .array([.object(["player": .string("a"), "runs": .number(3)])])]), actual).isEmpty)
    }
}
