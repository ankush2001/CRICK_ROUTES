import SwiftUI
import CRScoring
import CRDesign

/// Matches › Follow: live matches someone shared a link to. Paste the link, then watch the
/// score update ball by ball (`LiveFollowScreen`).
struct FollowingScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var linkText = ""
    @State private var errorText: String?
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if !env.sync.isAvailable {
                    Section {
                        Label("Following live matches needs Crick Routes' cloud service, which isn't set up in this build yet. A QR code from the scorer still shows the score as it was when they shared it.",
                              systemImage: "icloud.slash")
                            .font(CRFont.callout).foregroundStyle(CRColor.textTertiary)
                            .accessibilityIdentifier("follow.unavailable")
                    }
                } else {
                    Section {
                        TextField("Paste a live link", text: $linkText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .submitLabel(.go)
                            .onSubmit(follow)
                            .accessibilityIdentifier("follow.link")
                        HStack {
                            PasteButton(payloadType: String.self) { strings in
                                linkText = strings.first ?? ""
                                follow()
                            }
                            .labelStyle(.titleAndIcon)
                            Spacer()
                            Button("Follow", action: follow)
                                .disabled(linkText.trimmingCharacters(in: .whitespaces).isEmpty)
                                .accessibilityIdentifier("follow.add")
                        }
                        .buttonStyle(.borderless)
                        if let errorText {
                            Text(errorText).font(CRFont.caption).foregroundStyle(CRColor.warning)
                        }
                    } header: {
                        Text("Follow a live match")
                    } footer: {
                        Text("Ask the scorer to share the live link from their scoring screen (More › Share live link). No sign-in needed; it works until the link expires.")
                    }
                }
                if !env.sync.following.entries.isEmpty {
                    Section("Following") {
                        ForEach(env.sync.following.entries) { entry in
                            NavigationLink(value: entry.id) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.title).foregroundStyle(CRColor.textPrimary)
                                    Text("Added \(entry.addedAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for i in offsets { env.sync.following.remove(env.sync.following.entries[i].id) }
                        }
                    }
                }
            }
            .navigationTitle("Follow live")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { LiveFollowScreen(cloudMatchID: $0) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func follow() {
        guard let id = LiveLink.matchID(from: linkText) else {
            errorText = "That doesn't look like a Crick Routes live link. It should look like https://…web.app/?m=…"
            return
        }
        errorText = nil
        linkText = ""
        env.sync.following.add(id, title: env.sync.following.entries.first { $0.id == id }?.title ?? "Live match")
        path = [id]
    }
}

/// One followed match, live: snapshot listeners on the cloud copy, replayed through CRScoring.
struct LiveFollowScreen: View {
    let cloudMatchID: String
    @Environment(AppEnvironment.self) private var env
    @State private var feed: LiveMatchFeed?

    var body: some View {
        Group {
            if let feed {
                switch feed.phase {
                case .loading:
                    ProgressView("Connecting to the live score…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .unavailable:
                    ContentUnavailableView {
                        Label("Link expired", systemImage: "link")
                    } description: {
                        Text("This live link has expired or the scorer turned it off. Ask them for a new one.")
                    }
                    .accessibilityIdentifier("follow.expired")
                case .failed(let message):
                    ContentUnavailableView("Couldn't show this match", systemImage: "exclamationmark.triangle", description: Text(message))
                case .live:
                    if let match = feed.match, let state = feed.state { LiveScoreView(match: match, state: state, feed: feed) }
                }
            } else {
                ContentUnavailableView("Not available in this build", systemImage: "icloud.slash",
                                       description: Text(SyncError.unavailable.errorDescription ?? ""))
            }
        }
        .background(CRColor.background)
        .navigationTitle(feed?.title ?? "Live match")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if feed == nil { feed = env.sync.feed(for: cloudMatchID) }
            feed?.start()
        }
        .onDisappear { feed?.stop() }
        .onChange(of: feed?.title) { _, title in
            if let title { env.sync.following.rename(cloudMatchID, title: title) }
        }
    }
}

/// The live score: innings totals, the batters in, the bowler and this over.
private struct LiveScoreView: View {
    let match: Match
    let state: MatchState
    let feed: LiveMatchFeed

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    Label(state.result == nil ? "Live" : "Finished", systemImage: state.result == nil ? "dot.radiowaves.left.and.right" : "flag.checkered")
                        .font(CRFont.micro).foregroundStyle(state.result == nil ? CRColor.accent : CRColor.textSecondary)
                    Text(match.headline(state)).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                }
                ForEach(Array(state.innings.enumerated()), id: \.offset) { _, inn in
                    HStack {
                        TeamBadge(team: match.team(inn.battingTeam))
                        Spacer()
                        Text("\(MatchText.score(inn)) (\(inn.oversText))").crNumberFont(22, weight: .bold)
                            .foregroundStyle(CRColor.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if state.result == nil, let inn = state.currentInnings {
                    if let chase = MatchText.chase(inn) {
                        Text(chase).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                    players(inn)
                    if let over = state.thisOver, !over.balls.isEmpty {
                        VStack(alignment: .leading, spacing: CRSpacing.xs) {
                            Text("This over").font(CRFont.micro).foregroundStyle(CRColor.textTertiary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(Array(over.balls.enumerated()), id: \.offset) { i, ball in
                                        BallChip(ball: ball, isLatest: i == over.balls.count - 1)
                                    }
                                }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    if let updated = feed.updatedAt {
                        Text("Updated \(updated.formatted(date: .omitted, time: .standard))")
                    }
                    if let expires = feed.expiresAt {
                        Text("Link works until \(expires.formatted(date: .abbreviated, time: .shortened))")
                    }
                    Text("Players are shown by their initials.")
                }
                .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            }
            .padding(CRSpacing.m)
        }
        .accessibilityIdentifier("follow.live")
    }

    private func players(_ inn: InningsState) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            ForEach([state.striker, state.nonStriker].compactMap { $0 }, id: \.self) { id in
                let line = inn.batter(id)
                HStack {
                    Text(match.name(of: id) + (id == state.striker ? " *" : ""))
                    Spacer()
                    Text("\(line?.runs ?? 0) (\(line?.balls ?? 0))").monospacedDigit()
                }
            }
            if let bowler = state.bowler, let line = inn.bowler(bowler) {
                HStack {
                    Text(match.name(of: bowler)).foregroundStyle(CRColor.textSecondary)
                    Spacer()
                    Text(MatchText.figures(line)).monospacedDigit().foregroundStyle(CRColor.textSecondary)
                }
            }
        }
        .font(CRFont.callout)
        .foregroundStyle(CRColor.textPrimary)
    }
}
