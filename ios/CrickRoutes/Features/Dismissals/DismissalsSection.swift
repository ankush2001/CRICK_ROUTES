import SwiftUI
import CRScoring
import CRDesign

/// "Dismissals" on the player profile (Cycle 1 #19, stage 1): each time they were out, with the
/// net clips someone linked to it, and plain counts with their sample size. Records, not
/// measurements: no confidence badge, no "because", no predictions.
struct DismissalsSection: View {
    let player: ScoringPlayer
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismissalLinks) private var links
    @State private var sessions: [SessionSummary]?
    @State private var target: DismissalLinkTarget?
    @State private var showAll = false
    @State private var pendingRemoval: PlayerDismissalsModel.Removed?

    /// Rows shown before "Show all".
    static let initialRows = 5

    var body: some View {
        let model = PlayerDismissalsModel.build(player: player.id, matches: env.scoring.matches,
                                                links: Array(links.records.values), sessions: sessions ?? [],
                                                state: env.scoring.state(of:))
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            if model.total == 0 && model.removed.isEmpty {
                noDismissals
            } else {
                summaryCard(model)
                let rows = showAll ? model.rows : Array(model.rows.prefix(Self.initialRows))
                ForEach(rows) { row($0) }
                if model.rows.count > Self.initialRows {
                    Button(showAll ? "Show fewer" : "Show all \(model.rows.count) dismissals") { showAll.toggle() }
                        .buttonStyle(CRSecondaryButtonStyle())
                }
                if !model.removed.isEmpty { removedSection(model.removed) }
            }
            if let error = links.saveError {
                Text(error).font(CRFont.caption).foregroundStyle(CRColor.warning)
            }
        }
        .task(id: env.sessionsVersion) {
            #if DEBUG
            await DismissalsDebug.seedIfAsked(env: env)
            #endif
            sessions = (try? await env.sessions.sessions()) ?? []
        }
        .sheet(item: $target) { LinkNetClipsSheet(target: $0) }
        .confirmationDialog("Unlink these clips?", isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            titleVisibility: .visible, presenting: pendingRemoval) { removed in
            Button("Unlink \(StatText.plural(removed.clips.count, "clip", "clips"))", role: .destructive) {
                links.removeLinks(removed.record)
            }
        } message: { _ in
            Text("The videos stay in My videos. Only the links go.")
        }
    }

    private var firstName: String { player.name.split(separator: " ").first.map(String.init) ?? player.name }

    private func header(sample: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Dismissals").font(CRFont.title2).foregroundStyle(CRColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer()
            if let sample { Text(sample).font(CRFont.caption).foregroundStyle(CRColor.textSecondary) }
        }
    }

    // MARK: Empty states

    private var noDismissals: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            header(sample: nil)
            emptyRow(icon: "figure.cricket", title: "No dismissals yet",
                     text: "Each time \(firstName) is out in a scored match, it shows here: how, who bowled, and where the ball went if the shot was placed. You can then link net clips to it.")
        }
        .crCard()
        .accessibilityIdentifier("dismissals.empty")
    }

    private func emptyRow(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold)).foregroundStyle(CRColor.textSecondary)
                .frame(width: 44, height: 44)
                .background(CRColor.turf, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(text).font(CRFont.callout).foregroundStyle(CRColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Counts

    private func summaryCard(_ model: PlayerDismissalsModel) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            header(sample: StatText.plural(model.total, "dismissal", "dismissals"))
            if model.total > 0 {
                CRMicroLabel("How out")
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.counts) { c in
                        Text(c.text).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                            .accessibilityIdentifier("dismissals.count.\(c.howOut.rawValue)")
                    }
                }
                Text(model.linkedText).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .accessibilityIdentifier("dismissals.linkedCount")
                Text("Counts from scored matches on this phone. Retirements aren't counted. Caught behind means caught by the player listed as wicket-keeper.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.linkedCount == 0 && model.total > 0 {
                emptyRow(icon: "paperclip", title: "Link a net clip to see the evidence side by side",
                         text: "Pick a dismissal below and link the net sessions, or single balls, you want to keep next to it. Links stay on this phone.")
                    .padding(.top, CRSpacing.xs)
                    .accessibilityIdentifier("dismissals.linkHint")
            }
        }
        .crCard()
    }

    // MARK: One dismissal

    private func row(_ row: PlayerDismissalsModel.Row) -> some View {
        let d = row.dismissal
        let match = env.scoring.match(d.matchID)
        let canLink = match.map { DismissalAccess.canLink(env: env, match: $0, batter: player.id) } ?? false
        return VStack(alignment: .leading, spacing: CRSpacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
                    Text(d.howOut.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    if let score = d.score { Text(score).crNumberFont(15, weight: .semibold).foregroundStyle(CRColor.textSecondary) }
                    Spacer(minLength: 0)
                    if d.isEdited { EditedMarker() }
                    if d.isExampleMatch { ExampleTag() }
                }
                Text(d.scorecardText).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                if let bowler = d.bowlerName { Text("Bowler: \(bowler)").font(CRFont.caption).foregroundStyle(CRColor.textSecondary) }
                Text("\(d.matchTitle) · \(d.date.formatted(.dateTime.day().month().year())) · ball \(d.ballLabel)")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                Text(d.shotRegion.map { "Shot to \($0.title.lowercased())" } ?? "No shot placement recorded")
                    .font(CRFont.caption).foregroundStyle(d.shotRegion == nil ? CRColor.textTertiary : CRColor.textSecondary)
                if let was = row.linkedAs {
                    Text("Clips were linked when this was \(MatchText.kindName(was).lowercased()); an edit changed it since.")
                        .font(CRFont.caption).foregroundStyle(CRColor.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            if !row.clips.isEmpty {
                clipStrip(row.clips, key: d.key, canLink: canLink)
            }
            if canLink {
                Button {
                    target = DismissalLinkTarget(dismissal: d, batterName: player.name)
                } label: {
                    Label(row.clips.isEmpty ? "Link net clips" : "Change linked clips", systemImage: "paperclip")
                }
                .buttonStyle(CRSecondaryButtonStyle())
                .accessibilityIdentifier("dismissals.link.\(d.id)")
            }
        }
        .crCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dismissals.row.\(d.id)")
    }

    private func clipStrip(_ clips: [LinkedClip], key: DismissalKey, canLink: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CRMicroLabel(StatText.plural(clips.count, "linked net clip", "linked net clips"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: CRSpacing.s) {
                    ForEach(clips) { clip in
                        NetClipThumbnail(clip: clip, onRemove: canLink ? { links.remove(clip.ref, from: key, batter: player.id) } : nil)
                    }
                }
            }
        }
    }

    // MARK: Links whose dismissal is gone

    private func removedSection(_ removed: [PlayerDismissalsModel.Removed]) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Links to removed dismissals")
            Text("An edit or a deleted match removed these dismissals. The links are kept until you unlink them.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(removed) { r in
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.status.title(name: { env.scoring.player($0)?.name ?? $0.rawValue }))
                            .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        Text("Was \(MatchText.kindName(r.record.kindWhenLinked).lowercased())" + (r.context.map { " · \($0)" } ?? ""))
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    clipStrip(r.clips, key: r.record.key, canLink: true)
                    Button(role: .destructive) { pendingRemoval = r } label: {
                        Label("Unlink these clips", systemImage: "paperclip.badge.ellipsis")
                    }
                    .buttonStyle(CRSecondaryButtonStyle())
                }
                .accessibilityIdentifier("dismissals.removed.\(r.id)")
            }
        }
        .crCard()
    }
}
