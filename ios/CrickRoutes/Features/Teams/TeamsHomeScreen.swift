import SwiftUI
import CRScoring
import CRDesign

/// Teams tab root: your teams, every player (searchable) and leaderboards.
struct TeamsHomeScreen: View {
    enum Segment: String, CaseIterable, Identifiable {
        case teams = "Teams", players = "Players", leaders = "Leaderboards"
        var id: String { rawValue }
    }

    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Untyped so a player's video sessions (`SessionRoute`) can be pushed too.
    @State private var path = NavigationPath()
    @State private var segment: Segment = .teams
    @State private var sheet: TeamsSheet?
    @State private var search = ""
    @State private var confirmRemoveExamples = false
    /// Scan QR sheet (with a code already read, for debug launches).
    @State private var scan: ScanRequest?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in ScrollView {
                VStack(alignment: .leading, spacing: CRSpacing.l) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Teams").font(CRFont.largeTitle).foregroundStyle(CRColor.textPrimary)
                        Spacer()
                        Button { scan = ScanRequest() } label: { Label("Scan QR", systemImage: "qrcode.viewfinder") }
                            .buttonStyle(CRSecondaryButtonStyle())
                            .accessibilityHint("Add a team someone shared with a QR code")
                    }
                    env.scoring.issueBanner
                    if isEmpty {
                        emptyState
                    } else {
                        Picker("Show", selection: $segment.animation(CRMotion.animation(CRMotion.select, reduceMotion: reduceMotion))) {
                            ForEach(Segment.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        switch segment {
                        case .teams: teamsList
                        case .players: playersList
                        case .leaders: LeaderboardsView()
                        }
                    }
                }
                .padding(CRSpacing.m)
            }
            .task {
                #if DEBUG
                if let target = TeamsDebug.scrollTarget, path.isEmpty {
                    try? await Task.sleep(for: .milliseconds(500))
                    proxy.scrollTo(target, anchor: .top)
                }
                #endif
            }
            }
            .background(CRColor.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: TeamsRoute.self) { route in
                switch route {
                case .team(let id): TeamDetailScreen(teamID: id)
                case .player(let id): PlayerProfileScreen(playerID: id)
                case .scorecard(let id): ScorecardScreen(matchID: id)
                }
            }
            // A player's Technique section opens their video sessions.
            .navigationDestination(for: SessionRoute.self) { SessionAnalysisRoute(sessionId: $0.id) }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .newTeam: TeamEditorScreen(teamID: nil, store: env.scoring)
            case .editTeam(let id): TeamEditorScreen(teamID: id, store: env.scoring)
            case .newPlayer: PlayerEditorScreen(playerID: nil, store: env.scoring)
            case .editPlayer(let id): PlayerEditorScreen(playerID: id, store: env.scoring, contacts: env.contacts, accountID: env.currentAccountID)
            }
        }
        .confirmationDialog("Remove the example data?", isPresented: $confirmRemoveExamples, titleVisibility: .visible) {
            Button("Remove example teams and matches", role: .destructive) { env.scoring.removeExampleData() }
        } message: {
            Text("The two example teams, their players and the three example matches will be removed. Your own teams and matches stay.")
        }
        .task {
            #if DEBUG
            if let debug = TeamsDebug.prepare(store: env.scoring) {
                if let s = debug.segment { segment = s }
                path = NavigationPath(debug.path)
                sheet = debug.sheet
            }
            if let code = CollabDebug.prepareTeams(env: env) { scan = ScanRequest(code: code) }
            #endif
        }
        .sheet(item: $scan) { request in
            ScanShareCodeSheet(onImported: open, initialCode: request.code)
        }
    }

    /// After a scan: a team opens here; matches open in the Matches tab.
    private func open(_ outcome: ShareImportOutcome) {
        switch outcome {
        case .team(let id):
            segment = .teams
            path.append(TeamsRoute.team(id))
        case .snapshot(let id): env.pendingMatchRoute = .scorecard(id); env.selectedTab = .matches
        case .scoring(let id): env.resumeScoring(id)
        }
    }

    private var isEmpty: Bool { env.scoring.teams.isEmpty && env.scoring.players.isEmpty }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(CRColor.textPrimary)
                .frame(width: 72, height: 72)
                .background(CRColor.turf, in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                .accessibilityHidden(true)
            Text("Build your side").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
            Text("Add your team and players once. Every match you score then builds their career stats: runs, averages, wickets and economy, all in one place.")
                .font(CRFont.body).foregroundStyle(CRColor.textSecondary)
            Button { sheet = .newTeam } label: { Label("Create a team", systemImage: "plus") }
                .buttonStyle(CRPrimaryButtonStyle())
                .padding(.top, CRSpacing.xs)
            Button { env.scoring.loadExampleData() } label: { Label("Load example teams", systemImage: "sparkles") }
                .buttonStyle(CRSecondaryButtonStyle())
                .accessibilityIdentifier("teams.loadExamples")
                .frame(maxWidth: .infinity)
            Text("Two example sides and three finished matches, clearly marked, so you can explore profiles and leaderboards. Remove them any time.")
                .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
        }
        .crCard(padding: CRSpacing.l)
    }

    // MARK: Teams

    private var teamsList: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            if env.scoring.teams.isEmpty {
                Text("No teams yet. Players without a team still get their stats.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            }
            ForEach(env.scoring.teams) { team in
                NavigationLink(value: TeamsRoute.team(team.id)) {
                    TeamCard(team: team, record: TeamRecord.of(team.id, in: env.scoring.matches, state: env.scoring.state(of:)),
                             results: env.scoring.recentResults(for: team.id))
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button { sheet = .editTeam(team.id) } label: { Label("Edit team", systemImage: "pencil") }
                }
            }
            Button { sheet = .newTeam } label: { Label("New team", systemImage: "plus") }
                .buttonStyle(CRPrimaryButtonStyle())
                .padding(.top, CRSpacing.xs)
            if env.scoring.hasExampleData { exampleNote }
        }
    }

    private var exampleNote: some View {
        HStack(alignment: .center, spacing: CRSpacing.s) {
            ExampleTag()
            Text("Example teams and matches are loaded.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            Spacer(minLength: 0)
            Button("Remove", role: .destructive) { confirmRemoveExamples = true }
                .font(CRFont.callout.weight(.semibold))
                .foregroundStyle(CRColor.Contact.beaten)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, CRSpacing.s)
        .background(CRColor.simulated.opacity(0.06), in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
        .padding(.top, CRSpacing.s)
    }

    // MARK: Players

    private var playersList: some View {
        let all = env.scoring.players.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let query = search.trimmingCharacters(in: .whitespaces)
        let shown = query.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(query) }
        // Cached careers: no replays unless a match changed since the last render.
        let runs = Dictionary(env.scoring.leaderboard(.runs, players: all, limit: .max), uniquingKeysWith: { a, _ in a })
        let wickets = Dictionary(env.scoring.leaderboard(.wickets, players: all, limit: .max), uniquingKeysWith: { a, _ in a })
        return VStack(alignment: .leading, spacing: CRSpacing.s) {
            TeamsSearchField(prompt: "Search \(all.count) players", text: $search)
            CRAdaptiveStack {
                CRMicroLabel(query.isEmpty ? StatText.plural(all.count, "player") : "\(shown.count) of \(all.count)")
                Spacer(minLength: 0)
                Button { sheet = .newPlayer } label: { Label("New player", systemImage: "plus") }
                    .buttonStyle(CRSecondaryButtonStyle())
            }
            if shown.isEmpty {
                Text(all.isEmpty ? "No players yet." : "No player matches “\(query)”.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .padding(.vertical, CRSpacing.m)
            }
            LazyVStack(spacing: CRSpacing.xs) {
                ForEach(shown) { player in
                    NavigationLink(value: TeamsRoute.player(player.id)) {
                        PlayerRow(player: player, teams: env.scoring.teams(containing: player.id),
                                  runs: runs[player.id].map { Int($0) }, wickets: wickets[player.id].map { Int($0) })
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("teams.player.\(player.id.rawValue)")
                }
            }
        }
    }
}

// MARK: - Rows

private struct TeamCard: View {
    let team: ScoringTeam
    let record: TeamRecord
    let results: [Character]

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Color(teamHex: team.colorHex)).frame(width: 6)
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                CRAdaptiveStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
                    TeamShortBadge(team: team)
                    Text(team.name).font(CRFont.headline).foregroundStyle(CRColor.textPrimary).lineLimit(2)
                    Spacer(minLength: 0)
                    if ExampleData.isExample(team.id) { ExampleTag() }
                }
                CRAdaptiveStack(spacing: CRSpacing.s) {
                    Label(StatText.plural(team.playerIDs.count, "player"), systemImage: "person.fill")
                    Text(record.summary)
                }
                .font(CRFont.caption)
                .foregroundStyle(CRColor.textSecondary)
                if !results.isEmpty { ResultStrip(results: results) }
            }
            .padding(CRSpacing.m)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
                .padding(.trailing, CRSpacing.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CRColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// "RR" on a tint of the team colour.
struct TeamShortBadge: View {
    let team: ScoringTeam
    var body: some View {
        Text(team.shortName.ifEmpty("—"))
            .crNumberFont(14, weight: .bold)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(CRColor.textPrimary)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color(teamHex: team.colorHex).opacity(0.3), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color(teamHex: team.colorHex).opacity(0.7), lineWidth: 1))
    }
}

struct PlayerRow: View {
    let player: ScoringPlayer
    let teams: [ScoringTeam]
    let runs: Int?
    let wickets: Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: CRSpacing.s) {
            PlayerAvatar(player: player, color: teams.first.map { Color(teamHex: $0.colorHex) } ?? CRColor.textTertiary)
            CRAdaptiveStack(spacing: CRSpacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name).font(CRFont.headline).foregroundStyle(CRColor.textPrimary).lineLimit(2)
                Text(subtitle).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                if let runs { Text("\(runs) runs").crNumberFont(14, weight: .semibold).foregroundStyle(CRColor.textPrimary) }
                if let wickets { Text(StatText.plural(wickets, "wkt")).crNumberFont(13).foregroundStyle(CRColor.textSecondary) }
                if runs == nil && wickets == nil { Text("No matches yet").font(CRFont.caption).foregroundStyle(CRColor.textSecondary) }
            }
            }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
        }
        .padding(.horizontal, CRSpacing.s).padding(.vertical, 10)
        .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let team = teams.map(\.shortName).joined(separator: ", ")
        return [player.role?.title, team.isEmpty ? nil : team].compactMap { $0 }.joined(separator: " · ").ifEmpty("No team yet")
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
