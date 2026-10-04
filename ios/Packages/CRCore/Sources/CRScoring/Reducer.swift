import Foundation

/// The pure reducer behind `Match.state()`: applies events one at a time, validating each
/// against the state so far (docs/SCORING.md §4). Android ports this file's logic 1:1.
struct Reducer {
    let config: MatchConfig
    let squads: [TeamID: [PlayerID]]
    /// Whole-over bowler corrections (see `ReplayPlan`).
    let overBowlers: [OverKey: OverBowler]
    private(set) var toss: (winner: TeamID, decision: TossDecision)?
    private(set) var innings: [InningsBuilder] = []
    private(set) var result: MatchResult?
    /// Index of the recorded event being applied (`Int.max` for a new event being recorded),
    /// so whole-over corrections only touch events recorded before them.
    private var source = Int.max
    /// When set, every delivery and retirement is logged with who faced and who bowled.
    var trace: [Delivery]?

    /// A match with no corrections applied (their steps must go through `ReplayPlan`).
    init(match: Match) {
        var squads: [TeamID: [PlayerID]] = [:]
        for team in match.teams where squads[team.id] == nil { squads[team.id] = team.playerIDs }
        self.init(config: match.config, squads: squads, overBowlers: [:])
    }

    init(config: MatchConfig, plan: ReplayPlan) {
        self.init(config: config, squads: plan.squads, overBowlers: plan.overBowlers)
    }

    init(config: MatchConfig, squads: [TeamID: [PlayerID]], overBowlers: [OverKey: OverBowler]) {
        self.config = config
        self.squads = squads
        self.overBowlers = overBowlers
        self.rules = config.houseRules ?? HouseRules()
    }

    private var bpo: Int { config.ballsPerOver }
    /// House rules (v0.4); all defaults for a standard match.
    let rules: HouseRules
    /// Wickets that end the innings: `playersPerSide - 1`, or every batter with last man standing.
    private var allOutAt: Int { config.playersPerSide - (rules.lastManStanding ? 0 : 1) }

    /// Whether a delivery counts as one of the over's balls: a legal ball, or a no-ball the
    /// house rules don't re-bowl.
    private func counts(_ ball: BallEvent) -> Bool {
        ball.isLegal || (ball.extra == .noBall && !rules.rebowlNoBalls)
    }

    /// Index of the innings in progress, if any.
    private var liveIndex: Int? {
        guard let last = innings.indices.last, !innings[last].state.isComplete else { return nil }
        return last
    }

    private func other(_ team: TeamID) -> TeamID { team == config.teamA ? config.teamB : config.teamA }

    /// The innings in progress, if any (for classifying rejected corrections).
    var liveInnings: Int? { liveIndex }

    /// The number of the over the next ball belongs to (1-based).
    static func nextOver(_ inn: InningsBuilder) -> Int {
        (inn.state.overs.last?.isComplete ?? true) ? inn.state.overs.count + 1 : inn.state.overs.count
    }

    /// The corrected bowler for an over, when a whole-over correction covers the event being applied.
    private func correctedBowler(innings i: Int, over: Int) -> PlayerID? {
        guard let o = overBowlers[OverKey(innings: i, over: over)], source < o.before else { return nil }
        return o.bowler
    }

    /// Why innings `i` closed.
    func endReason(_ i: Int) -> CorrectionRejection.InningsEnd {
        let inn = innings[i], s = inn.state
        if s.wickets >= allOutAt { return .allOut }
        if let target = s.target, s.runs >= target { return .targetReached }
        if s.legalBalls >= s.maxLegalBalls { return .oversUsed }
        if inn.endedEarly { return .declared }
        return .noBatters
    }

    // MARK: Apply a planned step (corrections)

    /// Applies one step of a `ReplayPlan`: the event, plus a ball correction's striker, bowler
    /// (this ball only) and new batter.
    mutating func apply(_ step: Step) throws {
        source = step.source
        defer { source = .max }
        guard case let .ball(ball) = step.event else {
            try apply(step.event)
            return
        }
        if result != nil { throw ScoringError.matchOver }
        guard let i = liveIndex, !innings[i].needsBatter else { throw ScoringError.notExpected(step.event) }
        if ball.isRetirement {
            log(ball, step: step, in: i, striker: ball.wicket!.batter, bowler: innings[i].bowler)
            try apply(step.event)
        } else {
            guard !innings[i].needsBowler, let current = innings[i].bowler else { throw ScoringError.notExpected(step.event) }
            var restore: PlayerID?
            if let want = step.bowler, want != current {
                try checkBowlerForOneBall(want, in: innings[i])
                innings[i].bowler = want
                restore = current
            }
            var swapped = false
            if let facing = step.striker, facing != innings[i].striker {
                guard facing == innings[i].nonStriker else { throw ScoringError.invalidCorrection(.playerNotBatting(facing)) }
                innings[i].swapEnds()
                swapped = true
            }
            if let striker = innings[i].striker {
                log(ball, step: step, in: i, striker: striker, bowler: innings[i].bowler)
            }
            try apply(step.event)
            if liveIndex == i {
                // Put the batters back at the ends they were recorded at, and the recorded
                // bowler back for the rest of the over.
                if swapped != step.keepEnds { innings[i].swapEnds() }
                if let restore, innings[i].bowler != nil, !innings[i].needsBowler { innings[i].bowler = restore }
            }
        }
        if let newBatter = step.newBatter, liveIndex == i, innings[i].needsBatter {
            try apply(.newBatter(newBatter))
        }
    }

    private mutating func log(_ ball: BallEvent, step: Step, in i: Int, striker: PlayerID, bowler: PlayerID?) {
        guard trace != nil else { return }
        let inn = innings[i]
        let legal = inn.state.legalBalls, bpo = max(1, config.ballsPerOver)
        let over = legal / bpo + 1
        let overEdited = overBowlers[OverKey(innings: i, over: over)].map { step.source < $0.before } ?? false
        trace!.append(Delivery(eventIndex: step.source, innings: i, over: over, label: "\(legal / bpo).\(legal % bpo + 1)",
                               ball: ball, striker: striker, nonStriker: striker == inn.striker ? inn.nonStriker : inn.striker,
                               bowler: bowler, isEdited: step.edited || overEdited))
    }

    // MARK: Apply

    mutating func apply(_ event: MatchEvent) throws {
        if result != nil { throw ScoringError.matchOver }
        switch event {
        case let .toss(winner, decision):
            guard toss == nil, innings.isEmpty, winner == config.teamA || winner == config.teamB else {
                throw ScoringError.notExpected(event)
            }
            toss = (winner, decision)

        case let .startInnings(batting, striker, nonStriker, bowler):
            try startInnings(event, batting: batting, striker: striker, nonStriker: nonStriker, bowler: bowler)

        case let .ball(ball):
            guard let i = liveIndex, !innings[i].needsBatter else { throw ScoringError.notExpected(event) }
            if ball.isRetirement {
                try validate(ball, in: innings[i])
                retireOut(ball.wicket!, in: i)
            } else {
                guard !innings[i].needsBowler, innings[i].bowler != nil else { throw ScoringError.notExpected(event) }
                try validate(ball, in: innings[i])
                deliver(ball, in: i)
            }
            closeIfOver(i)

        case let .newBatter(player):
            guard let i = liveIndex, innings[i].needsBatter else { throw ScoringError.notExpected(event) }
            guard innings[i].squad.contains(player) else { throw ScoringError.unknownPlayer(player) }
            if let line = innings[i].line(player) {
                // House rules: a batter retired at the cap may come back once everyone has batted.
                guard innings[i].canReturn(player) else {
                    throw line.isOut ? ScoringError.playerAlreadyOut(player) : ScoringError.notExpected(event)
                }
                innings[i].updateBatter(player) { $0.retiredAtCap = false }
                innings[i].returned.insert(player)
            } else {
                innings[i].addBatter(player)
            }
            if innings[i].striker == nil { innings[i].striker = player } else { innings[i].nonStriker = player }
            // Two ends can be empty at once (a wicket and a retirement off one ball).
            innings[i].needsBatter = innings[i].striker == nil || innings[i].nonStriker == nil
            closeIfOver(i)

        case let .newBowler(requested):
            guard let i = liveIndex, !innings[i].needsBatter else { throw ScoringError.notExpected(event) }
            // A whole-over correction supersedes the bowler recorded for that over.
            let player = correctedBowler(innings: i, over: Self.nextOver(innings[i])) ?? requested
            if !innings[i].needsBowler {
                // Mid-over change (injury) or correcting the choice before the over starts.
                guard let current = innings[i].bowler else { throw ScoringError.notExpected(event) }
                if current == player {
                    if player != requested { return }
                    throw ScoringError.notExpected(event)
                }
            }
            try checkBowler(player, in: innings[i])
            innings[i].bowler = player
            innings[i].needsBowler = false

        case let .retiredHurt(player):
            guard let i = liveIndex, !innings[i].needsBatter else { throw ScoringError.notExpected(event) }
            guard innings[i].squad.contains(player) else { throw ScoringError.unknownPlayer(player) }
            if innings[i].line(player)?.isOut == true { throw ScoringError.playerAlreadyOut(player) }
            guard innings[i].isAtCrease(player) else { throw ScoringError.notExpected(event) }
            innings[i].updateBatter(player) { $0.retiredHurt = true }
            innings[i].vacate(player)
            innings[i].needsBatter = true
            closeIfOver(i)

        case .swapStrike:
            guard let i = liveIndex, !innings[i].lastManStanding else { throw ScoringError.notExpected(event) }
            innings[i].swapEnds()

        case .endInnings:
            guard let i = liveIndex else { throw ScoringError.notExpected(event) }
            innings[i].endedEarly = true
            close(i)

        case .correction:
            // Corrections are applied by `ReplayPlan` before reducing, never reduced themselves.
            throw ScoringError.notExpected(event)
        }
    }

    private mutating func startInnings(_ event: MatchEvent, batting: TeamID, striker: PlayerID, nonStriker: PlayerID, bowler recorded: PlayerID) throws {
        let bowler = correctedBowler(innings: innings.count, over: 1) ?? recorded
        guard innings.count < 2, liveIndex == nil, batting == config.teamA || batting == config.teamB,
              config.teamA != config.teamB else { throw ScoringError.notExpected(event) }
        if let first = innings.first {
            guard batting == first.state.bowlingTeam else { throw ScoringError.notExpected(event) }
        } else if let toss {
            let expected = toss.decision == .bat ? toss.winner : other(toss.winner)
            guard batting == expected else { throw ScoringError.notExpected(event) }
        }
        let bowling = other(batting)
        let squad = squads[batting] ?? [], field = squads[bowling] ?? []
        guard squad.contains(striker) else { throw ScoringError.unknownPlayer(striker) }
        guard squad.contains(nonStriker) else { throw ScoringError.unknownPlayer(nonStriker) }
        guard striker != nonStriker else { throw ScoringError.notExpected(event) }
        guard field.contains(bowler) else { throw ScoringError.unknownPlayer(bowler) }

        let state = InningsState(battingTeam: batting, bowlingTeam: bowling,
                                 target: innings.first.map { $0.state.runs + 1 },
                                 ballsPerOver: bpo, maxLegalBalls: config.ballsPerInnings)
        var builder = InningsBuilder(state: state, squad: squad, field: field)
        builder.retiredCanReturn = rules.retiredCanReturn
        try checkBowler(bowler, in: builder)
        builder.addBatter(striker)
        builder.addBatter(nonStriker)
        builder.striker = striker
        builder.nonStriker = nonStriker
        builder.bowler = bowler
        innings.append(builder)
    }

    // MARK: Validation

    private func checkBowler(_ player: PlayerID, in inn: InningsBuilder) throws {
        guard inn.field.contains(player) else { throw ScoringError.unknownPlayer(player) }
        // Law 11 / MCC 17.8: nobody bowls two consecutive overs, or parts of them.
        guard !inn.previousOverBowlers.contains(player) else { throw ScoringError.bowlerCannotBowlConsecutiveOvers(player) }
        guard !exceedsLimit(player, in: inn) else { throw ScoringError.bowlerOverLimit(player) }
    }

    /// A ball correction's bowler for one ball: in the field, didn't bowl the previous over,
    /// and has a ball left under the limit.
    private func checkBowlerForOneBall(_ player: PlayerID, in inn: InningsBuilder) throws {
        guard inn.field.contains(player) else { throw ScoringError.unknownPlayer(player) }
        guard !inn.previousOverBowlers.contains(player) else { throw ScoringError.bowlerCannotBowlConsecutiveOvers(player) }
        if let maxOvers = config.maxOversPerBowler, (inn.bowlerLine(player)?.legalBalls ?? 0) + 1 > maxOvers * bpo {
            throw ScoringError.bowlerOverLimit(player)
        }
    }

    /// Would bowling the rest of the current over take `player` past `maxOversPerBowler`?
    private func exceedsLimit(_ player: PlayerID, in inn: InningsBuilder) -> Bool {
        guard let maxOvers = config.maxOversPerBowler else { return false }
        let bowled = inn.bowlerLine(player)?.legalBalls ?? 0
        let rest = bpo - inn.state.legalBalls % bpo
        return bowled + rest > maxOvers * bpo
    }

    private func validate(_ ball: BallEvent, in inn: InningsBuilder) throws {
        guard ball.batRuns >= 0, ball.extraRuns >= 0 else { throw ScoringError.invalidBall("Runs can't be negative") }
        switch ball.extra {
        case nil:
            guard ball.extraRuns == 0 else { throw ScoringError.invalidBall("Extra runs need an extra kind") }
        case .wide:
            guard ball.batRuns == 0 else { throw ScoringError.invalidBall("A wide can't have runs off the bat") }
        case .bye, .legBye:
            guard ball.batRuns == 0 else { throw ScoringError.invalidBall("Byes and leg byes can't have runs off the bat") }
        case .noBall:
            break
        }
        if ball.isBoundary, ball.batRuns != 4, ball.batRuns != 6 {
            throw ScoringError.invalidBall("A boundary off the bat is 4 or 6")
        }
        if let zone = ball.wall { try validateWall(zone, ball, in: inn) }
        if inn.freeHit, let w = ball.wicket, !ball.isRetirement, w.kind != .runOut, w.kind != .obstructingField {
            throw ScoringError.invalidBall("It's a free hit: only a run out can dismiss the batter")
        }
        guard let w = ball.wicket else { return }

        guard inn.squad.contains(w.batter) else { throw ScoringError.unknownPlayer(w.batter) }
        if inn.line(w.batter)?.isOut == true { throw ScoringError.playerAlreadyOut(w.batter) }
        guard inn.isAtCrease(w.batter) else { throw ScoringError.invalidBall("\(w.batter) isn't batting") }
        if let fielder = w.fielder, !inn.field.contains(fielder) { throw ScoringError.unknownPlayer(fielder) }
        if w.batter != inn.striker, !w.kind.canDismissNonStriker {
            throw ScoringError.invalidBall("The non-striker can't be out \(w.kind.rawValue)")
        }
        let noRuns = ball.batRuns == 0 && ball.extraRuns == 0 && !ball.isBoundary
        switch w.kind {
        case .retiredOut:
            guard noRuns, ball.extra == nil else {
                throw ScoringError.invalidBall("Retired out is recorded on its own, without runs or extras")
            }
        case .bowled, .caught, .lbw:
            guard ball.extra == nil else { throw ScoringError.invalidBall("Can't be \(w.kind.rawValue) off a \(ball.extra!.rawValue)") }
            guard noRuns else { throw ScoringError.invalidBall("No runs count when \(w.kind.rawValue)") }
        case .stumped, .hitWicket:
            guard ball.extra == nil || ball.extra == .wide else {
                throw ScoringError.invalidBall("Can't be \(w.kind.rawValue) off a \(ball.extra!.rawValue)")
            }
            guard noRuns else { throw ScoringError.invalidBall("No runs count when \(w.kind.rawValue)") }
        case .runOut, .obstructingField:
            guard !ball.isBoundary else { throw ScoringError.invalidBall("Can't be \(w.kind.rawValue) off a boundary") }
        }
    }

    /// House rules: a wall or roof hit scores the match's fixed runs off the bat, or is out
    /// caught (not out off a no-ball or on a free hit, and then worth nothing).
    private func validateWall(_ zone: WallZone, _ ball: BallEvent, in inn: InningsBuilder) throws {
        guard let rule = rules.wall(zone) else { throw ScoringError.invalidBall("This match has no rule for the \(zone.name)") }
        guard ball.extra == nil || ball.extra == .noBall else {
            throw ScoringError.invalidBall("A \(ball.extra!.rawValue) can't be a \(zone.name) hit")
        }
        guard !ball.isBoundary, ball.extraRuns == 0 else {
            throw ScoringError.invalidBall("A \(zone.name) hit scores its fixed runs only")
        }
        if rule.out, ball.extra == nil, !inn.freeHit {
            guard let w = ball.wicket, w.kind == .caught, w.batter == inn.striker, ball.batRuns == 0 else {
                throw ScoringError.invalidBall("Hitting the \(zone.name) is out caught in this match")
            }
        } else {
            guard ball.wicket == nil else { throw ScoringError.invalidBall("A \(zone.name) hit can't be out here") }
            let worth = rule.out ? 0 : rule.runs
            guard ball.batRuns == worth else {
                throw ScoringError.invalidBall("The \(zone.name) is worth \(worth) \(worth == 1 ? "run" : "runs") in this match")
            }
        }
    }

    // MARK: Laws

    private mutating func deliver(_ ball: BallEvent, in i: Int) {
        var inn = innings[i]
        defer { innings[i] = inn }
        let bowler = inn.bowler!
        let facer = inn.striker!
        let counted = counts(ball)
        let isWide = ball.extra == .wide, isNoBall = ball.extra == .noBall
        let penalty = isWide ? config.wideRuns : isNoBall ? config.noBallRuns : 0
        let total = ball.batRuns + ball.extraRuns + penalty

        if inn.state.overs.last?.isComplete ?? true {
            inn.state.overs.append(OverSummary(number: inn.state.overs.count + 1, bowler: bowler))
        }
        let o = inn.state.overs.count - 1
        inn.currentOverBowlers.insert(bowler)
        inn.state.runs += total

        // Laws 2-4: extras.
        switch ball.extra {
        case .wide: inn.state.extras.wides += penalty + ball.extraRuns
        case .noBall: inn.state.extras.noBalls += penalty; inn.state.extras.byes += ball.extraRuns
        case .bye: inn.state.extras.byes += ball.extraRuns
        case .legBye: inn.state.extras.legByes += ball.extraRuns
        case nil: break
        }

        // Laws 3-5: the striker faces every ball except a wide.
        inn.updateBatter(inn.striker!) { line in
            line.runs += ball.batRuns
            if !isWide { line.balls += 1 }
            if ball.isBoundary && ball.batRuns == 4 { line.fours += 1 }
            if ball.isBoundary && ball.batRuns == 6 { line.sixes += 1 }
        }

        // Bowler: bat runs, wides and the no-ball penalty. Byes/leg byes (also off a no-ball) aren't charged.
        let conceded = ball.batRuns + (isWide ? penalty + ball.extraRuns : 0) + (isNoBall ? penalty : 0)
        inn.updateBowler(bowler, ballsPerOver: bpo) { line in
            line.runsConceded += conceded
            if counted { line.legalBalls += 1 }
            if isWide { line.wides += 1 }
            if isNoBall { line.noBalls += 1 }
        }
        inn.currentOverConceded += conceded
        if counted {
            inn.state.legalBalls += 1
            inn.state.overs[o].legalBalls += 1
        }
        inn.state.overs[o].runs += total
        inn.state.overs[o].balls.append(ball)

        // Law 6: odd runs actually run swap the batters.
        if ball.runsRun % 2 == 1 { inn.swapEnds() }

        // Laws 7-9, 14: the dismissed batter's end is vacated for the new batter.
        if let w = ball.wicket {
            inn.dismiss(w, creditedTo: w.kind.creditsBowler ? bowler : nil)
            inn.state.overs[o].wickets += 1
        }

        // House rules: retire not out at the cap, when someone else can come in and the innings
        // goes on. A batter who came back bats on.
        if let cap = rules.retireAt, !inn.lastManStanding, inn.isAtCrease(facer), !inn.returned.contains(facer),
           let line = inn.line(facer), line.runs >= cap, inn.state.wickets < config.playersPerSide - 1,
           !inn.freshYetToBat.isEmpty, inn.state.legalBalls < inn.state.maxLegalBalls,
           !(inn.state.target.map { inn.state.runs >= $0 } ?? false) {
            inn.updateBatter(facer) { $0.retiredAtCap = true }
            inn.vacate(facer)
            inn.needsBatter = true
        }

        // House rules: the ball after a no-ball is a free hit; a wide keeps it for the next ball.
        if rules.freeHit {
            if isNoBall { inn.freeHit = true } else if !isWide { inn.freeHit = false }
        }

        // Laws 1, 6, 12: end of over.
        if counted && inn.state.legalBalls % bpo == 0 {
            inn.state.overs[o].isComplete = true
            if inn.currentOverBowlers.count == 1, inn.currentOverConceded == 0 {
                inn.updateBowler(bowler, ballsPerOver: bpo) { $0.maidens += 1 }
            }
            inn.swapEnds()
            inn.previousOverBowlers = inn.currentOverBowlers
            inn.currentOverBowlers = []
            inn.currentOverConceded = 0
            inn.bowler = nil
            inn.needsBowler = true
        }
    }

    /// A `.retiredOut` wicket: a dead-ball dismissal that is not a delivery.
    private mutating func retireOut(_ wicket: Wicket, in i: Int) {
        innings[i].dismiss(wicket, creditedTo: nil)
    }

    /// Law 10.
    private mutating func closeIfOver(_ i: Int) {
        settleLastManStanding(i)
        let inn = innings[i]
        let s = inn.state
        let allOut = s.wickets >= allOutAt
        let oversDone = s.legalBalls >= s.maxLegalBalls
        let targetReached = s.target.map { s.runs >= $0 } ?? false
        let noOneLeft = inn.needsBatter && inn.yetToBat.isEmpty
        if allOut || oversDone || targetReached || noOneLeft { close(i) }
    }

    /// House rules: when one batter is left at the crease and nobody can join them (every other
    /// wicket has fallen, or nobody is left to bat), they bat on alone and keep strike.
    private mutating func settleLastManStanding(_ i: Int) {
        guard rules.lastManStanding, innings[i].needsBatter, !innings[i].lastManStanding else { return }
        let inn = innings[i]
        let atCrease = [inn.striker, inn.nonStriker].compactMap { $0 }
        guard atCrease.count == 1, inn.state.wickets < allOutAt,
              inn.state.wickets >= config.playersPerSide - 1 || inn.yetToBat.isEmpty else { return }
        innings[i].striker = atCrease[0]
        innings[i].nonStriker = nil
        innings[i].needsBatter = false
        innings[i].lastManStanding = true
    }

    private mutating func close(_ i: Int) {
        innings[i].state.isComplete = true
        innings[i].needsBatter = false
        innings[i].needsBowler = false
        innings[i].striker = nil
        innings[i].nonStriker = nil
        innings[i].bowler = nil
        if i == 1 { result = decideResult() }
    }

    /// Law 13.
    private func decideResult() -> MatchResult {
        let first = innings[0].state, second = innings[1].state
        let target = second.target ?? first.runs + 1
        if second.runs >= target {
            return .wonByWickets(team: second.battingTeam, wickets: max(0, allOutAt - second.wickets),
                                 ballsRemaining: second.ballsRemaining)
        }
        if innings[1].endedEarly { return .noResult }
        if second.runs == target - 1 { return .tie }
        return .won(team: first.battingTeam, byRuns: target - 1 - second.runs)
    }

    // MARK: Output

    func snapshot() -> MatchState {
        var out = MatchState()
        out.innings = innings.map(\.output)
        out.result = result
        if result != nil {
            out.prompt = .matchOver
        } else if let i = liveIndex {
            let inn = innings[i]
            out.striker = inn.striker
            out.nonStriker = inn.nonStriker
            out.bowler = inn.bowler
            out.prompt = inn.needsBatter ? .newBatter : inn.needsBowler ? .newBowler : nil
            out.yetToBat = inn.yetToBat
            out.isFreeHit = inn.freeHit
            out.lastManStanding = inn.lastManStanding
            out.eligibleBowlers = inn.field.filter { p in
                p != inn.bowler && !inn.previousOverBowlers.contains(p) && !exceedsLimit(p, in: inn)
            }
        } else {
            out.prompt = innings.isEmpty && toss == nil ? .toss : .openers
            // Squads for the openers picker.
            let batting: TeamID? = innings.first.map(\.state.bowlingTeam)
                ?? toss.map { $0.decision == .bat ? $0.winner : other($0.winner) }
            if let batting {
                out.yetToBat = squads[batting] ?? []
                out.eligibleBowlers = squads[other(batting)] ?? []
            }
        }
        return out
    }
}

/// Mutable working state of one innings.
struct InningsBuilder {
    var state: InningsState
    let squad: [PlayerID]
    let field: [PlayerID]
    private var battingIndex: [PlayerID: Int] = [:]
    private var bowlingIndex: [PlayerID: Int] = [:]
    var striker: PlayerID?
    var nonStriker: PlayerID?
    var bowler: PlayerID?
    var needsBatter = false
    var needsBowler = false
    var previousOverBowlers: Set<PlayerID> = []
    var currentOverBowlers: Set<PlayerID> = []
    var currentOverConceded = 0
    var endedEarly = false
    /// House rules: the next delivery is a free hit.
    var freeHit = false
    /// House rules: one batter bats alone (no non-striker) and keeps strike.
    var lastManStanding = false
    /// House rules: retired batters may come back once everyone else has batted.
    var retiredCanReturn = false
    /// Batters who came back after retiring at the cap (they don't retire again).
    var returned: Set<PlayerID> = []

    init(state: InningsState, squad: [PlayerID], field: [PlayerID]) {
        self.state = state
        self.squad = squad
        self.field = field
    }

    func line(_ p: PlayerID) -> BatterLine? { battingIndex[p].map { state.batting[$0] } }
    func bowlerLine(_ p: PlayerID) -> BowlerLine? { bowlingIndex[p].map { state.bowling[$0] } }
    func isAtCrease(_ p: PlayerID) -> Bool { p == striker || p == nonStriker }
    /// Players who haven't batted, in squad order.
    var freshYetToBat: [PlayerID] { squad.filter { battingIndex[$0] == nil } }

    /// Who can come in next: players who haven't batted, then (house rules, once there are none)
    /// batters retired at the cap, in batting order.
    var yetToBat: [PlayerID] {
        let fresh = freshYetToBat
        guard fresh.isEmpty, retiredCanReturn else { return fresh }
        return state.batting.filter { $0.retiredAtCap && !isAtCrease($0.player) }.map(\.player)
    }

    /// A batter retired at the cap may return when nobody fresh is left to bat.
    func canReturn(_ p: PlayerID) -> Bool {
        retiredCanReturn && line(p)?.retiredAtCap == true && !isAtCrease(p) && freshYetToBat.isEmpty
    }

    mutating func addBatter(_ p: PlayerID) {
        battingIndex[p] = state.batting.count
        state.batting.append(BatterLine(player: p))
    }

    mutating func updateBatter(_ p: PlayerID, _ change: (inout BatterLine) -> Void) {
        if let i = battingIndex[p] { change(&state.batting[i]) }
    }

    mutating func updateBowler(_ p: PlayerID, ballsPerOver: Int, _ change: (inout BowlerLine) -> Void) {
        if bowlingIndex[p] == nil {
            bowlingIndex[p] = state.bowling.count
            state.bowling.append(BowlerLine(player: p, ballsPerOver: ballsPerOver))
        }
        change(&state.bowling[bowlingIndex[p]!])
    }

    /// The batters change ends. A last man standing has no partner and keeps strike.
    mutating func swapEnds() {
        guard !lastManStanding else { return }
        (striker, nonStriker) = (nonStriker, striker)
    }

    mutating func vacate(_ p: PlayerID) {
        if striker == p { striker = nil } else if nonStriker == p { nonStriker = nil }
    }

    mutating func dismiss(_ w: Wicket, creditedTo bowler: PlayerID?) {
        state.wickets += 1
        updateBatter(w.batter) { line in
            line.dismissal = w
            line.dismissedBy = bowler
        }
        if let bowler { updateBowler(bowler, ballsPerOver: state.ballsPerOver) { $0.wickets += 1 } }
        state.fallOfWickets.append(FallOfWicket(wicketNumber: state.wickets, runs: state.runs,
                                                ballsIntoInnings: state.legalBalls, batter: w.batter))
        vacate(w.batter)
        needsBatter = true
    }

    /// The scorecard view; the current bowler is listed even before their first ball.
    var output: InningsState {
        var out = state
        if let bowler, bowlingIndex[bowler] == nil {
            out.bowling.append(BowlerLine(player: bowler, ballsPerOver: state.ballsPerOver))
        }
        return out
    }
}
