import SwiftUI
import CRContract
import CRDomain
import CRScoring
import CRDesign

private struct ProgressReloadKey: Equatable {
    var sessions: Int
    var me: PlayerID?
}

enum MeRoute: Hashable {
    case settings, videos, account
    case player(PlayerID)
}

/// Me tab: profile, batting progress across video sessions, match stats and settings.
struct MeScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var profiles = MeProfileStore()
    /// Untyped so Teams links (teams, scorecards) and video sessions can be pushed too.
    @State private var path = NavigationPath()
    @State private var editing = false
    @State private var progress = MeProgressData()
    @State private var loaded = false
    @State private var scope: MeProgressScope = .mine
    @State private var scopeChosen = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: CRSpacing.l) {
                        AccountStrip()
                        if let profile = profiles.profile {
                            profileCard(profile)
                        } else {
                            firstRunCard
                        }
                        if loaded {
                            MeProgressSection(data: progress, scope: Binding(get: { scope }, set: { scope = $0; scopeChosen = true }),
                                              onAnalyse: { env.selectedTab = .analyse })
                                .id("progress")
                        } else {
                            ProgressView().frame(maxWidth: .infinity).padding(CRSpacing.xl)
                        }
                        matchSection.id("match")
                    }
                    .padding(CRSpacing.m)
                }
                .task {
                    #if DEBUG
                    if let target = MeDebug.scrollTarget {
                        try? await Task.sleep(for: .milliseconds(900))
                        proxy.scrollTo(target, anchor: .top)
                    }
                    #endif
                }
            }
            .background(CRColor.background)
            .navigationTitle("Me")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: MeRoute.settings) {
                        Image(systemName: "gearshape")
                    }
                    .tint(CRColor.textPrimary)
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("me.settings")
                }
            }
            .navigationDestination(for: MeRoute.self) { route in
                switch route {
                case .settings: MeSettingsScreen(profileStore: profiles)
                case .videos: MeVideosScreen()
                case .account: AccountScreen()
                case .player(let id): PlayerProfileScreen(playerID: id)
                }
            }
            // The Teams profile links to teams and scorecards; show them in this stack too.
            .navigationDestination(for: TeamsRoute.self) { route in
                switch route {
                case .team(let id): TeamDetailScreen(teamID: id)
                case .player(let id): PlayerProfileScreen(playerID: id)
                case .scorecard(let id): ScorecardScreen(matchID: id)
                }
            }
            // The linked player's Technique section opens video sessions.
            .navigationDestination(for: SessionRoute.self) { SessionAnalysisRoute(sessionId: $0.id) }
            .sheet(isPresented: $editing) {
                MeProfileEditor(store: profiles, players: env.scoring.players)
            }
        }
        // Each account has its own profile; a guest uses the original one.
        .onChange(of: env.currentAccountID) { _, id in
            if profiles.accountID != id { profiles = MeProfileStore(accountID: id) }
        }
        // The account's name follows its profile name.
        .onChange(of: profiles.profile?.name) { _, name in
            if let name { AccountActions.syncName(env: env, profileName: name) }
        }
        // Reload when sessions change or the "This is me" link changes (it filters "My sessions").
        .task(id: ProgressReloadKey(sessions: env.sessionsVersion, me: profiles.profile?.linkedPlayerID)) {
            #if DEBUG
            if let launch = MeDebug.prepare(profiles: profiles, scoring: env.scoring) {
                path = NavigationPath(launch.path)
                editing = launch.editProfile
                if let s = launch.scope { scope = s; scopeChosen = true }
            }
            #endif
            progress = await MeProgressData.load(env: env, meLinkedPlayerID: profiles.profile?.linkedPlayerID?.rawValue)
            if !scopeChosen { scope = progress.mine.isEmpty && !progress.examples.isEmpty ? .examples : .mine }
            loaded = true
        }
    }

    // MARK: Profile

    private var firstRunCard: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 36)).foregroundStyle(CRColor.accent)
            Text("Make Crick Routes yours").font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
            Text("Add your name, batting hand and level. Link yourself to a player in Teams and your match stats show here next to your batting progress.")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { editing = true } label: { Label("Set up your profile", systemImage: "pencil") }
                .buttonStyle(CRPrimaryButtonStyle())
                .padding(.top, CRSpacing.xs)
            Text("Stored only on this phone.").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
        }
        .crCard()
    }

    private func profileCard(_ profile: MeProfile) -> some View {
        CRAdaptiveStack(spacing: CRSpacing.m) {
            Text(profile.initials)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(CRColor.onAccent)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 56, height: 56)
                .background(CRColor.accent, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.displayName).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                Text(profile.summary).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Edit") { editing = true }.buttonStyle(CRSecondaryButtonStyle())
                .accessibilityLabel("Edit profile")
        }
        .crCard()
    }

    // MARK: Match stats

    private var matchSection: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRSectionHeader("Match stats")
            if let id = profiles.profile?.linkedPlayerID, let player = env.scoring.player(id) {
                NavigationLink(value: MeRoute.player(id)) {
                    MeMatchStatsCard(player: player, batting: env.scoring.batting(player.id), bowling: env.scoring.bowling(player.id))
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: CRSpacing.s) {
                    Text(profiles.profile?.linkedPlayerID != nil
                         ? "The player linked as you was removed from Teams."
                         : "Your runs and wickets from scored matches can show here.")
                        .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    Text(env.scoring.players.isEmpty
                         ? "Add yourself as a player in the Teams tab, then choose \"This is me\" in your profile."
                         : "Choose \"This is me\" in your profile to link your roster player.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(env.scoring.players.isEmpty ? "Open Teams" : "Link a player") {
                        if env.scoring.players.isEmpty { env.selectedTab = .teams } else { editing = true }
                    }
                    .buttonStyle(CRSecondaryButtonStyle())
                }
                .crCard()
            }
        }
    }
}
