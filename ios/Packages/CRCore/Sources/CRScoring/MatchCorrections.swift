import Foundation

/// One delivery (or dead-ball retirement) as it stands after corrections, with who faced it and
/// who bowled it: the ball-by-ball list, and what an edit starts from.
public struct Delivery: Sendable, Hashable, Identifiable {
    public var id: Int { eventIndex }
    /// Index of the recorded `.ball` event in `Match.events` (what a correction targets).
    public var eventIndex: Int
    /// 0-based innings.
    public var innings: Int
    /// 1-based over (`OverSummary.number`).
    public var over: Int
    /// "5.3": completed overs and this ball's number in the over (a wide or no-ball shares the
    /// number of the legal ball that follows it).
    public var label: String
    /// The ball as it stands after corrections.
    public var ball: BallEvent
    /// Who faced it (for a retirement, who retired).
    public var striker: PlayerID
    public var nonStriker: PlayerID?
    public var bowler: PlayerID?
    /// A correction changed this ball, or the bowler of its over.
    public var isEdited: Bool

    public init(eventIndex: Int, innings: Int, over: Int, label: String, ball: BallEvent, striker: PlayerID,
                nonStriker: PlayerID?, bowler: PlayerID?, isEdited: Bool) {
        self.eventIndex = eventIndex
        self.innings = innings
        self.over = over
        self.label = label
        self.ball = ball
        self.striker = striker
        self.nonStriker = nonStriker
        self.bowler = bowler
        self.isEdited = isEdited
    }
}

/// One line of a match's change log: who changed what, when, from what to what.
public struct ChangeLogEntry: Sendable, Hashable, Identifiable {
    public struct Change: Sendable, Hashable {
        /// "Ball", "Batter", "Bowler", "Dismissal", "Score", "Result", "Player"…
        public var what: String
        public var from: String
        public var to: String

        public init(what: String, from: String, to: String) {
            self.what = what
            self.from = from
            self.to = to
        }
    }

    public var id: Int { eventIndex }
    /// Index of the `.correction` event in `Match.events`.
    public var eventIndex: Int
    public var correction: Correction
    /// "Ball 5.3 edited", "Bowler changed for overs 6–8", "Players swapped".
    public var title: String
    public var changes: [Change]
}

extension MatchConfig {
    /// Whether `accountID` may edit past balls: the owner or a listed scorer. Open, like
    /// `canScore`, when no scorers are listed or no account is known (V1 can't verify anyone).
    public func canEdit(accountID: String?) -> Bool {
        if let accountID, accountID == ownerAccountID { return true }
        return canScore(accountID: accountID)
    }
}

extension Match {
    // MARK: Making corrections

    /// Appends a correction after checking it against the whole match. Throws
    /// `ScoringError.invalidCorrection` (and changes nothing) if the match would stop making
    /// sense. `adding` is a player to add to `players` for a swap ("Batter 3 was really Ravi").
    public mutating func correct(_ edit: CorrectionEdit, by: String? = nil, byName: String? = nil, at: Date = Date(),
                                 adding player: ScoringPlayer? = nil) throws {
        try record(.correction(Correction(edit, by: by, byName: byName, at: at)))
        if let player, self.player(player.id) == nil { players.append(player) }
    }

    /// The delivery at `eventIndex` as it stands now, with who faced and bowled it.
    public func delivery(at eventIndex: Int) -> Delivery? {
        deliveries().first { $0.eventIndex == eventIndex }
    }

    /// Every delivery and retirement in order, after corrections. Replay stops quietly at the
    /// first illegal event (like `placedShots`).
    public func deliveries() -> [Delivery] {
        guard let plan = try? plan() else { return [] }
        var reducer = Reducer(config: config, plan: plan)
        reducer.trace = []
        for step in plan.steps {
            do { try reducer.apply(step) } catch { break }
        }
        return reducer.trace ?? []
    }

    /// Every correction with its index in `events`.
    public var corrections: [(eventIndex: Int, correction: Correction)] {
        events.enumerated().compactMap { i, e in
            if case let .correction(c) = e { return (i, c) }
            return nil
        }
    }

    // MARK: Validation

    /// Checks `correction` as if appended now: it must replay, keep every finished over the
    /// same length, and change something.
    func validate(_ correction: Correction) throws {
        func reject(_ r: CorrectionRejection) -> ScoringError { .invalidCorrection(r) }
        let beforePlan = try plan()
        var beforeReducer = Reducer(config: config, plan: beforePlan)
        for step in beforePlan.steps { try beforeReducer.apply(step) }
        let before = beforeReducer.snapshot()

        switch correction.edit {
        case let .ball(target, _, _, _, _):
            guard target >= 0, target < events.count, case .ball = events[target] else { throw reject(.notABall(target)) }
        case let .overBowler(innings, overs, _):
            let first = overs.min() ?? 0
            guard innings >= 1, innings <= before.innings.count else { throw reject(.overNotBowled(innings: innings, over: first)) }
            let bowled = before.innings[innings - 1].overs.filter { !$0.balls.isEmpty }.count
            if let missing = overs.first(where: { $0 < 1 || $0 > bowled }) ?? (overs.isEmpty ? 0 : nil) {
                throw reject(.overNotBowled(innings: innings, over: missing))
            }
        case let .swapPlayers(a, b):
            guard a != b else { throw reject(.noChange) }
            let teamOf: (PlayerID) -> TeamID? = { p in beforePlan.squads.first { $0.value.contains(p) }?.key }
            switch (teamOf(a), teamOf(b)) {
            case (nil, nil): throw reject(.unknownPlayer(a))
            case let (ta?, tb?) where ta != tb: throw reject(.swapAcrossTeams(a, b))
            default: break
            }
        }

        var candidate = self
        candidate.events.append(.correction(correction))
        let plan = try candidate.plan()
        var reducer = Reducer(config: config, plan: plan)
        let target = correction.edit.target
        for step in plan.steps {
            let pre = reducer
            do {
                try reducer.apply(step)
            } catch let error as ScoringError {
                throw reject(Self.classify(error, step: step, pre: pre, target: target))
            }
        }
        let after = reducer.snapshot()

        // Nothing recorded can move between overs: a finished over keeps its deliveries.
        for k in 0..<min(before.innings.count, after.innings.count) {
            let was = before.innings[k].overs, now = after.innings[k].overs
            for j in was.indices where was[j].isComplete {
                guard j < now.count, now[j].isComplete, now[j].balls.count == was[j].balls.count else {
                    throw reject(.overLengthChanged(innings: k + 1, over: j + 1))
                }
            }
        }

        if after == before, plan.squads == beforePlan.squads, plan.steps.map(\.event) == beforePlan.steps.map(\.event),
           Self.bowlers(of: after) == Self.bowlers(of: before) {
            throw reject(.noChange)
        }
    }

    /// Who bowled each over (a whole-over change with the same bowler is no change).
    private static func bowlers(of state: MatchState) -> [[PlayerID]] {
        state.innings.map { $0.overs.map(\.bowler) }
    }

    /// Turns the replay error of a correction's plan into a reason a scorer understands.
    static func classify(_ error: ScoringError, step: Step, pre: Reducer, target: Int?) -> CorrectionRejection {
        let isTarget = step.source == target
        switch error {
        case let .invalidCorrection(reason): return reason
        case let .bowlerCannotBowlConsecutiveOvers(p):
            let over = pre.innings.last.map(Reducer.nextOver) ?? 1
            return .consecutiveOvers(p, over: over)
        case let .bowlerOverLimit(p): return .overLimit(p)
        case let .invalidBall(message) where isTarget: return .invalidBall(message)
        case let .playerAlreadyOut(p): return .playerAlreadyOut(p)
        case let .unknownPlayer(p): return .unknownPlayer(p)
        default: break
        }
        if case .startInnings = step.event {
            if let live = pre.liveInnings { return .inningsWouldNotEnd(innings: live + 1) }
        } else if let last = pre.innings.indices.last, pre.innings[last].state.isComplete, pre.liveInnings == nil {
            return .inningsWouldEnd(innings: last + 1, reason: pre.endReason(last), atOvers: pre.innings[last].state.oversText)
        }
        if let i = pre.liveInnings, case .ball = step.event {
            if pre.innings[i].needsBatter { return .newBatterNeeded }
            if pre.innings[i].needsBowler { return .overLengthChanged(innings: i + 1, over: pre.innings[i].state.overs.count) }
        }
        return .laterEventInvalid(event: step.source, code: error.code)
    }

    // MARK: Change log

    /// Every correction, oldest first, described as what went from what to what.
    public func changeLog() -> [ChangeLogEntry] {
        corrections.map { index, correction in
            let before = Match(self, prefix: index), after = Match(self, prefix: index + 1)
            return ChangeLogEntry(eventIndex: index, correction: correction,
                                  title: before.title(of: correction.edit),
                                  changes: Self.changes(correction.edit, before: before, after: after))
        }
    }

    private func title(of edit: CorrectionEdit) -> String {
        switch edit {
        case let .ball(target, _, _, _, _):
            guard let d = delivery(at: target) else { return "Ball edited" }
            let inningsNote = ((try? state())?.innings.count ?? 1) > 1 ? "Innings \(d.innings + 1), ball" : "Ball"
            return "\(inningsNote) \(d.label) edited"
        case let .overBowler(innings, overs, _):
            let inn = ((try? state())?.innings.count ?? 1) > 1 ? " (innings \(innings))" : ""
            return "Bowler changed for \(Self.oversPhrase(overs))\(inn)"
        case .swapPlayers:
            return "Players swapped"
        }
    }

    private static func changes(_ edit: CorrectionEdit, before: Match, after: Match) -> [ChangeLogEntry.Change] {
        typealias Change = ChangeLogEntry.Change
        var out: [Change] = []
        let name = after.name(of:)
        switch edit {
        case let .ball(target, _, _, _, _):
            if let was = before.delivery(at: target), let now = after.delivery(at: target) {
                var wasBall = was.ball, nowBall = now.ball
                wasBall.shot = nil
                nowBall.shot = nil
                if wasBall.withoutWicket != nowBall.withoutWicket {
                    out.append(Change(what: "Ball", from: was.ball.summary, to: now.ball.summary))
                }
                if was.ball.wicket != now.ball.wicket {
                    out.append(Change(what: "Dismissal", from: dismissal(was.ball.wicket, name), to: dismissal(now.ball.wicket, name)))
                }
                if was.striker != now.striker { out.append(Change(what: "Batter", from: name(was.striker), to: name(now.striker))) }
                if was.bowler != now.bowler {
                    out.append(Change(what: "Bowler", from: was.bowler.map(name) ?? "—", to: now.bowler.map(name) ?? "—"))
                }
            }
        case let .overBowler(innings, numbers, bowler):
            let overs = (try? before.state())?.innings[safe: innings - 1]?.overs.filter { numbers.contains($0.number) } ?? []
            var seen: [PlayerID] = []
            for o in overs where !seen.contains(o.bowler) { seen.append(o.bowler) }
            out.append(Change(what: "Bowler", from: seen.isEmpty ? "—" : seen.map(name).joined(separator: ", "), to: name(bowler)))
        case let .swapPlayers(a, b):
            let aPlayed = before.appears(a), bPlayed = before.appears(b)
            out.append(Change(what: "Player", from: name(a), to: name(b)))
            if aPlayed && bPlayed { out.append(Change(what: "Player", from: name(b), to: name(a))) }
        }
        // What the change did to the score and the result.
        if let s0 = try? before.state(), let s1 = try? after.state() {
            for (k, pair) in zip(s0.innings, s1.innings).enumerated() where pair.0.runs != pair.1.runs || pair.0.wickets != pair.1.wickets {
                let team = after.team(pair.1.battingTeam)?.shortName ?? pair.1.battingTeam.rawValue
                out.append(Change(what: s1.innings.count > 1 ? "Score, innings \(k + 1)" : "Score",
                                  from: "\(team) \(pair.0.runs)-\(pair.0.wickets)", to: "\(team) \(pair.1.runs)-\(pair.1.wickets)"))
            }
            let r0 = s0.result?.text(teams: after.currentTeams) ?? "In progress"
            let r1 = s1.result?.text(teams: after.currentTeams) ?? "In progress"
            if r0 != r1 { out.append(Change(what: "Result", from: r0, to: r1)) }
        }
        return out
    }

    /// "over 6", "overs 6 and 8", "overs 6–8", "overs 2, 4 and 7".
    public static func oversPhrase(_ overs: [Int]) -> String {
        let sorted = Array(Set(overs)).sorted()
        guard let first = sorted.first, let last = sorted.last else { return "no overs" }
        if sorted.count == 1 { return "over \(first)" }
        if sorted.count > 2 && last - first == sorted.count - 1 { return "overs \(first)–\(last)" }
        let head = sorted.dropLast().map(String.init).joined(separator: ", ")
        return "overs \(head) and \(last)"
    }

    /// The overs of an innings (1-based) whose balls `bowler` bowled, within `range`: what an
    /// "overs 6–8 went to the wrong bowler" fix should move.
    public func overs(bowledBy bowler: PlayerID, innings: Int, in range: ClosedRange<Int>? = nil) -> [Int] {
        let bowled = Set(deliveries().filter { $0.innings == innings - 1 && $0.bowler == bowler && !$0.ball.isRetirement }.map(\.over))
        return bowled.filter { range?.contains($0) ?? true }.sorted()
    }

    private static func dismissal(_ w: Wicket?, _ name: (PlayerID) -> String) -> String {
        guard let w else { return "Not out" }
        var text = "\(name(w.batter)) \(w.kind.plainName.lowercased())"
        if let f = w.fielder { text += " (\(name(f)))" }
        return text
    }

    /// Whether `player` shows up anywhere in the match (squads or events, after corrections).
    func appears(_ player: PlayerID) -> Bool {
        if currentTeams.contains(where: { $0.playerIDs.contains(player) }) { return true }
        guard let plan = try? plan() else { return false }
        return plan.steps.contains { step in
            var found = false
            _ = step.mapped { if $0 == player { found = true }; return $0 }
            return found
        }
    }
}

extension BallEvent {
    /// The ball without its dismissal (to compare the runs part of two balls).
    var withoutWicket: BallEvent {
        var b = self
        b.wicket = nil
        return b
    }

    /// Plain words for the change log: "dot ball", "1 run", "four", "wide + 2", "no ball + 4",
    /// "2 byes", "wicket", "1 run, off the side wall".
    public var summary: String {
        var parts: [String] = []
        switch extra {
        case .wide?: parts.append(extraRuns > 0 ? "wide + \(extraRuns)" : "wide")
        case .noBall?:
            let runs = batRuns + extraRuns
            parts.append(runs > 0 ? "no ball + \(runs)" : "no ball")
        case .bye?: parts.append("\(extraRuns) \(extraRuns == 1 ? "bye" : "byes")")
        case .legBye?: parts.append("\(extraRuns) \(extraRuns == 1 ? "leg bye" : "leg byes")")
        case nil:
            if isBoundary { parts.append(batRuns == 6 ? "six" : "four") }
            else if batRuns > 0 { parts.append("\(batRuns) \(batRuns == 1 ? "run" : "runs")") }
            else if wicket == nil { parts.append("dot ball") }
        }
        if let wicket { parts.append(wicket.kind == .retiredOut ? "retired out" : "wicket (\(wicket.kind.plainName.lowercased()))") }
        if let wall { parts.append("off the \(wall.name)") }
        return parts.joined(separator: ", ")
    }
}

extension DismissalKind {
    /// "Bowled", "Caught", "LBW", "Run out"…
    public var plainName: String {
        switch self {
        case .bowled: "Bowled"
        case .caught: "Caught"
        case .lbw: "LBW"
        case .runOut: "Run out"
        case .stumped: "Stumped"
        case .hitWicket: "Hit wicket"
        case .retiredOut: "Retired out"
        case .obstructingField: "Obstructing the field"
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
