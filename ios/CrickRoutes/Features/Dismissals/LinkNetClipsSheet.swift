import SwiftUI
import CRContract
import CRDomain
import CRScoring
import CRDesign

/// What the "Link net clips" sheet is for: one dismissal.
struct DismissalLinkTarget: Identifiable, Hashable {
    var dismissal: PlayerDismissal
    var batterName: String
    var id: String { dismissal.id }
}

/// "Link net clips" (or "2 net clips") under a wicket: on the scorecard's dismissal line, a
/// wicket in the ball-by-ball list, and each dismissal on the player profile. Hidden for people
/// who can't link and see nothing linked.
struct DismissalLinkButton: View {
    let match: Match
    let eventIndex: Int
    /// Who is out on that ball now.
    let batter: PlayerID
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismissalLinks) private var links
    @State private var target: DismissalLinkTarget?

    var body: some View {
        let key = DismissalKey(matchID: match.id, eventIndex: eventIndex)
        let count = links.clips(for: key, batter: batter).count
        let canLink = DismissalAccess.canLink(env: env, match: match, batter: batter)
        if count > 0 || canLink {
            Button {
                if let d = Dismissals.dismissal(at: key, in: match) {
                    target = DismissalLinkTarget(dismissal: d, batterName: match.name(of: d.batter))
                }
            } label: {
                Label(count == 0 ? "Link net clips" : StatText.plural(count, "net clip", "net clips") + " linked",
                      systemImage: count == 0 ? "paperclip" : "paperclip.circle.fill")
                    .font(CRFont.caption.weight(.semibold))
                    .foregroundStyle(CRColor.textPrimary)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Net clips of this dismissal, kept on this phone")
            .accessibilityIdentifier("dismissalLink.\(key.storageKey)")
            .sheet(item: $target) { LinkNetClipsSheet(target: $0) }
        }
    }
}

/// Who may change links, from the app's state (see `Dismissals.canLink`).
enum DismissalAccess {
    static func canLink(env: AppEnvironment, match: Match, batter: PlayerID) -> Bool {
        // Owner and scorers first, so the Me profile file is only read when it matters.
        if env.canEdit(match) { return true }
        return Dismissals.canLink(batter: batter, meLinkedPlayerID: MeProfileStore(accountID: env.currentAccountID).profile?.linkedPlayerID,
                                  canEditMatch: false)
    }
}

/// Pick analysed sessions, or single balls in them, from the batter's linked video sessions.
struct LinkNetClipsSheet: View {
    let target: DismissalLinkTarget
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismissalLinks) private var links
    @Environment(\.dismiss) private var dismiss
    @State private var sessions: [PickerSession]?
    @State private var selection: Set<NetClipRef> = []
    @State private var canLink = false

    struct PickerSession: Identifiable {
        var summary: SessionSummary
        /// Balls in the order the analysis shows them (rejected ones left out).
        var balls: [CRContract.Delivery]
        var id: String { summary.id }
    }

    private var key: DismissalKey { target.dismissal.key }
    private var firstName: String { target.batterName.split(separator: " ").first.map(String.init) ?? target.batterName }

    var body: some View {
        NavigationStack {
            List {
                Section { summary }
                if let sessions {
                    if sessions.isEmpty { emptyState } else { ForEach(sessions) { section($0) } }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
                Section {
                    Label("Links stay on this phone. They aren't shared, synced or sent anywhere.", systemImage: "lock")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                } footer: {
                    if !canLink {
                        Text("Only \(target.batterName), the match's owner or a scorer can change these links.")
                    }
                }
            }
            .navigationTitle("Link net clips")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if canLink {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            links.setClips(ordered, for: key, batter: target.dismissal.batter, kind: target.dismissal.wicket.kind)
                            dismiss()
                        }
                        .accessibilityIdentifier("linkClips.save")
                    }
                }
            }
        }
        .task { await load() }
    }

    /// Selected clips: already-linked ones first in their order (including ones whose video was
    /// since deleted, which this list can't show), then new ones.
    private var ordered: [NetClipRef] {
        let shown = (sessions ?? []).flatMap { s in [NetClipRef(sessionID: s.id)] + s.balls.map { NetClipRef(sessionID: s.id, deliveryID: $0.id) } }
        return NetClipSelection.merged(current: links.clips(for: key, batter: target.dismissal.batter), shown: shown, selected: selection)
    }

    private var summary: some View {
        let d = target.dismissal
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(target.batterName) · \(d.howOut.title)").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
            Text(d.scorecardText).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            Text("\(d.matchTitle) · \(d.date.formatted(.dateTime.day().month().year())) · ball \(d.ballLabel)")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            Text("Pick net sessions or single balls to keep next to this dismissal. You choose what's linked; the app doesn't judge what caused it.")
                .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        Section {
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                Text("No net sessions for \(target.batterName) yet").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text("Analyse a net video and pick \(target.batterName) under \"Who's batting?\". It will show here to link.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if canLink {
                    Button {
                        dismiss()
                        env.startAnalysis(batterID: target.dismissal.batter.rawValue)
                    } label: {
                        Label("Analyse a video of \(firstName)", systemImage: "video.badge.plus")
                    }
                    .buttonStyle(CRSecondaryButtonStyle())
                    .padding(.top, CRSpacing.xs)
                }
            }
            .padding(.vertical, CRSpacing.xs)
        }
    }

    private func section(_ s: PickerSession) -> some View {
        Section {
            toggleRow(NetClipRef(sessionID: s.id), title: "Whole session",
                      detail: StatText.plural(s.balls.count, "ball", "balls"))
            if !s.balls.isEmpty {
                DisclosureGroup("Pick single balls") {
                    ForEach(s.balls) { ball in
                        toggleRow(NetClipRef(sessionID: s.id, deliveryID: ball.id), title: "Ball \(ball.index)",
                                  detail: Copy.time(ball.timing.start))
                    }
                }
                .font(CRFont.callout)
                .tint(CRColor.textPrimary)
                .accessibilityIdentifier("linkClips.balls.\(s.id)")
            }
        } header: {
            Text("\(s.summary.title) · \(s.summary.date.formatted(.dateTime.day().month()))" + (s.summary.isSimulated ? " · Simulated" : ""))
        }
    }

    private func toggleRow(_ ref: NetClipRef, title: String, detail: String) -> some View {
        let on = selection.contains(ref)
        return Button {
            if on { selection.remove(ref) } else { selection.insert(ref) }
        } label: {
            HStack {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? CRColor.accent : CRColor.textTertiary)
                    .accessibilityHidden(true)
                Text(title).foregroundStyle(CRColor.textPrimary)
                Spacer()
                Text(detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canLink)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("linkClips.option.\(ref.id)")
    }

    private func load() async {
        #if DEBUG
        await DismissalsDebug.seedIfAsked(env: env)
        #endif
        if let match = env.scoring.match(key.matchID) {
            canLink = DismissalAccess.canLink(env: env, match: match, batter: target.dismissal.batter)
        }
        selection = Set(links.clips(for: key, batter: target.dismissal.batter))
        let all = (try? await env.sessions.sessions()) ?? []
        let linked = SessionLinks.sessions(for: target.dismissal.batter.rawValue, in: all.map(MeProgressData.linkable))
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [PickerSession] = []
        for l in linked {
            guard let summary = byID[l.id] else { continue }
            let result = try? await env.sessions.result(for: l.id)
            let balls = (result?.deliveries ?? []).filter { $0.reviewState != .rejected }.sorted { $0.timing.start < $1.timing.start }
            out.append(PickerSession(summary: summary, balls: balls))
        }
        sessions = out
    }
}

extension EnvironmentValues {
    /// Dismissal links on this phone. The app's shared store unless a preview or test sets one.
    @Entry var dismissalLinks: DismissalLinkStore = .shared
}
