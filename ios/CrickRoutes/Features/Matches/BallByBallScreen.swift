import SwiftUI
import CRScoring
import CRDesign

/// Every ball of a match, over by over, as it stands after corrections. Scorers tap any ball
/// to edit it (Cycle 1 #4); edited balls are marked. View-only users see the same list and
/// the change log, but no Edit.
struct BallByBallScreen: View {
    let matchID: String
    @Environment(AppEnvironment.self) private var env
    @State private var selected: Int?
    @State private var request: EditRequest?

    var body: some View {
        Group {
            if let match = env.scoring.match(matchID), let state = env.scoring.state(of: match) {
                content(match, state)
            } else {
                ContentUnavailableView("Match unavailable", systemImage: "list.number",
                                       description: Text("This match couldn't be read."))
            }
        }
        .background(CRColor.background)
        .navigationTitle("Ball by ball")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: MatchRoute.changeLog(matchID)) {
                    Label("Change log", systemImage: "clock.arrow.circlepath")
                }
                .tint(CRColor.textPrimary)
                .accessibilityIdentifier("ballByBall.changeLog")
            }
        }
        .matchEditSheets(matchID: matchID, request: $request)
    }

    private func content(_ match: Match, _ state: MatchState) -> some View {
        let canEdit = env.canEdit(match)
        let deliveries = match.deliveries()
        let i = min(selected ?? max(0, state.innings.count - 1), max(0, state.innings.count - 1))
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: CRSpacing.m) {
                Label(canEdit ? "Tap a ball to fix it. The original stays in the record and the change goes in the change log."
                              : "View only: only the match's owner or scorers can edit balls.",
                      systemImage: canEdit ? "pencil.circle" : "eye")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                if state.innings.count > 1 {
                    Picker("Innings", selection: Binding(get: { i }, set: { selected = $0 })) {
                        ForEach(Array(state.innings.enumerated()), id: \.offset) { k, inn in
                            Text(MatchText.scoreLine(inn, in: match)).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                if let inn = state.innings[safe: i] {
                    let balls = deliveries.filter { $0.innings == i }
                    if balls.isEmpty {
                        Text("No balls bowled yet.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                    ForEach(inn.overs, id: \.number) { over in
                        overCard(match, inningsIndex: i, over: over, balls: balls.filter { $0.over == over.number }, canEdit: canEdit)
                    }
                    let retirements = balls.filter { $0.ball.isRetirement }
                    if !retirements.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            CRMicroLabel("Retirements")
                            ForEach(retirements) { d in row(match, d, canEdit: false) }
                        }
                        .crCard(padding: CRSpacing.s)
                    }
                }
            }
            .padding(CRSpacing.m)
        }
        .accessibilityIdentifier("ballByBall.list")
    }

    private func overCard(_ match: Match, inningsIndex: Int, over: OverSummary, balls: [Delivery], canEdit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
                Text("Over \(over.number)").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(match.name(of: over.bowler)).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).lineLimit(2)
                Spacer(minLength: 0)
                Text("\(over.runs) \(over.runs == 1 ? "run" : "runs")\(over.wickets > 0 ? " · \(over.wickets) wkt" : "")")
                    .crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textPrimary)
                if canEdit {
                    Menu {
                        Button { request = .overs(innings: inningsIndex + 1, bowler: nil, over: over.number) } label: {
                            Label("Change bowler for this over", systemImage: "cricket.ball")
                        }
                        Button { request = .overs(innings: inningsIndex + 1, bowler: over.bowler, over: nil) } label: {
                            Label("Change bowler for all \(match.name(of: over.bowler))'s overs", systemImage: "arrow.triangle.2.circlepath")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
                    }
                    .tint(CRColor.textPrimary)
                    .accessibilityLabel("Over \(over.number) options")
                    .accessibilityIdentifier("ballByBall.overMenu.\(over.number)")
                }
            }
            .accessibilityElement(children: .combine)
            ForEach(balls) { d in
                Divider().overlay(CRColor.surfaceStroke)
                row(match, d, canEdit: canEdit)
                // "Why I got out" (Cycle 1 #19): link net clips to a wicket.
                if let out = d.ball.wicket?.batter, !d.ball.isRetirement {
                    DismissalLinkButton(match: match, eventIndex: d.eventIndex, batter: out).padding(.leading, 36 + CRSpacing.s)
                }
            }
        }
        .crCard(padding: CRSpacing.s)
    }

    private func row(_ match: Match, _ d: Delivery, canEdit: Bool) -> some View {
        let who = "\(d.bowler.map(match.name(of:)) ?? "—") to \(match.name(of: d.striker))"
        let spoken = "Ball \(d.label), \(who), \(d.ball.summary)\(d.isEdited ? ", edited" : "")"
        return Button { if canEdit { request = .ball(d.eventIndex) } } label: {
            HStack(spacing: CRSpacing.s) {
                Text(d.label).crNumberFont(15, weight: .semibold).foregroundStyle(CRColor.textSecondary)
                    .frame(minWidth: 36, alignment: .leading)
                BallChip(ball: d.ball, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(who).font(CRFont.callout).foregroundStyle(CRColor.textPrimary).lineLimit(3)
                    Text(d.ball.summary).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Spacer(minLength: 0)
                if d.isEdited { EditedMarker() }
                if canEdit && !d.ball.isRetirement {
                    Image(systemName: "pencil").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                }
            }
            .padding(.vertical, CRSpacing.xs)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canEdit || d.ball.isRetirement)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint(canEdit && !d.ball.isRetirement ? "Edit this ball" : "")
        .accessibilityAddTraits(canEdit ? .isButton : [])
        .accessibilityIdentifier("ballByBall.ball.\(d.label)")
    }
}

/// Who changed which past balls, when, and from what to what. Everyone who can see the match
/// sees it (DECISIONS.md, idea #4: "change log visible to everyone in the match").
struct ChangeLogScreen: View {
    let matchID: String
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Group {
            if let match = env.scoring.match(matchID) {
                let log = match.changeLog()
                if log.isEmpty {
                    ContentUnavailableView("No changes", systemImage: "checkmark.seal",
                                           description: Text("Every ball is as it was scored."))
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: CRSpacing.m) {
                            Text("\(log.count) \(log.count == 1 ? "change" : "changes"), newest first. The balls as first scored are kept; each change is added on top.")
                                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            ForEach(log.reversed()) { entry in card(entry) }
                        }
                        .padding(CRSpacing.m)
                    }
                }
            } else {
                ContentUnavailableView("Match unavailable", systemImage: "clock.arrow.circlepath")
            }
        }
        .background(CRColor.background)
        .navigationTitle("Change log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func card(_ entry: ChangeLogEntry) -> some View {
        let who = entry.correction.byName ?? "Someone on this phone"
        let when = entry.correction.at.formatted(date: .abbreviated, time: .shortened)
        return VStack(alignment: .leading, spacing: CRSpacing.xs) {
            Text(entry.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
            Text("\(who) · \(when)").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            ForEach(Array(entry.changes.enumerated()), id: \.offset) { _, change in
                VStack(alignment: .leading, spacing: 2) {
                    CRMicroLabel(change.what)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(change.from).strikethrough().foregroundStyle(CRColor.textSecondary)
                        Image(systemName: "arrow.right").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                        Text(change.to).foregroundStyle(CRColor.textPrimary)
                    }
                    .font(CRFont.callout)
                }
                .padding(.top, 2)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(change.what) changed from \(change.from) to \(change.to)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .crCard(padding: CRSpacing.s)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("changeLog.entry")
    }
}
