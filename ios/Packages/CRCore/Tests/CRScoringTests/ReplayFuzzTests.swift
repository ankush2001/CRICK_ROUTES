import Foundation
import Testing
@testable import CRScoring

/// Idea #16 (Quinn): random matches of balls, undos and corrections. After every step the
/// match must replay from its events to the same state it had live, every total must add up,
/// and a rejected event or correction must leave the match untouched.
///
/// Seeded, so a failure reproduces: the message names the seed and the step. Scale it up
/// locally with `CR_FUZZ_MATCHES=5000` (and `CR_FUZZ_SEED=<n>` to replay one run).
@Suite("Replay fuzz (#16)")
struct ReplayFuzzTests {
    static let env = ProcessInfo.processInfo.environment
    static let baseSeed = env["CR_FUZZ_SEED"].flatMap(UInt64.init) ?? 0x5EED_C0DE
    static let matchCount = env["CR_FUZZ_MATCHES"].flatMap(Int.init) ?? 100

    /// Four shards run in parallel to keep CI time down; together they cover `matchCount` matches.
    static let shards = 4

    @Test(arguments: 0..<shards)
    func randomBallsUndosAndCorrectionsAlwaysReplay(shard: Int) throws {
        var tally = Tally()
        let count = (Self.matchCount + Self.shards - 1) / Self.shards
        for n in (shard * count)..<((shard + 1) * count) {
            var fuzz = Fuzzer(seed: Self.baseSeed &+ UInt64(n))
            try fuzz.run(&tally)
        }
        print("[fuzz] shard \(shard): \(count) matches from seed \(Self.baseSeed &+ UInt64(shard * count)): \(tally)")
        // The run must actually exercise every path, or it proves little.
        #expect(tally.steps > count * 40)
        #expect(tally.undos > 0 && tally.rejectedEvents > 0)
        for kind in ["ball", "overBowler", "swapPlayers"] {
            #expect(tally.accepted[kind, default: 0] > 0, "no accepted \(kind) correction")
            #expect(tally.rejected[kind, default: 0] > 0, "no rejected \(kind) correction")
        }
        #expect(tally.finishedMatches > 0)
    }

    /// Cycle 2 #6: the same checks with random box-cricket and house-rule configs (last man
    /// standing, walls and roof, no-balls not re-bowled, free hits, retire at N), so replay always
    /// equals the live state under every combination.
    @Test(arguments: 0..<shards)
    func randomHouseRuleMatchesAlwaysReplay(shard: Int) throws {
        var tally = Tally()
        let count = (Self.matchCount + Self.shards - 1) / Self.shards
        for n in (shard * count)..<((shard + 1) * count) {
            var fuzz = Fuzzer(seed: Self.baseSeed &+ 0x6000_0000 &+ UInt64(n), houseRules: true)
            try fuzz.run(&tally)
        }
        print("[fuzz] house rules shard \(shard): \(count) matches: \(tally)")
        #expect(tally.steps > count * 40)
        #expect(tally.undos > 0 && tally.rejectedEvents > 0 && tally.finishedMatches > 0)
        #expect(tally.accepted["ball", default: 0] > 0, "no accepted ball correction")
        for what in ["wall", "out off the roof or a wall", "last man standing", "free hit", "retired at the cap", "no-ball counted"] {
            #expect(tally.houseRules[what, default: 0] > 0, "the fuzz never reached: \(what)")
        }
    }

    @Test func theGeneratorIsDeterministic() throws {
        var a = Fuzzer(seed: 42), b = Fuzzer(seed: 42)
        var ta = Tally(), tb = Tally()
        try a.run(&ta)
        try b.run(&tb)
        #expect(a.match.events == b.match.events && ta == tb)
    }
}

/// Counts of what a fuzz run did.
struct Tally: Equatable, CustomStringConvertible {
    var steps = 0
    var undos = 0
    var rejectedEvents = 0
    var accepted: [String: Int] = [:]
    var rejected: [String: Int] = [:]
    var rejections: [String: Int] = [:]
    var finishedMatches = 0
    /// House-rule situations reached (Cycle 2 #6).
    var houseRules: [String: Int] = [:]

    var description: String {
        "\(steps) steps, \(undos) undos, \(rejectedEvents) rejected events, corrections accepted \(accepted.sorted { $0.key < $1.key }) "
            + "rejected \(rejected.sorted { $0.key < $1.key }), reasons \(rejections.sorted { $0.key < $1.key }), \(finishedMatches) finished"
            + (houseRules.isEmpty ? "" : ", house rules \(houseRules.sorted { $0.key < $1.key })")
    }
}

/// SplitMix64: tiny, fast and the same on every platform.
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct FuzzFailure: Error, CustomStringConvertible {
    var description: String
}

struct Fuzzer {
    let seed: UInt64
    var rng: SeededRNG
    var match: Match
    /// The state after each prefix of the events (index = event count).
    var history: [MatchState]
    /// Reduced one event at a time, the way a live scoring session does, rebuilt after undo
    /// and corrections. Must always equal a full replay.
    var live: Reducer
    var step = 0
    var newPlayers = 0
    /// Called with the match after every step (the journal fuzz saves it, like the app does).
    var onStep: ((Match) throws -> Void)?

    init(seed: UInt64, houseRules: Bool = false) {
        self.seed = seed
        rng = SeededRNG(seed: seed)
        let players = Int.random(in: 3...6, using: &rng)
        let overs = Int.random(in: 1...4, using: &rng)
        let bpo = [4, 6, 6, 6, 8].randomElement(using: &rng)!
        let limit: Int? = Bool.random(using: &rng) ? nil : max(1, (overs + 1) / 2)
        match = makeMatch(overs: overs, players: players, maxOversPerBowler: limit, ballsPerOver: bpo)
        if houseRules {
            func wall(_ rng: inout SeededRNG) -> WallRule? {
                switch Int.random(in: 0..<4, using: &rng) {
                case 0: nil
                case 1: .out
                default: .runs(Int.random(in: 0...4, using: &rng))
                }
            }
            match.config.format = [MatchFormat.box, .gully, .custom].randomElement(using: &rng)
            match.config.wideRuns = Int.random(in: 0...2, using: &rng)
            match.config.noBallRuns = Int.random(in: 0...2, using: &rng)
            match.config.houseRules = HouseRules(
                lastManStanding: Double.random(in: 0..<1, using: &rng) < 0.7,
                sideWall: wall(&rng), backWall: wall(&rng), roof: wall(&rng),
                rebowlNoBalls: Bool.random(using: &rng), freeHit: Double.random(in: 0..<1, using: &rng) < 0.7,
                retireAt: Bool.random(using: &rng) ? Int.random(in: 3...12, using: &rng) : nil,
                retiredCanReturn: Bool.random(using: &rng))
        }
        history = [try! match.state()]
        live = Reducer(match: match)
    }

    mutating func run(_ tally: inout Tally) throws {
        let steps = Int.random(in: 40...160, using: &rng)
        for _ in 0..<steps {
            step += 1
            tally.steps += 1
            let roll = Double.random(in: 0..<1, using: &rng)
            if roll < 0.08 {
                undo(&tally)
            } else if roll < 0.25 {
                try correct(&tally)
            } else {
                try play(&tally)
            }
            try checkTotals()
            try onStep?(match)
            if step % 25 == 0 { try checkReplays() }
        }
        try checkReplays()
        try checkShareCode()
        try expect(match.changeLog().count == match.corrections.count, "change log != corrections")
        if try match.state().result != nil { tally.finishedMatches += 1 }
    }

    // MARK: Actions

    mutating func undo(_ tally: inout Tally) {
        guard !match.events.isEmpty else { return }
        match.undo()
        tally.undos += 1
        history.removeLast()
        live = try! match.reducer()
    }

    mutating func play(_ tally: inout Tally) throws {
        let state = try match.state()
        guard let event = randomEvent(state) else {
            undo(&tally)
            return
        }
        let before = match.events
        do {
            try match.record(event)
        } catch let error as ScoringError {
            tally.rejectedEvents += 1
            try expect(match.events == before, "a rejected \(event) (\(error)) changed the events")
            return
        }
        do {
            try live.apply(event)
        } catch {
            throw fail("the live reducer refused \(event) that record() accepted: \(error)")
        }
        let now = try match.state()
        try expect(live.snapshot() == now, "live state differs from a full replay after \(event)")
        history.append(now)
        if match.config.houseRules != nil { count(event, before: state, after: now, &tally) }
    }

    mutating func correct(_ tally: inout Tally) throws {
        let state = try match.state()
        guard let edit = randomCorrection(state) else { return }
        let before = match.events
        let newPlayer: ScoringPlayer? = {
            if case let .swapPlayers(_, b) = edit, match.player(b) == nil { return ScoringPlayer(id: b, name: "New \(b)") }
            return nil
        }()
        do {
            try match.correct(edit, by: "fuzz", byName: "Fuzz", at: Date(timeIntervalSince1970: 1_790_000_000), adding: newPlayer)
        } catch let ScoringError.invalidCorrection(reason) {
            tally.rejected[edit.kind, default: 0] += 1
            tally.rejections[reason.code, default: 0] += 1
            try expect(match.events == before, "a rejected correction \(edit) (\(reason)) changed the events")
            try expect(try match.state() == state, "a rejected correction changed the state")
            try expect(!reason.message(names: match.name(of:)).isEmpty, "empty message for \(reason)")
            return
        }
        tally.accepted[edit.kind, default: 0] += 1
        live = try match.reducer()
        history.append(try match.state())
    }

    /// Which house-rule situations a step reached (so the run is known to exercise them).
    func count(_ event: MatchEvent, before: MatchState, after: MatchState, _ tally: inout Tally) {
        if case let .ball(ball) = event {
            if ball.wall != nil { tally.houseRules[ball.wicket == nil ? "wall" : "out off the roof or a wall", default: 0] += 1 }
            if ball.extra == .noBall, match.config.houseRules?.rebowlNoBalls == false { tally.houseRules["no-ball counted", default: 0] += 1 }
        }
        if after.lastManStanding { tally.houseRules["last man standing", default: 0] += 1 }
        if after.isFreeHit { tally.houseRules["free hit", default: 0] += 1 }
        let retired = { (s: MatchState) in s.innings.flatMap(\.batting).filter(\.retiredAtCap).count }
        if retired(after) > retired(before) { tally.houseRules["retired at the cap", default: 0] += 1 }
    }

    // MARK: Random events

    mutating func pick<T>(_ items: [T]) -> T? { items.randomElement(using: &rng) }
    mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < p }

    var allPlayers: [PlayerID] { match.currentTeams.flatMap(\.playerIDs) }

    mutating func randomEvent(_ s: MatchState) -> MatchEvent? {
        // Now and then something illegal, to prove rejections leave the match untouched.
        if chance(0.03), let p = pick(allPlayers) {
            return [MatchEvent.newBatter(p), .newBowler(p), .ball(BallEvent(batRuns: -1)), .ball(.out(.caught, p)),
                    .toss(winner: strikers, decision: .bat)].randomElement(using: &rng)
        }
        switch s.prompt {
        case .matchOver?:
            return nil
        case .toss?:
            if chance(0.5) {
                return .toss(winner: chance(0.5) ? strikers : titans, decision: chance(0.5) ? .bat : .bowl)
            }
            fallthrough
        case .openers?:
            let batting: TeamID
            if let first = s.innings.first { batting = first.bowlingTeam }
            else if !s.yetToBat.isEmpty, let team = match.currentTeams.first(where: { $0.playerIDs.contains(s.yetToBat[0]) }) { batting = team.id }
            else { batting = strikers }
            let squad = match.team(batting)?.playerIDs ?? []
            let field = match.team(batting == strikers ? titans : strikers)?.playerIDs ?? []
            let openers = squad.shuffled(using: &rng)
            guard openers.count >= 2, let bowler = pick(field) else { return nil }
            return .startInnings(batting: batting, striker: openers[0], nonStriker: openers[1], bowler: bowler)
        case .newBatter?:
            return pick(s.yetToBat).map(MatchEvent.newBatter)
        case .newBowler?:
            if let b = pick(s.eligibleBowlers) { return .newBowler(b) }
            return .endInnings
        case nil:
            let r = Double.random(in: 0..<1, using: &rng)
            if r < 0.02 { return .swapStrike }
            if r < 0.035, let b = pick(s.eligibleBowlers) { return .newBowler(b) }
            if r < 0.045, let p = [s.striker, s.nonStriker].compactMap({ $0 }).randomElement(using: &rng) { return .retiredHurt(p) }
            if r < 0.05 { return .endInnings }
            return .ball(randomBall(striker: s.striker, nonStriker: s.nonStriker, field: s.innings.last.flatMap { match.team($0.bowlingTeam)?.playerIDs } ?? [],
                                    freeHit: s.isFreeHit))
        }
    }

    mutating func randomBall(striker: PlayerID?, nonStriker: PlayerID?, field: [PlayerID], freeHit: Bool = false) -> BallEvent {
        // House rules: a wall or roof hit, as the scoring pad's quick keys record it.
        if let striker, let walls = match.config.houseRules?.walls, !walls.isEmpty, chance(0.15),
           let zone = pick(walls)?.zone, var ball = match.config.wallBall(zone, striker: striker, freeHit: freeHit) {
            if chance(0.03) { ball.batRuns += 1 }  // now and then a wrong value, to prove it's rejected
            return ball
        }
        var ball: BallEvent
        let r = Int.random(in: 0..<100, using: &rng)
        switch r {
        case 0..<30: ball = .dot
        case 30..<52: ball = .runs(Int.random(in: 1...3, using: &rng))
        case 52..<60: ball = .four
        case 60..<64: ball = .six
        case 64..<70: ball = .wide(Int.random(in: 0...2, using: &rng))
        case 70..<75: ball = chance(0.7) ? .noBall(bat: [0, 1, 2, 4, 6].randomElement(using: &rng)!, boundary: false) : .noBall(byes: Int.random(in: 1...2, using: &rng))
        case 75..<79: ball = .byes(Int.random(in: 1...4, using: &rng))
        case 79..<82: ball = .legByes(Int.random(in: 1...2, using: &rng))
        default:
            ball = randomWicket(striker: striker, nonStriker: nonStriker, field: field)
        }
        if case .noBall? = ball.extra, ball.batRuns == 4 || ball.batRuns == 6 { ball.isBoundary = chance(0.7) }
        if ball.extra != .wide, !ball.isRetirement, chance(0.2) {
            ball.shot = ShotPlacement(angleDeg: Int.random(in: -179...180, using: &rng), distance: .outer, type: .drive)
        }
        return ball
    }

    mutating func randomWicket(striker: PlayerID?, nonStriker: PlayerID?, field: [PlayerID]) -> BallEvent {
        guard let striker else { return .dot }
        let fielder = chance(0.7) ? pick(field) : nil
        switch Int.random(in: 0..<8, using: &rng) {
        case 0: return .out(.bowled, striker)
        case 1: return .out(.caught, striker, fielder: fielder)
        case 2: return .out(.lbw, striker)
        case 3: return BallEvent(extra: chance(0.3) ? .wide : nil, wicket: Wicket(kind: .stumped, batter: striker, fielder: fielder))
        case 4: return .out(.hitWicket, striker)
        case 5, 6:
            let who = chance(0.6) ? striker : (nonStriker ?? striker)
            return BallEvent(batRuns: Int.random(in: 0...2, using: &rng), extra: chance(0.2) ? .noBall : nil,
                             wicket: Wicket(kind: .runOut, batter: who, fielder: fielder))
        default:
            return .out(.retiredOut, chance(0.5) ? striker : (nonStriker ?? striker))
        }
    }

    mutating func randomCorrection(_ s: MatchState) -> CorrectionEdit? {
        let deliveries = match.deliveries()
        switch Int.random(in: 0..<10, using: &rng) {
        case 0..<6:
            // A ball: mostly a real delivery, sometimes any event index.
            guard !match.events.isEmpty else { return nil }
            if chance(0.05) {
                return .ball(target: Int.random(in: -1...match.events.count, using: &rng), ball: .dot)
            }
            guard let d = pick(deliveries) else { return nil }
            let field = match.team(s.innings[safe: d.innings]?.bowlingTeam ?? titans)?.playerIDs ?? []
            let batting = match.team(s.innings[safe: d.innings]?.battingTeam ?? strikers)?.playerIDs ?? []
            var ball: BallEvent
            if d.ball.isRetirement {
                ball = chance(0.8) ? .out(.retiredOut, [d.striker, d.nonStriker].compactMap { $0 }.randomElement(using: &rng)!) : .dot
            } else {
                let facing = chance(0.2) ? (d.nonStriker ?? d.striker) : d.striker
                ball = randomBall(striker: facing, nonStriker: facing == d.striker ? d.nonStriker : d.striker, field: field)
                if ball.isRetirement { ball = .dot }
                let striker: PlayerID? = chance(0.2) ? (chance(0.8) ? facing : pick(batting)) : nil
                let bowler: PlayerID? = chance(0.15) ? pick(field) : nil
                let newBatter: PlayerID? = ball.wicket != nil && chance(0.8) ? pick(batting) : nil
                return .ball(target: d.eventIndex, ball: ball, striker: striker, bowler: bowler, newBatter: newBatter)
            }
            return .ball(target: d.eventIndex, ball: ball)
        case 6..<8:
            guard !s.innings.isEmpty else { return nil }
            let inn = Int.random(in: 1...s.innings.count, using: &rng)
            let bowled = s.innings[inn - 1].overs.filter { !$0.balls.isEmpty }.count
            guard bowled > 0 else { return .overBowler(innings: inn, overs: [1], bowler: "b1") }
            var overs = [Int.random(in: 1...bowled, using: &rng)]
            if chance(0.3) { overs.append(Int.random(in: 1...(bowled + 1), using: &rng)) }
            let field = match.team(s.innings[inn - 1].bowlingTeam)?.playerIDs ?? []
            return pick(field).map { .overBowler(innings: inn, overs: overs, bowler: $0) }
        default:
            guard let a = pick(allPlayers) else { return nil }
            if chance(0.3) {
                newPlayers += 1
                return .swapPlayers(a, PlayerID("new\(newPlayers)"))
            }
            return pick(allPlayers).map { .swapPlayers(a, $0) }
        }
    }

    // MARK: Invariants

    func fail(_ what: String) -> FuzzFailure {
        FuzzFailure(description: "fuzz seed \(seed) step \(step): \(what)\nevents: \(String(decoding: (try? JSONEncoder().encode(match.events)) ?? Data(), as: UTF8.self))")
    }

    func expect(_ ok: @autoclosure () throws -> Bool, _ what: @autoclosure () -> String) throws {
        guard try ok() else { throw fail(what()) }
    }

    /// Every total in the scorecard adds up.
    func checkTotals() throws {
        let s = try match.state()
        let c = match.config
        try expect(history.count == match.events.count + 1 && history.last == s, "history out of step, or state changed without an event")
        for (k, inn) in s.innings.enumerated() {
            let batRuns = inn.batting.reduce(0) { $0 + $1.runs }
            try expect(inn.runs == batRuns + inn.extras.total, "innings \(k + 1): runs \(inn.runs) != batters \(batRuns) + extras \(inn.extras.total)")
            let conceded = inn.bowling.reduce(0) { $0 + $1.runsConceded }
            try expect(inn.runs == conceded + inn.extras.byes + inn.extras.legByes, "innings \(k + 1): runs != bowlers + byes + leg byes")
            try expect(inn.runs == inn.overs.reduce(0) { $0 + $1.runs }, "innings \(k + 1): runs != sum of overs")
            try expect(inn.legalBalls == inn.bowling.reduce(0) { $0 + $1.legalBalls }, "innings \(k + 1): legal balls != bowlers'")
            try expect(inn.legalBalls == inn.overs.reduce(0) { $0 + $1.legalBalls }, "innings \(k + 1): legal balls != overs'")
            let faced = inn.overs.flatMap(\.balls).filter { $0.extra != .wide }.count
            try expect(faced == inn.batting.reduce(0) { $0 + $1.balls }, "innings \(k + 1): balls faced != non-wide deliveries")
            try expect(inn.wickets == inn.fallOfWickets.count && inn.wickets == inn.batting.filter(\.isOut).count,
                       "innings \(k + 1): wickets, fall of wickets and dismissed batters disagree")
            try expect(inn.bowling.reduce(0) { $0 + $1.wickets } == inn.batting.filter { $0.dismissedBy != nil }.count,
                       "innings \(k + 1): bowlers' wickets != credited dismissals")
            let allOut = c.playersPerSide - (c.houseRules?.lastManStanding == true ? 0 : 1)
            try expect(inn.wickets <= allOut && inn.legalBalls <= c.ballsPerInnings, "innings \(k + 1): past all out or the overs")
            try expect(inn.batting.allSatisfy { !($0.retiredAtCap && $0.isOut) }, "innings \(k + 1): a batter both retired and out")
            for (j, over) in inn.overs.enumerated() {
                try expect(over.number == j + 1, "innings \(k + 1): over numbers")
                try expect(over.isComplete == (over.legalBalls == c.ballsPerOver), "innings \(k + 1) over \(j + 1): length")
                try expect(over.isComplete || j == inn.overs.count - 1, "innings \(k + 1): unfinished over \(j + 1) in the middle")
            }
            try expect(zip(inn.fallOfWickets, inn.fallOfWickets.dropFirst()).allSatisfy { $0.runs <= $1.runs }
                       && inn.fallOfWickets.allSatisfy { $0.runs <= inn.runs }, "innings \(k + 1): fall of wickets out of order")
            try expect(Set(inn.batting.map(\.player)).count == inn.batting.count, "innings \(k + 1): a batter listed twice")
            if k == 1 { try expect(inn.target == s.innings[0].runs + 1, "target != first innings + 1") }
        }
        if s.result != nil { try expect(s.innings.count == 2 && s.innings.allSatisfy(\.isComplete), "a result with an innings unfinished") }
        if s.lastManStanding {
            try expect(c.houseRules?.lastManStanding == true && s.striker != nil && s.nonStriker == nil && s.prompt != .newBatter,
                       "last man standing without the rule, or with a partner")
        }
        if s.isFreeHit { try expect(c.houseRules?.freeHit == true, "a free hit without the rule") }
    }

    /// The same state from every way of rebuilding the match.
    func checkReplays() throws {
        let s = try match.state()
        let decoded = try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(match))
        try expect(decoded.events == match.events, "events don't survive JSON")
        try expect(try decoded.state() == s, "state differs after a JSON round trip")
        let rerecorded: Match
        do {
            rerecorded = try Match(config: match.config, teams: match.teams, players: match.players, recording: match.events)
        } catch {
            throw fail("the log doesn't re-record from scratch: \(error)")
        }
        try expect(try rerecorded.state() == s, "state differs when re-recorded event by event")
        let deliveries = match.deliveries()
        let inOvers = s.innings.reduce(0) { $0 + $1.overs.reduce(0) { $0 + $1.balls.count } }
        try expect(deliveries.filter { !$0.ball.isRetirement }.count == inOvers, "ball-by-ball list != deliveries in the overs")
        let batRuns = s.innings.flatMap(\.batting).reduce(0) { $0 + $1.runs }
        let careers = match.currentTeams.flatMap(\.playerIDs).reduce(0) { $0 + CareerStats.batting($1, in: [match]).runs }
        try expect(batRuns == careers, "career runs \(careers) != scorecard runs \(batRuns)")
    }

    func checkShareCode() throws {
        let code = try ShareCode.encode(.match(match), maxLength: nil)
        guard case let .match(back) = try ShareCode.decode(code) else { throw fail("share code kind") }
        try expect(back.events == match.events, "events don't survive a share code")
        try expect(try back.state() == match.state(), "state differs after a share code")
    }
}
