import Foundation

// MARK: - Corrections (contract v0.3)

/// A fix to something already recorded: the wrong runs on a ball, the wrong bowler for a few
/// overs, a dismissal that didn't happen, the wrong player. It is appended to the event log
/// like any other event (`MatchEvent.correction`) and references what it changes, so nothing
/// recorded earlier is ever rewritten and the change log can always be rebuilt.
///
/// Replay applies every correction before reducing (see `ReplayPlan`); scorecards, stats and
/// leaderboards follow automatically. `Match.record(.correction(…))` validates a correction by
/// replaying the whole match with it and rejects it with a `CorrectionRejection` if the match
/// would stop making sense.
public struct Correction: Sendable, Hashable {
    public var edit: CorrectionEdit
    /// The account that made the change (nil when signed out or accounts aren't used).
    public var by: String?
    /// That account's display name when the change was made, for the change log.
    public var byName: String?
    /// When the change was made.
    public var at: Date

    /// `at` is kept to the whole second, as the JSON stores it, so a saved correction reads
    /// back identical.
    public init(_ edit: CorrectionEdit, by: String? = nil, byName: String? = nil, at: Date = Date()) {
        self.edit = edit
        self.by = by
        self.byName = byName
        self.at = Date(timeIntervalSince1970: at.timeIntervalSince1970.rounded(.down))
    }
}

/// What a correction changes.
public enum CorrectionEdit: Sendable, Hashable {
    /// The delivery recorded at event index `target` was really `ball`: runs, extras, boundary
    /// and dismissal (a nil wicket removes one). Optionally `striker` faced it (one of the two
    /// batters at the crease then) and `bowler` bowled it (this ball only; use `overBowler`
    /// for whole overs). A wicket added to a ball that had none needs `newBatter`: who came in.
    /// Removing a wicket also drops the "new batter" that answered it.
    case ball(target: Int, ball: BallEvent, striker: PlayerID? = nil, bowler: PlayerID? = nil, newBatter: PlayerID? = nil)
    /// `bowler` bowled every ball of `overs` (1-based over numbers, e.g. `[6, 8]` when overs
    /// 6 and 8 went to the wrong bowler) of innings `innings` (1-based). Applies to the balls
    /// recorded before the correction only.
    case overBowler(innings: Int, overs: [Int], bowler: PlayerID)
    /// Swaps two players everywhere in the match (squad, balls, dismissals, bowling). When
    /// only one of them was in the match, it replaces that player: "Batter 3 was really Ravi".
    case swapPlayers(PlayerID, PlayerID)

    /// The JSON `"edit"` value.
    public var kind: String {
        switch self {
        case .ball: "ball"
        case .overBowler: "overBowler"
        case .swapPlayers: "swapPlayers"
        }
    }

    /// The event index of the ball it edits, for `.ball`.
    public var target: Int? {
        if case let .ball(target, _, _, _, _) = self { return target }
        return nil
    }
}

// MARK: Codable — flat next to `"type":"correction"`

extension Correction: Codable {
    private enum CodingKeys: String, CodingKey {
        case edit, target, ball, striker, bowler, newBatter, innings, overs, player, with, by, byName, at
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(String.self, forKey: .edit)
        switch kind {
        case "ball":
            edit = .ball(target: try c.decode(Int.self, forKey: .target),
                         ball: try c.decode(BallEvent.self, forKey: .ball),
                         striker: try c.decodeIfPresent(PlayerID.self, forKey: .striker),
                         bowler: try c.decodeIfPresent(PlayerID.self, forKey: .bowler),
                         newBatter: try c.decodeIfPresent(PlayerID.self, forKey: .newBatter))
        case "overBowler":
            edit = .overBowler(innings: try c.decode(Int.self, forKey: .innings),
                               overs: try c.decode([Int].self, forKey: .overs),
                               bowler: try c.decode(PlayerID.self, forKey: .bowler))
        case "swapPlayers":
            edit = .swapPlayers(try c.decode(PlayerID.self, forKey: .player), try c.decode(PlayerID.self, forKey: .with))
        default:
            throw DecodingError.dataCorruptedError(forKey: .edit, in: c, debugDescription: "Unknown correction \"\(kind)\"")
        }
        by = try c.decodeIfPresent(String.self, forKey: .by)
        byName = try c.decodeIfPresent(String.self, forKey: .byName)
        let raw = try c.decode(String.self, forKey: .at)
        guard let parsed = ISO8601.parse(raw) else {
            throw DecodingError.dataCorruptedError(forKey: .at, in: c, debugDescription: "Expected an ISO 8601 date, got \(raw)")
        }
        at = parsed
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try encodeFields(into: &c)
    }

    /// Every key of the edit is written (null for missing optionals), as for other events.
    func encodeFields<K: CodingKey>(into c: inout KeyedEncodingContainer<K>) throws {
        func key(_ k: CodingKeys) -> K { K(stringValue: k.stringValue)! }
        try c.encode(edit.kind, forKey: key(.edit))
        switch edit {
        case let .ball(target, ball, striker, bowler, newBatter):
            try c.encode(target, forKey: key(.target))
            try c.encode(ball, forKey: key(.ball))
            try c.encode(striker, forKey: key(.striker))
            try c.encode(bowler, forKey: key(.bowler))
            try c.encode(newBatter, forKey: key(.newBatter))
        case let .overBowler(innings, overs, bowler):
            try c.encode(innings, forKey: key(.innings))
            try c.encode(overs, forKey: key(.overs))
            try c.encode(bowler, forKey: key(.bowler))
        case let .swapPlayers(a, b):
            try c.encode(a, forKey: key(.player))
            try c.encode(b, forKey: key(.with))
        }
        try c.encode(by, forKey: key(.by))
        try c.encode(byName, forKey: key(.byName))
        try c.encode(ISO8601.format(at), forKey: key(.at))
    }
}

// MARK: - Rejections

/// Why a correction can't be applied. Each has a stable `code` (golden fixtures use
/// `"invalidCorrection.<code>"`) and a plain-words `message` for the scorer.
public enum CorrectionRejection: Sendable, Hashable {
    /// How an innings closed.
    public enum InningsEnd: String, Sendable, Hashable, CaseIterable { case allOut, oversUsed, targetReached, noBatters, declared }

    /// The target isn't a ball recorded before the correction.
    case notABall(Int)
    /// A retirement isn't a delivery, and a delivery can't become one.
    case retirement
    case noChange
    /// The edited ball breaks a law (e.g. caught off a wide).
    case invalidBall(String)
    /// The chosen striker wasn't at the crease for that ball.
    case playerNotBatting(PlayerID)
    /// A wicket was added and play went on: who came in?
    case newBatterNeeded
    case playerAlreadyOut(PlayerID)
    case unknownPlayer(PlayerID)
    /// The bowler would bowl two overs in a row (`over` is the second, 1-based).
    case consecutiveOvers(PlayerID, over: Int)
    case overLimit(PlayerID)
    /// A wide or no-ball added to (or taken from) a finished over would change its length.
    case overLengthChanged(innings: Int, over: Int)
    /// The innings would already be over (all out, overs used, target reached) before play
    /// that was recorded after that point.
    case inningsWouldEnd(innings: Int, reason: InningsEnd, atOvers: String)
    /// The innings would still be going, but the next innings was already started.
    case inningsWouldNotEnd(innings: Int)
    /// The over hasn't been bowled (or the innings doesn't exist).
    case overNotBowled(innings: Int, over: Int)
    case swapAcrossTeams(PlayerID, PlayerID)
    /// Anything else a later event no longer allows (`event` is its index).
    case laterEventInvalid(event: Int, code: String)

    public var code: String {
        switch self {
        case .notABall: "notABall"
        case .retirement: "retirement"
        case .noChange: "noChange"
        case .invalidBall: "invalidBall"
        case .playerNotBatting: "playerNotBatting"
        case .newBatterNeeded: "newBatterNeeded"
        case .playerAlreadyOut: "playerAlreadyOut"
        case .unknownPlayer: "unknownPlayer"
        case .consecutiveOvers: "consecutiveOvers"
        case .overLimit: "overLimit"
        case .overLengthChanged: "overLengthChanged"
        case .inningsWouldEnd: "inningsWouldEnd"
        case .inningsWouldNotEnd: "inningsWouldNotEnd"
        case .overNotBowled: "overNotBowled"
        case .swapAcrossTeams: "swapAcrossTeams"
        case .laterEventInvalid: "laterEventInvalid"
        }
    }

    /// One or two plain sentences for the scorer; `names` turns an ID into a player's name.
    public func message(names: (PlayerID) -> String) -> String {
        switch self {
        case .notABall:
            return "Only a ball that was recorded can be edited."
        case .retirement:
            return "A retirement isn't a delivery, so it can't be edited into one. Undo it instead."
        case .noChange:
            return "Nothing changed."
        case let .invalidBall(reason):
            return reason.hasSuffix(".") ? reason : reason + "."
        case let .playerNotBatting(p):
            return "\(names(p)) wasn't batting at that ball."
        case .newBatterNeeded:
            return "Play went on after this ball, so pick who came in after the wicket."
        case let .playerAlreadyOut(p):
            return "\(names(p)) would already be out by then, so this doesn't fit what was scored later."
        case let .unknownPlayer(p):
            return "\(names(p)) isn't in the right squad for that."
        case let .consecutiveOvers(p, over):
            return "\(names(p)) would bowl two overs in a row (over \(over)). Change the other over first, or pick someone else."
        case let .overLimit(p):
            return "\(names(p)) would bowl more overs than this match allows."
        case let .overLengthChanged(innings, over):
            return "That would change how many balls were bowled in over \(over)\(innings > 1 ? " of innings \(innings)" : ""). A wide or no-ball adds a ball to the over, and balls can't be added or removed once play has moved on."
        case let .inningsWouldEnd(_, reason, overs):
            switch reason {
            case .allOut:
                return "After this change the innings is all out at \(overs) overs, but play was recorded after that: a wicket after all out."
            case .oversUsed:
                return "After this change the innings uses all its overs at \(overs), but more balls were recorded: more balls than the overs allow."
            case .targetReached:
                return "After this change the target is reached at \(overs) overs, but more balls were recorded after that."
            case .noBatters, .declared:
                return "After this change the innings is over at \(overs) overs, but play was recorded after that."
            }
        case let .inningsWouldNotEnd(innings):
            return "After this change innings \(innings) wouldn't be over, but the next innings was already started."
        case let .overNotBowled(innings, over):
            return "Over \(over)\(innings > 1 ? " of innings \(innings)" : "") hasn't been bowled."
        case let .swapAcrossTeams(a, b):
            return "\(names(a)) and \(names(b)) play for different teams, so they can't be swapped."
        case .laterEventInvalid:
            return "This change doesn't fit what was scored later in the match."
        }
    }
}

// MARK: - Replay plan

/// Which over of which innings (both 0-based innings, 1-based over, as `OverSummary.number`).
struct OverKey: Hashable {
    var innings: Int
    var over: Int
}

/// One event to reduce, with the corrections that apply to it.
struct Step: Hashable {
    var event: MatchEvent
    /// Index of the recorded event in `Match.events`.
    var source: Int
    /// Ball corrections: who faced, who bowled (this ball only), who came in after an added wicket.
    var striker: PlayerID?
    var bowler: PlayerID?
    var newBatter: PlayerID?
    /// A ball correction changed this event.
    var edited = false
    /// The correction changed whether an odd number of runs was run, so the batters swap back
    /// after the ball: they stay at the ends they were recorded at for every later ball.
    var keepEnds = false
    /// Index of the latest ball correction of this event.
    var editedAt: Int?

    func mapped(_ f: (PlayerID) -> PlayerID) -> Step {
        var s = self
        s.event = s.event.mappingPlayers(f)
        s.striker = striker.map(f)
        s.bowler = bowler.map(f)
        s.newBatter = newBatter.map(f)
        return s
    }
}

/// A whole-over bowler correction: applies to events recorded before event `before`.
struct OverBowler: Hashable {
    var bowler: PlayerID
    var before: Int
}

/// The recorded events with every correction applied, ready to reduce. Deterministic, so the
/// Android port compiles the same plan from the same log:
///
/// 1. Walk the log in order. Play events become steps (by index). Corrections change earlier
///    steps only: `ball` replaces the target's ball and its striker/bowler/new-batter choices
///    (a later ball correction of the same ball wins); `overBowler` records the bowler for
///    those overs, for events before the correction; `swapPlayers` exchanges the two IDs in
///    every step so far, in the squads and in the over bowlers.
/// 2. A ball that had a wicket when recorded but has none now drops the first `newBatter`
///    after it and before the correction that removed it (stopping at the next ball,
///    retirement or innings): the batter who answered that wicket.
///
/// When a step is reduced (`Reducer.apply(_: Step)`), a ball correction's bowler bowls that
/// ball only, its striker faces it (the batters swap ends before it and back after), and if it
/// changed whether an odd number of runs was run the batters swap back after it
/// (`keepEnds`): only the edited ball changes, and every later ball stays credited to the
/// batter it was recorded against.
struct ReplayPlan {
    var steps: [Step]
    var squads: [TeamID: [PlayerID]]
    var overBowlers: [OverKey: OverBowler]

    init(events: [MatchEvent], teams: [ScoringTeam]) throws {
        var squads: [TeamID: [PlayerID]] = [:]
        for team in teams where squads[team.id] == nil { squads[team.id] = team.playerIDs }
        var slots: [Step?] = []
        var overBowlers: [OverKey: OverBowler] = [:]
        slots.reserveCapacity(events.count)

        for (i, event) in events.enumerated() {
            guard case let .correction(correction) = event else {
                slots.append(Step(event: event, source: i))
                continue
            }
            slots.append(nil)
            switch correction.edit {
            case let .ball(target, ball, striker, bowler, newBatter):
                guard target >= 0, target < i, case let .ball(recorded) = events[target], var step = slots[target] else {
                    throw ScoringError.invalidCorrection(.notABall(target))
                }
                guard recorded.isRetirement == ball.isRetirement else { throw ScoringError.invalidCorrection(.retirement) }
                step.event = .ball(ball)
                step.striker = striker
                step.bowler = bowler
                // Only a wicket added to a ball recorded without one needs a new batter; the
                // batter who answered a recorded wicket is already in the log.
                let adds = ball.wicket != nil && !ball.isRetirement && recorded.wicket == nil
                step.newBatter = adds ? (newBatter ?? step.newBatter) : nil
                step.edited = true
                step.editedAt = i
                step.keepEnds = recorded.runsRun % 2 != ball.runsRun % 2
                slots[target] = step
            case let .overBowler(innings, overs, bowler):
                guard innings >= 1, !overs.isEmpty, overs.allSatisfy({ $0 >= 1 }) else {
                    throw ScoringError.invalidCorrection(.overNotBowled(innings: innings, over: overs.min() ?? 0))
                }
                for over in overs {
                    overBowlers[OverKey(innings: innings - 1, over: over)] = OverBowler(bowler: bowler, before: i)
                }
            case let .swapPlayers(a, b):
                let swap: (PlayerID) -> PlayerID = { $0 == a ? b : $0 == b ? a : $0 }
                for n in slots.indices { slots[n] = slots[n]?.mapped(swap) }
                squads = squads.mapValues { $0.map(swap) }
                overBowlers = overBowlers.mapValues { OverBowler(bowler: swap($0.bowler), before: $0.before) }
            }
        }

        // Rule 2: a removed wicket drops the new batter who answered it.
        for (i, slot) in slots.enumerated() {
            guard let slot, slot.edited, case let .ball(recorded) = events[i], recorded.wicket != nil,
                  case let .ball(now) = slot.event, now.wicket == nil else { continue }
            var j = i + 1
            while j < (slot.editedAt ?? events.count) {
                // The answer comes before the next ball: a wicket needs a new batter first.
                if case .startInnings = events[j] { break }
                if case .ball = events[j] { break }
                if case .retiredHurt = events[j] { break }
                if case .newBatter = events[j], slots[j] != nil { slots[j] = nil; break }
                j += 1
            }
        }

        steps = slots.compactMap { $0 }
        self.squads = squads
        self.overBowlers = overBowlers
    }
}

extension MatchEvent {
    /// The same event with every player ID passed through `f` (teams are untouched).
    func mappingPlayers(_ f: (PlayerID) -> PlayerID) -> MatchEvent {
        switch self {
        case .toss, .swapStrike, .endInnings, .correction:
            return self
        case let .startInnings(batting, striker, nonStriker, bowler):
            return .startInnings(batting: batting, striker: f(striker), nonStriker: f(nonStriker), bowler: f(bowler))
        case var .ball(ball):
            if var w = ball.wicket {
                w.batter = f(w.batter)
                w.fielder = w.fielder.map(f)
                ball.wicket = w
            }
            return .ball(ball)
        case let .newBatter(p): return .newBatter(f(p))
        case let .newBowler(p): return .newBowler(f(p))
        case let .retiredHurt(p): return .retiredHurt(f(p))
        }
    }
}
