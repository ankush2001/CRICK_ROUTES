import SwiftUI
import CRScoring
import CRDesign

/// New match in one screen: teams (or Quick match), format, toss and openers, all with
/// defaults so "Start scoring" works straight away. A format preset (Standard, Box cricket,
/// Gully, Custom) fills in sensible rules, and every one stays editable (Cycle 2 #6). Records the toss and the first
/// innings' openers through the engine, then hands the match to the scoring screen.
struct MatchSetupScreen: View {
    let onStart: (String) -> Void

    @Environment(AppEnvironment.self) private var env

    @State private var quick = true
    @State private var didPickMode = false
    @State private var homeName = "Home XI"
    @State private var awayName = "Away XI"
    @State private var teamA: TeamID?
    @State private var teamB: TeamID?
    /// The preset the rules came from (Cycle 2 #6). Standard = as before house rules.
    @State private var preset: MatchFormat = .standard
    @State private var format: Format = .t20
    @State private var customOvers = 8
    @State private var playersPerSide = 11
    @State private var limitBowlers = true
    @State private var customLimit: Int?
    @State private var ballsPerOver = 6
    @State private var wideRuns = 1
    @State private var noBallRuns = 1
    @State private var rules = HouseRules()
    @State private var tossWinnerIsA = true
    @State private var decision: TossDecision = .bat
    @State private var striker: PlayerID?
    @State private var nonStriker: PlayerID?
    @State private var bowler: PlayerID?
    @State private var error: String?
    /// Makes the IDs of teams and players created here unique.
    @State private var token = String(UUID().uuidString.prefix(8)).lowercased()

    enum Format: String, CaseIterable, Identifiable {
        case t10 = "T10", t20 = "T20", custom = "Other"
        var id: String { rawValue }
    }

    var body: some View {
        let a = side(isA: true), b = side(isA: false)
        let batting = battingIsA ? a : b, bowling = battingIsA ? b : a
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                teamsSection(a, b)
                formatSection(bowling: bowling)
                if preset != .standard { houseRulesSection }
                tossSection(a, b)
                openersSection(batting: batting, bowling: bowling)
                if let error { ScoringMessageBanner(text: error) }
            }
            .padding(CRSpacing.m)
            .padding(.bottom, CRSpacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(CRColor.background)
        .navigationTitle("New match")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            Button { start(a, b) } label: { Label("Start scoring", systemImage: "play.fill") }
                .buttonStyle(CRPrimaryButtonStyle())
                .accessibilityIdentifier("matchSetup.start")
                .disabled(!canStart(a, b))
                .opacity(canStart(a, b) ? 1 : 0.5)
                .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.s)
                .background(CRColor.background.opacity(0.94))
        }
        .onAppear {
            guard !didPickMode else { return }
            didPickMode = true
            let teams = env.scoring.teams
            if teams.count >= 2 {
                quick = false
                teamA = teams[0].id
                teamB = teams[1].id
                playersPerSide = defaultPlayers(teams[0], teams[1])
            }
        }
    }

    // MARK: Sections

    private func teamsSection(_ a: DraftSide, _ b: DraftSide) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Teams")
            if env.scoring.teams.count >= 2 {
                CRFitRow {
                    CRChip("Quick match", isOn: quick, systemImage: "bolt.fill") { quick = true }
                        .accessibilityIdentifier("matchSetup.quick")
                    CRChip("My teams", isOn: !quick, systemImage: "person.3.fill") { quick = false }
                }
            }
            if quick {
                nameField("Home team", text: $homeName, color: a.team.color)
                nameField("Away team", text: $awayName, color: b.team.color)
                if a.isNewTeam || b.isNewTeam {
                    Text("New players start as “\(Self.placeholder(team: a.team.name, number: 1))”, “\(Self.placeholder(team: b.team.name, number: 1))”… and are saved to Teams, so you can name them later.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                ForEach([a, b].filter { !$0.isNewTeam }, id: \.team.id) { side in
                    Label("Using your saved \(side.team.name) players.", systemImage: "person.3")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
            } else {
                teamMenu("Team 1", selection: $teamA, excluding: teamB)
                teamMenu("Team 2", selection: $teamB, excluding: teamA)
            }
            ForEach([a, b].filter { !$0.isNewTeam && !$0.added.isEmpty }, id: \.team.id) { side in
                Label("\(side.team.name) has \(side.players.count - side.added.count) players. \(side.added.count) numbered \(side.added.count == 1 ? "player" : "players") will be added so you can play now.",
                      systemImage: "person.badge.plus")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        }
        .crCard()
    }

    private func formatSection(bowling: DraftSide) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Format")
            CRFitRow {
                ForEach(MatchFormat.allCases) { f in
                    CRChip(f.title, isOn: preset == f) { apply(f) }
                        .accessibilityIdentifier("matchSetup.format.\(f.rawValue)")
                }
            }
            Divider().overlay(CRColor.surfaceStroke)
            CRMicroLabel("Overs")
            CRFitRow {
                ForEach(Format.allCases) { f in
                    CRChip(f.rawValue, isOn: format == f) { format = f }
                }
            }
            if format == .custom {
                Stepper(value: $customOvers, in: 1...50) {
                    row("Overs per side", "\(customOvers)")
                }
            }
            Divider().overlay(CRColor.surfaceStroke)
            Stepper(value: $playersPerSide, in: 2...11) {
                row("Players per side", "\(playersPerSide)")
            }
            Divider().overlay(CRColor.surfaceStroke)
            Toggle(isOn: $limitBowlers) {
                row("Limit overs per bowler", limitBowlers ? nil : "No limit")
            }
            .tint(CRColor.accent)
            if limitBowlers {
                let limit = bowlerLimit(bowlers: bowling.players.count) ?? 1
                Stepper(value: Binding(get: { limit }, set: { customLimit = $0 }), in: 1...max(1, overs)) {
                    row("Max overs each", "\(limit)")
                }
                if limit * bowling.players.count < overs {
                    Label("\(bowling.players.count) bowlers × \(limit) \(limit == 1 ? "over" : "overs") can't cover \(overs) overs.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(CRFont.caption).foregroundStyle(CRColor.warning)
                }
            }
        }
        .crCard()
    }

    /// Every house rule, editable whatever the preset filled in. Stats from these matches are
    /// kept apart from standard cricket.
    private var houseRulesSection: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("House rules")
            Stepper(value: $ballsPerOver, in: 2...10) { row("Balls per over", "\(ballsPerOver)") }
            Divider().overlay(CRColor.surfaceStroke)
            Toggle(isOn: $rules.lastManStanding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Last man standing").font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                    Text("The last batter bats on alone and keeps strike.").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
            }
            .tint(CRColor.accent)
            .accessibilityIdentifier("matchSetup.lastManStanding")
            Divider().overlay(CRColor.surfaceStroke)
            ForEach(WallZone.allCases) { zone in wallRow(zone) }
            Divider().overlay(CRColor.surfaceStroke)
            Stepper(value: $wideRuns, in: 0...5) { row("Runs per wide", "\(wideRuns)") }
            Stepper(value: $noBallRuns, in: 0...5) { row("Runs per no-ball", "\(noBallRuns)") }
            Toggle(isOn: $rules.rebowlNoBalls) { row("Re-bowl no-balls", nil) }
                .tint(CRColor.accent)
            Toggle(isOn: $rules.freeHit) { row("Free hit after a no-ball", nil) }
                .tint(CRColor.accent)
            Divider().overlay(CRColor.surfaceStroke)
            Toggle(isOn: Binding(get: { rules.retireAt != nil }, set: { rules.retireAt = $0 ? (rules.retireAt ?? 25) : nil })) {
                row("Retire at a score", rules.retireAt == nil ? "Off" : nil)
            }
            .tint(CRColor.accent)
            if let cap = rules.retireAt {
                Stepper(value: Binding(get: { cap }, set: { rules.retireAt = $0 }), in: 5...200, step: 5) {
                    row("Retire not out at", "\(cap) runs")
                }
                Toggle(isOn: $rules.retiredCanReturn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Can bat again").font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                        Text("Once everyone else has batted.").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                .tint(CRColor.accent)
            }
            Label("Stats from this match are kept apart from standard cricket. Pick “Box and house rules” or “All” in stats to see them.",
                  systemImage: "chart.bar.xaxis")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
        .crCard()
    }

    /// Off, fixed runs (+0 to +6) or out, for one wall or the roof.
    private func wallRow(_ zone: WallZone) -> some View {
        let off = -1, out = -2
        let value = Binding<Int>(
            get: { rules.wall(zone).map { $0.out ? out : $0.runs } ?? off },
            set: { rules.setWall(zone, $0 == off ? nil : $0 == out ? .out : .runs($0)) })
        return Picker(selection: value) {
            Text("No rule").tag(off)
            ForEach(0...6, id: \.self) { Text("+\($0) \($0 == 1 ? "run" : "runs")").tag($0) }
            Text("Out (caught)").tag(out)
        } label: {
            Text(zone.title).font(CRFont.body).foregroundStyle(CRColor.textPrimary)
        }
        .pickerStyle(.menu)
        .tint(CRColor.textSecondary)
        .accessibilityIdentifier("matchSetup.wall.\(zone.rawValue)")
    }

    private func tossSection(_ a: DraftSide, _ b: DraftSide) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Toss")
            Text("Who won the toss?").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            CRFitRow {
                CRChip(a.team.name, isOn: tossWinnerIsA) { tossWinnerIsA = true }
                CRChip(b.team.name, isOn: !tossWinnerIsA) { tossWinnerIsA = false }
            }
            Text("They chose to").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            CRFitRow {
                CRChip("Bat", isOn: decision == .bat, systemImage: "figure.cricket") { decision = .bat }
                CRChip("Bowl", isOn: decision == .bowl, systemImage: "cricket.ball") { decision = .bowl }
            }
            Text("\((battingIsA ? a : b).team.name) bat first.")
                .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
        }
        .crCard()
    }

    private func openersSection(batting: DraftSide, bowling: DraftSide) -> some View {
        let s = effective(striker, in: batting.players, fallback: 0)
        let ns = effective(nonStriker, in: batting.players, fallback: 1, avoiding: s)
        let bw = effective(bowler, in: bowling.players, fallback: bowling.players.count - 1)
        return VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Openers")
            PlayerMenu(title: "On strike", players: batting.players, selection: s) { picked in
                if picked == ns { nonStriker = s }
                striker = picked
            }
            PlayerMenu(title: "Non-striker", players: batting.players, selection: ns) { picked in
                if picked == s { striker = ns }
                nonStriker = picked
            }
            Divider().overlay(CRColor.surfaceStroke)
            PlayerMenu(title: "Opening bowler", players: bowling.players, selection: bw) { bowler = $0 }
        }
        .crCard()
    }

    // MARK: Pieces

    private func row(_ title: String, _ value: String?) -> some View {
        HStack {
            Text(title).font(CRFont.body).foregroundStyle(CRColor.textPrimary)
            Spacer()
            if let value { Text(value).crNumberFont(17).foregroundStyle(CRColor.textSecondary) }
        }
    }

    private func nameField(_ label: String, text: Binding<String>, color: Color) -> some View {
        HStack(spacing: CRSpacing.s) {
            Circle().fill(color).frame(width: 12, height: 12)
            TextField(label, text: text)
                .font(CRFont.headline)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
        }
        .padding(.horizontal, CRSpacing.s).frame(minHeight: 48)
        .background(CRColor.background.opacity(0.6), in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
        .accessibilityLabel(label)
    }

    private func teamMenu(_ label: String, selection: Binding<TeamID?>, excluding: TeamID?) -> some View {
        Menu {
            Picker(label, selection: selection) {
                ForEach(env.scoring.teams.filter { $0.id != excluding }) { team in
                    Text("\(team.name) (\(team.playerIDs.count))").tag(Optional(team.id))
                }
            }
        } label: {
            let team = selection.wrappedValue.flatMap(env.scoring.team)
            HStack(spacing: CRSpacing.s) {
                Circle().fill(team?.color ?? CRColor.textTertiary).frame(width: 12, height: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    Text(team?.name ?? "Choose a team").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            }
            .padding(.horizontal, CRSpacing.s).frame(minHeight: 52)
            .background(CRColor.background.opacity(0.6), in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
        }
        .onChange(of: selection.wrappedValue) { resetOpeners() }
    }

    // MARK: Model

    /// A side as it will be saved: the team, its squad and any players created here.
    struct DraftSide {
        var team: ScoringTeam
        var players: [ScoringPlayer]
        /// Players created by this setup (all of them for Quick match, top-ups otherwise).
        var added: [ScoringPlayer]
        var isNewTeam: Bool
    }

    private var overs: Int {
        switch format {
        case .t10: 10
        case .t20: 20
        case .custom: customOvers
        }
    }

    /// Default: a fifth of the overs rounded up (T20 → 4, T10 → 2), raised if needed so the
    /// fielding side's players can bowl every over.
    private func bowlerLimit(bowlers: Int) -> Int? {
        guard limitBowlers else { return nil }
        let fifth = Int((Double(overs) / 5).rounded(.up))
        let cover = Int((Double(overs) / Double(max(1, bowlers))).rounded(.up))
        return min(overs, customLimit ?? max(fifth, cover))
    }

    private var battingIsA: Bool { tossWinnerIsA == (decision == .bat) }

    /// Fills in a preset's defaults; every value stays editable afterwards. Custom keeps what's
    /// set and only opens the house rules.
    private func apply(_ f: MatchFormat) {
        preset = f
        guard f != .custom else { return }
        let p = f.preset
        switch p.oversPerInnings {
        case 20: format = .t20
        case 10: format = .t10
        default:
            format = .custom
            customOvers = p.oversPerInnings
        }
        playersPerSide = f == .standard ? defaultPlayers(side(isA: true).team, side(isA: false).team) : p.playersPerSide
        limitBowlers = p.maxOversPerBowler != nil
        customLimit = f == .standard ? nil : p.maxOversPerBowler
        ballsPerOver = p.ballsPerOver
        wideRuns = p.wideRuns
        noBallRuns = p.noBallRuns
        rules = p.houseRules ?? HouseRules()
    }

    private func side(isA: Bool) -> DraftSide {
        let tag = isA ? "a" : "b"
        if quick {
            let typed = (isA ? homeName : awayName).trimmingCharacters(in: .whitespaces)
            let name = typed.isEmpty ? (isA ? "Home XI" : "Away XI") : typed
            // Reuse a roster team of the same name, so repeat quick matches don't pile up teams.
            if let existing = env.scoring.teams.first(where: { $0.name == name }) {
                return rosterSide(existing, tag: tag)
            }
            let players = (1...playersPerSide).map {
                ScoringPlayer(id: PlayerID("p_\(token)_\(tag)\($0)"), name: Self.placeholder(team: name, number: $0))
            }
            let team = ScoringTeam(id: TeamID("t_\(token)_\(tag)"), name: name,
                                   shortName: Self.shortName(name, fallback: isA ? "HOM" : "AWY"),
                                   colorHex: isA ? "#F97316" : "#38BDF8", playerIDs: players.map(\.id))
            return DraftSide(team: team, players: players, added: players, isNewTeam: true)
        }
        guard let id = isA ? teamA : teamB, let team = env.scoring.team(id) else {
            return DraftSide(team: ScoringTeam(id: TeamID("none_\(tag)"), name: "Choose a team", shortName: "—",
                                               colorHex: "#8FA3B0", playerIDs: []),
                             players: [], added: [], isNewTeam: false)
        }
        return rosterSide(team, tag: tag)
    }

    /// A roster team, topped up with numbered players when it has fewer than `playersPerSide`.
    private func rosterSide(_ team: ScoringTeam, tag: String) -> DraftSide {
        var team = team
        let existing = env.scoring.players(in: team)
        let added = existing.count < playersPerSide
            ? (existing.count + 1...playersPerSide).map {
                ScoringPlayer(id: PlayerID("p_\(token)_\(tag)\($0)"), name: Self.placeholder(team: team.name, number: $0))
            }
            : []
        team.playerIDs = existing.map(\.id) + added.map(\.id)
        return DraftSide(team: team, players: existing + added, added: added, isNewTeam: false)
    }

    /// "Home 3" for Home XI: numbered, and never the same name on both sides of a scorecard.
    static func placeholder(team: String, number: Int) -> String {
        let word = team.split(separator: " ").first.map(String.init) ?? "Player"
        return "\(word) \(number)"
    }

    static func shortName(_ name: String, fallback: String) -> String {
        if name == "Home XI" { return "HOM" }
        if name == "Away XI" { return "AWY" }
        let letters = name.uppercased().filter(\.isLetter)
        return letters.isEmpty ? fallback : String(letters.prefix(3))
    }

    private func defaultPlayers(_ a: ScoringTeam, _ b: ScoringTeam) -> Int {
        let n = max(a.playerIDs.count, b.playerIDs.count)
        return n >= 2 ? min(11, n) : 11
    }

    private func effective(_ chosen: PlayerID?, in players: [ScoringPlayer], fallback: Int, avoiding: PlayerID? = nil) -> PlayerID? {
        if let chosen, chosen != avoiding, players.contains(where: { $0.id == chosen }) { return chosen }
        if players.indices.contains(fallback), players[fallback].id != avoiding { return players[fallback].id }
        return players.first { $0.id != avoiding }?.id
    }

    private func resetOpeners() {
        striker = nil
        nonStriker = nil
        bowler = nil
    }

    private func canStart(_ a: DraftSide, _ b: DraftSide) -> Bool {
        a.players.count >= 2 && b.players.count >= 2 && a.team.id != b.team.id && !a.team.id.rawValue.hasPrefix("none_")
            && !b.team.id.rawValue.hasPrefix("none_")
    }

    private func start(_ a: DraftSide, _ b: DraftSide) {
        let batting = battingIsA ? a : b, bowling = battingIsA ? b : a
        guard let s = effective(striker, in: batting.players, fallback: 0),
              let ns = effective(nonStriker, in: batting.players, fallback: 1, avoiding: s),
              let bw = effective(bowler, in: bowling.players, fallback: bowling.players.count - 1) else {
            error = "Pick two openers and a bowler."
            return
        }
        let standard = preset == .standard
        let config = MatchConfig(id: ScoringStore.newID("match"), teamA: a.team.id, teamB: b.team.id,
                                 oversPerInnings: overs, ballsPerOver: standard ? 6 : ballsPerOver, playersPerSide: playersPerSide,
                                 maxOversPerBowler: bowlerLimit(bowlers: bowling.players.count),
                                 wideRuns: standard ? 1 : wideRuns, noBallRuns: standard ? 1 : noBallRuns, date: .now,
                                 // Roles: the creator owns and scores it (nil without accounts: anyone here can score).
                                 ownerAccountID: env.currentAccountID, scorerAccountIDs: env.currentAccountID.map { [$0] },
                                 // House rules (Cycle 2 #6): only written for a non-standard preset.
                                 format: standard ? nil : preset, houseRules: standard || !rules.isActive ? nil : rules)
        let events: [MatchEvent] = [
            .toss(winner: tossWinnerIsA ? a.team.id : b.team.id, decision: decision),
            .startInnings(batting: batting.team.id, striker: s, nonStriker: ns, bowler: bw),
        ]
        let match: Match
        do {
            match = try Match(config: config, teams: [a.team, b.team], players: a.players + b.players, recording: events)
        } catch let e as ScoringError {
            error = "Couldn't start the match (\(e.code)). Check the openers."
            return
        } catch {
            self.error = "Couldn't start the match."
            return
        }
        // Save created teams and players to the roster so they can be renamed later.
        for side in [a, b] {
            for player in side.added { env.scoring.save(player) }
            if side.isNewTeam || !side.added.isEmpty { env.scoring.save(side.team) }
        }
        env.scoring.save(match)
        onStart(match.id)
    }
}

/// A labelled player picker row.
struct PlayerMenu: View {
    let title: String
    let players: [ScoringPlayer]
    let selection: PlayerID?
    let onPick: (PlayerID) -> Void

    var body: some View {
        Menu {
            ForEach(players) { p in
                Button { onPick(p.id) } label: {
                    if p.id == selection { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
                }
            }
        } label: {
            HStack {
                Text(title).font(CRFont.body).foregroundStyle(CRColor.textSecondary)
                Spacer()
                Text(players.first { $0.id == selection }?.name ?? "Choose")
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Image(systemName: "chevron.up.chevron.down").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(title): \(players.first { $0.id == selection }?.name ?? "none")")
    }
}
