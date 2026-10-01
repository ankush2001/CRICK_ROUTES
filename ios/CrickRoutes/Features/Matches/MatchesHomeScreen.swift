import SwiftUI
import CRScoring
import CRDesign

/// Navigation inside the Matches tab.
enum MatchRoute: Hashable {
    case setup
    case scoring(String)
    case scorecard(String)
    /// Every ball of a match, with Edit on each (Cycle 1 #4).
    case ballByBall(String)
    /// Who changed which past balls, when, and from what to what.
    case changeLog(String)
}

/// Matches tab root: the live match to resume, "New match", and recent results.
struct MatchesHomeScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var path: [MatchRoute] = []
    @State private var pendingDelete: Match?
    /// Scan QR sheet (with a code already read, for debug launches).
    @State private var scan: ScanRequest?
    /// Live matches followed through a link (stream M).
    @State private var following = false

    var body: some View {
        NavigationStack(path: $path) {
            list
                .navigationDestination(for: MatchRoute.self) { route in
                    switch route {
                    case .setup: MatchSetupScreen { id in path = [.scoring(id)] }
                    case .scoring(let id): ScoringScreen(matchID: id)
                    case .scorecard(let id): ScorecardScreen(matchID: id)
                    case .ballByBall(let id): BallByBallScreen(matchID: id)
                    case .changeLog(let id): ChangeLogScreen(matchID: id)
                    }
                }
        }
        .onChange(of: env.pendingMatchRoute, initial: true) { _, route in
            // Another tab (Home's live-match card) asked us to open a screen.
            guard let route else { return }
            path = [route]
            env.pendingMatchRoute = nil
        }
        .task {
            #if DEBUG
            if let route = MatchesDebug.prepare(store: env.scoring) { path = route }
            if let launch = CollabDebug.prepareMatches(env: env) {
                if let route = launch.path { path = route }
                if let code = launch.scanCode { scan = ScanRequest(code: code) }
            }
            #endif
        }
        .sheet(item: $scan) { request in
            ScanShareCodeSheet(onImported: open, initialCode: request.code)
        }
        .sheet(isPresented: $following) { FollowingScreen() }
    }

    /// After a scan: snapshots open their scorecard, handovers the scoring screen, teams go to Teams.
    private func open(_ outcome: ShareImportOutcome) {
        switch outcome {
        case .snapshot(let id): path = [.scorecard(id)]
        case .scoring(let id): path = [.scoring(id)]
        case .team: env.selectedTab = .teams
        }
    }

    private var list: some View {
        let rows = env.scoring.matchesByDate.map { MatchRow(match: $0, state: env.scoring.state(of: $0)) }
        let live = rows.filter(\.isLive)
        let recent = rows.filter { !$0.isLive }
        return ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Matches").font(CRFont.largeTitle).foregroundStyle(CRColor.textPrimary)
                    Spacer()
                    Button { following = true } label: { Label("Follow", systemImage: "dot.radiowaves.left.and.right") }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .accessibilityHint("Watch a match live from a link someone shared")
                        .accessibilityIdentifier("matches.follow")
                    Button { scan = ScanRequest() } label: { Label("Scan QR", systemImage: "qrcode.viewfinder") }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .accessibilityHint("Open a match someone shared, or take over scoring")
                }
                env.scoring.issueBanner

                if rows.isEmpty {
                    emptyState
                } else {
                    ForEach(live) { row in LiveMatchCard(row: row) }
                    Button { path.append(.setup) } label: { Label("New match", systemImage: "plus") }
                        .buttonStyle(CRPrimaryButtonStyle())
                        .accessibilityIdentifier("matches.newMatch")
                    if !recent.isEmpty {
                        LazyVStack(alignment: .leading, spacing: CRSpacing.xs) {
                            CRSectionHeader("Recent", trailing: "\(recent.count) \(recent.count == 1 ? "match" : "matches")")
                            ForEach(recent) { row in
                                RecentMatchRow(row: row)
                                    .contextMenu {
                                        Button(role: .destructive) { pendingDelete = row.match } label: {
                                            Label("Delete match", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    }
                }
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Delete this match?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible, presenting: pendingDelete) { match in
            Button("Delete \(match.title)", role: .destructive) { env.scoring.deleteMatch(match.id) }
        } message: { _ in
            Text("Its scorecard and the players' stats from it will be removed. This can't be undone.")
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            Image(systemName: "cricket.ball.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(CRColor.textPrimary)
                .frame(width: 72, height: 72)
                .background(CRColor.turf, in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                .accessibilityHidden(true)
            Text("Score your first match").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
            Text("Ball by ball, one thumb. Start a quick match with no setup: players can stay “Batter 1” and get their names later.")
                .font(CRFont.body).foregroundStyle(CRColor.textSecondary)
            Button { path.append(.setup) } label: { Label("New match", systemImage: "plus") }
                .buttonStyle(CRPrimaryButtonStyle())
                .accessibilityIdentifier("matches.newMatch")
                .padding(.top, CRSpacing.xs)
        }
        .crCard(padding: CRSpacing.l)
    }
}

/// A match plus its replayed state, computed once per render.
struct MatchRow: Identifiable {
    let match: Match
    let state: MatchState?
    var id: String { match.id }
    var isLive: Bool { state != nil && state?.result == nil }
}

private struct LiveMatchCard: View {
    let row: MatchRow
    @Environment(AppEnvironment.self) private var env
    private var canScore: Bool { env.canScore(row.match) }

    var body: some View {
        let match = row.match
        NavigationLink(value: MatchRoute.scoring(match.id)) {
            VStack(alignment: .leading, spacing: CRSpacing.s) {
                CRAdaptiveStack(spacing: 6) {
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(CRColor.Contact.beaten).frame(width: 8, height: 8)
                        CRMicroLabel("Live", color: CRColor.Contact.beaten)
                        Text("· \(MatchText.format(match.config))").font(CRFont.micro).foregroundStyle(CRColor.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Text(match.config.date.formatted(.dateTime.day().month())).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Text(match.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                ScoreLines(match: match, state: row.state)
                Text(match.headline(row.state)).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                HStack {
                    Spacer()
                    Label(canScore ? "Resume scoring" : "View only", systemImage: canScore ? "play.fill" : "eye")
                        .font(CRFont.callout.weight(.semibold))
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .foregroundStyle(CRColor.accent)
                        .background(CRColor.accent.opacity(0.12), in: Capsule())
                }
            }
            .crCard()
        }
        .buttonStyle(.plain)
        .accessibilityHint(canScore ? "Resume scoring" : "View only: open the live score")
    }
}

private struct RecentMatchRow: View {
    let row: MatchRow

    var body: some View {
        let match = row.match
        NavigationLink(value: MatchRoute.scorecard(match.id)) {
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                CRAdaptiveStack {
                    Text(match.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary).lineLimit(2)
                    Spacer(minLength: 0)
                    Text("\(MatchText.format(match.config)) · \(match.config.date.formatted(.dateTime.day().month()))")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                ScoreLines(match: match, state: row.state)
                Text(match.headline(row.state))
                    .font(CRFont.callout.weight(.semibold))
                    .foregroundStyle(CRColor.textPrimary)
            }
            .crCard(padding: CRSpacing.s)
        }
        .buttonStyle(.plain)
    }
}

/// Both sides' totals, or "yet to bat".
private struct ScoreLines: View {
    let match: Match
    let state: MatchState?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(order, id: \.self) { teamID in
                let inn = state?.innings.first { $0.battingTeam == teamID }
                CRAdaptiveStack {
                    HStack {
                        TeamBadge(team: match.team(teamID))
                        Text(match.team(teamID)?.name ?? teamID.rawValue).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if let inn {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(MatchText.score(inn)).crNumberFont(20, weight: .bold).foregroundStyle(CRColor.textPrimary)
                            Text("(\(inn.oversText))").crNumberFont(13).foregroundStyle(CRColor.textSecondary)
                        }
                        .fixedSize()
                    } else {
                        Text("Yet to bat").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Batting order once known, else team A then team B.
    private var order: [TeamID] {
        if let first = state?.innings.first { return [first.battingTeam, first.bowlingTeam] }
        return [match.config.teamA, match.config.teamB]
    }
}
