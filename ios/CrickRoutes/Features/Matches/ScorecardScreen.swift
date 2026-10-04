import SwiftUI
import CRScoring
import CRDesign

/// Full scorecard, derived from the events: batting and bowling per innings, extras, fall
/// of wickets and an over-by-over strip. Compact two-line rows keep it readable on a phone.
struct ScorecardScreen: View {
    let matchID: String
    @Environment(AppEnvironment.self) private var env
    @State private var selected = 0
    @State private var showQR = false
    /// An edit sheet (Cycle 1 #4) opened from a batting or bowling line.
    @State private var request: EditRequest?

    var body: some View {
        Group {
            if let match = env.scoring.match(matchID), let state = env.scoring.state(of: match) {
                content(match, state)
            } else {
                ContentUnavailableView("Scorecard unavailable", systemImage: "list.bullet.rectangle",
                                       description: Text("This match couldn't be read."))
            }
        }
        .background(CRColor.background)
        .navigationTitle("Scorecard")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func content(_ match: Match, _ state: MatchState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                header(match, state)
                if state.innings.isEmpty {
                    Text("No balls bowled yet.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                } else {
                    if state.innings.count > 1 {
                        Picker("Innings", selection: $selected) {
                            ForEach(Array(state.innings.enumerated()), id: \.offset) { i, inn in
                                Text(MatchText.scoreLine(inn, in: match)).tag(i)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    let i = min(selected, state.innings.count - 1)
                    let deliveries = match.deliveries().filter { $0.innings == i }
                    InningsCard(match: match, state: state, innings: state.innings[i], isLive: i == state.innings.count - 1 && state.result == nil,
                                shots: match.placedShots().filter { $0.innings == i }, inningsIndex: i, deliveries: deliveries,
                                canEdit: env.canEdit(match)) { request = $0 }
                    editLinks(match)
                }
            }
            .padding(CRSpacing.m)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showQR = true } label: { Label("Share as QR code (view only)", systemImage: "qrcode") }
                    .tint(CRColor.textPrimary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                MatchExportMenu(match: match)
            }
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: ScorecardText.text(for: match, state: state)) {
                    Label("Share scorecard", systemImage: "square.and.arrow.up")
                }
                .tint(CRColor.textPrimary)
            }
        }
        .sheet(isPresented: $showQR) { MatchShareSheet(match: match, kind: .match) }
        .matchEditSheets(matchID: matchID, request: $request)
        .onAppear { selected = max(0, state.innings.count - 1) }
    }

    private func header(_ match: Match, _ state: MatchState) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(match.title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
            Text("\(MatchText.format(match.config)) · \(match.config.playersPerSide)-a-side · \(match.config.date.formatted(date: .abbreviated, time: .omitted))")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            if let rules = match.config.houseRulesSummary {
                Label(rules, systemImage: "square.grid.3x3.square")
                    .font(CRFont.caption.weight(.semibold))
                    .foregroundStyle(CRColor.warning)
                    .accessibilityIdentifier("scorecard.houseRules")
            }
            Text(match.headline(state))
                .font(CRFont.headline)
                .foregroundStyle(state.result == nil ? CRColor.textSecondary : CRColor.textPrimary)
                .padding(.top, 4)
            let edits = match.corrections.count
            if edits > 0 {
                NavigationLink(value: MatchRoute.changeLog(match.id)) {
                    Label("Edited after scoring (\(edits) \(edits == 1 ? "change" : "changes")) · See the change log", systemImage: "pencil")
                        .font(CRFont.caption)
                }
                .tint(CRColor.textSecondary)
                .padding(.top, 2)
                .accessibilityIdentifier("scorecard.editedNote")
            }
        }
    }

    /// Ball by ball (with Edit) and the change log.
    private func editLinks(_ match: Match) -> some View {
        CRAdaptiveStack(spacing: CRSpacing.xs) {
            NavigationLink(value: MatchRoute.ballByBall(match.id)) {
                Label(env.canEdit(match) ? "Ball by ball · Edit" : "Ball by ball", systemImage: "list.number")
            }
            .buttonStyle(CRSecondaryButtonStyle())
            .accessibilityIdentifier("scorecard.ballByBall")
            NavigationLink(value: MatchRoute.changeLog(match.id)) {
                Label("Change log", systemImage: "clock.arrow.circlepath")
            }
            .buttonStyle(CRSecondaryButtonStyle())
            .accessibilityIdentifier("scorecard.changeLog")
        }
    }
}

private struct InningsCard: View {
    let match: Match
    let state: MatchState
    let innings: InningsState
    let isLive: Bool
    /// This innings' placed shots (wagon wheel), if any were recorded.
    var shots: [PlacedShot] = []
    /// 0-based, for edit requests.
    var inningsIndex = 0
    /// This innings' balls after corrections (to find a dismissal's ball, and edited overs).
    var deliveries: [Delivery] = []
    var canEdit = false
    var onEdit: (EditRequest) -> Void = { _ in }
    @Environment(\.dynamicTypeSize) private var typeSize
    /// At accessibility sizes the numeric columns don't fit beside a name, so each line lists
    /// its figures in words underneath instead ("23 runs · 18 balls · …").
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            total
            battingTable
            if !shots.isEmpty { InningsWagonWheel(match: match, innings: innings, shots: shots) }
            extrasAndTotal
            if !innings.fallOfWickets.isEmpty { fallOfWickets }
            bowlingTable
            if !innings.overs.isEmpty {
                OverStrip(overs: innings.overs, match: match, editedOvers: Set(deliveries.filter(\.isEdited).map(\.over)))
            }
        }
    }

    private var total: some View {
        CRAdaptiveStack(alignment: .firstTextBaseline) {
            HStack(alignment: .firstTextBaseline) {
                TeamBadge(team: match.team(innings.battingTeam))
                Text(match.team(innings.battingTeam)?.name ?? "").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(MatchText.score(innings)).crNumberFont(28, weight: .bold).foregroundStyle(CRColor.textPrimary)
                Text("(\(innings.oversText))").crNumberFont(15).foregroundStyle(CRColor.textSecondary)
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("scorecard.total")
    }

    // MARK: Batting

    private var battingTable: some View {
        VStack(spacing: 0) {
            if !stacked { tableHeader("BATTER", ["R", "B", "4s", "6s", "SR"]) }
            ForEach(innings.batting, id: \.player) { line in
                let atCrease = isLive && (line.player == state.striker || line.player == state.nonStriker)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 0) {
                        Text(match.name(of: line.player) + (atCrease && line.player == state.striker ? " ▸" : ""))
                            .font(CRFont.callout.weight(.semibold))
                            .foregroundStyle(CRColor.textPrimary)
                            .lineLimit(stacked ? 3 : 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !stacked {
                            cell("\(line.runs)", bold: true)
                            cell("\(line.balls)")
                            cell("\(line.fours)")
                            cell("\(line.sixes)")
                            cell(MatchText.strikeRate(line.strikeRate), width: 58)
                        }
                    }
                    if stacked {
                        Text("\(line.runs) runs · \(line.balls) balls · \(line.fours)×4 · \(line.sixes)×6 · SR \(MatchText.strikeRate(line.strikeRate))")
                            .crNumberFont(15, weight: .semibold).foregroundStyle(CRColor.textPrimary)
                    }
                    Text(atCrease ? "batting" : MatchText.dismissal(line, in: match))
                        .font(CRFont.caption)
                        .foregroundStyle(line.isOut ? CRColor.textSecondary : CRColor.textPrimary.opacity(0.8))
                        .lineLimit(2)
                }
                .padding(.vertical, CRSpacing.xs)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(match.name(of: line.player)), \(atCrease ? "batting" : MatchText.dismissal(line, in: match)), \(line.runs) runs off \(line.balls) balls, \(line.fours) fours, \(line.sixes) sixes")
                .modifier(EditActions(actions: battingEdits(line)))
                // "Why I got out" (Cycle 1 #19): link net clips to this dismissal.
                if line.isOut, let d = deliveries.last(where: { $0.ball.wicket?.batter == line.player && !$0.ball.isRetirement }) {
                    DismissalLinkButton(match: match, eventIndex: d.eventIndex, batter: line.player)
                }
                Divider().overlay(CRColor.surfaceStroke)
            }
            let yet = yetToBat
            if !yet.isEmpty {
                Text("\(innings.isComplete ? "Did not bat" : "Yet to bat"): \(yet.map(match.name(of:)).joined(separator: ", "))")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, CRSpacing.xs)
            }
        }
        .crCard(padding: CRSpacing.s)
    }

    private var yetToBat: [PlayerID] {
        let batted = Set(innings.batting.map(\.player))
        return (match.team(innings.battingTeam)?.playerIDs ?? []).filter { !batted.contains($0) }
    }

    private var extrasAndTotal: some View {
        VStack(alignment: .leading, spacing: 6) {
            CRAdaptiveStack {
                Text("Extras").font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
                Text("(\(MatchText.extras(innings.extras)))").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                Spacer()
                Text("\(innings.extras.total)").crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textPrimary)
            }
            CRAdaptiveStack {
                Text("Total").font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
                Text("(\(innings.wickets) wkts, \(innings.oversText) ov, RR \(MatchText.rate(innings.runRate)))")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                Spacer()
                Text("\(innings.runs)").crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textPrimary)
            }
            if let target = innings.target {
                Text("Target \(target)").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        }
        .crCard(padding: CRSpacing.s)
    }

    private var fallOfWickets: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Fall of wickets")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CRSpacing.xs) {
                    ForEach(innings.fallOfWickets, id: \.wicketNumber) { fow in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(fow.runs)-\(fow.wicketNumber)").crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textPrimary)
                            Text(match.name(of: fow.batter)).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).lineLimit(1)
                            Text("\(oversText(legalBalls: fow.ballsIntoInnings, ballsPerOver: innings.ballsPerOver)) ov")
                                .font(CRFont.micro).foregroundStyle(CRColor.textTertiary)
                        }
                        .padding(CRSpacing.xs)
                        .frame(minWidth: 84, alignment: .leading)
                        .background(CRColor.background.opacity(0.6), in: RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Wicket \(fow.wicketNumber) at \(fow.runs), \(match.name(of: fow.batter))")
                    }
                }
            }
        }
        .crCard(padding: CRSpacing.s)
    }

    // MARK: Bowling

    private var bowlingTable: some View {
        VStack(spacing: 0) {
            if !stacked { tableHeader("BOWLER", ["O", "M", "R", "W", "ECON"]) }
            ForEach(innings.bowling, id: \.player) { line in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 0) {
                        Text(match.name(of: line.player))
                            .font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
                            .lineLimit(stacked ? 3 : 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !stacked {
                            cell(line.oversText)
                            cell("\(line.maidens)")
                            cell("\(line.runsConceded)")
                            cell("\(line.wickets)", bold: true)
                            cell(MatchText.rate(line.economy), width: 58)
                        }
                    }
                    if stacked {
                        Text("\(MatchText.figures(line)) · econ \(MatchText.rate(line.economy))")
                            .crNumberFont(15, weight: .semibold).foregroundStyle(CRColor.textPrimary)
                    }
                    if line.wides + line.noBalls > 0 {
                        Text([line.wides > 0 ? "\(line.wides) wd" : nil, line.noBalls > 0 ? "\(line.noBalls) nb" : nil]
                                .compactMap { $0 }.joined(separator: " · "))
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                .padding(.vertical, CRSpacing.xs)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(match.name(of: line.player)), \(line.oversText) overs, \(line.maidens) maidens, \(line.runsConceded) runs, \(line.wickets) wickets")
                .modifier(EditActions(actions: line.legalBalls + line.wides + line.noBalls > 0 ? [
                    ("Change bowler for \(match.name(of: line.player))'s overs", "arrow.triangle.2.circlepath",
                     EditRequest.overs(innings: inningsIndex + 1, bowler: line.player, over: nil)),
                    ("Swap player", "person.2", EditRequest.swap(line.player)),
                ].filter { _ in canEdit }.map { EditAction(title: $0.0, icon: $0.1, request: $0.2, run: onEdit) } : []))
                Divider().overlay(CRColor.surfaceStroke)
            }
        }
        .crCard(padding: CRSpacing.s)
    }

    /// Edit the dismissal (the ball it happened on) or swap the player.
    private func battingEdits(_ line: BatterLine) -> [EditAction] {
        guard canEdit else { return [] }
        var out: [EditAction] = []
        if line.isOut, let d = deliveries.last(where: { $0.ball.wicket?.batter == line.player && !$0.ball.isRetirement }) {
            out.append(EditAction(title: "Edit dismissal", icon: "pencil", request: .ball(d.eventIndex), run: onEdit))
        }
        out.append(EditAction(title: "Swap player", icon: "person.2", request: .swap(line.player), run: onEdit))
        return out
    }

    // MARK: Table bits

    private func tableHeader(_ first: String, _ columns: [String]) -> some View {
        HStack(spacing: 0) {
            CRMicroLabel(first).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(columns.enumerated()), id: \.offset) { i, c in
                Text(c).font(CRFont.micro).tracking(0.6).foregroundStyle(CRColor.textTertiary)
                    .frame(width: i == columns.count - 1 ? 58 : 36, alignment: .trailing)
            }
        }
        .padding(.bottom, CRSpacing.xxs)
        .accessibilityHidden(true)
    }

    private func cell(_ text: String, bold: Bool = false, width: CGFloat = 36) -> some View {
        Text(text)
            .crNumberFont(15, weight: bold ? .bold : .regular)
            .foregroundStyle(bold ? CRColor.textPrimary : CRColor.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: width, alignment: .trailing)
    }
}

/// Over-by-over strip: one column per over, bar height = runs, wickets marked with a
/// square (shape plus colour). Scrolls horizontally.
struct OverStrip: View {
    let overs: [OverSummary]
    let match: Match
    /// Over numbers a correction changed, marked with a pencil.
    var editedOvers: Set<Int> = []

    var body: some View {
        let maxRuns = max(6, overs.map(\.runs).max() ?? 0)
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Over by over")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(overs, id: \.number) { over in
                        VStack(spacing: 4) {
                            ForEach(0..<over.wickets, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 2).fill(CRColor.Contact.beaten).frame(width: 10, height: 10)
                            }
                            Text("\(over.runs)").crNumberFont(13, weight: .bold).foregroundStyle(CRColor.textPrimary)
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(over.isComplete ? CRColor.textSecondary : CRColor.textTertiary)
                                .frame(width: 22, height: max(3, 70 * CGFloat(over.runs) / CGFloat(maxRuns)))
                            Text("\(over.number)").font(CRFont.micro).foregroundStyle(CRColor.textTertiary)
                            Image(systemName: "pencil").font(.system(size: 9, weight: .bold)).foregroundStyle(CRColor.textSecondary)
                                .opacity(editedOvers.contains(over.number) ? 1 : 0)
                        }
                        .frame(minWidth: 28)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Over \(over.number) by \(match.name(of: over.bowler)): \(over.runs) runs, \(over.wickets) wickets\(over.isComplete ? "" : ", in progress")\(editedOvers.contains(over.number) ? ", edited" : "")")
                    }
                }
                .frame(minHeight: 120, alignment: .bottom)
            }
        }
        .crCard(padding: CRSpacing.s)
    }
}

/// Plain-text scorecard for sharing (never posted anywhere by the app).
enum ScorecardText {
    static func text(for match: Match, state: MatchState? = nil) -> String {
        guard let state = state ?? (try? match.state()) else { return match.title }
        var out: [String] = []
        out.append("\(match.title) · \(MatchText.format(match.config)) · \(match.config.date.formatted(date: .abbreviated, time: .omitted))")
        if let rules = match.config.houseRulesSummary { out.append(rules) }
        out.append(match.headline(state))
        for inn in state.innings {
            let team = match.team(inn.battingTeam)?.name ?? inn.battingTeam.rawValue
            out.append("")
            out.append("\(team.uppercased()) \(MatchText.score(inn)) (\(inn.oversText) ov, RR \(MatchText.rate(inn.runRate)))")
            for line in inn.batting {
                out.append("\(match.name(of: line.player)) — \(MatchText.dismissal(line, in: match)) — \(line.runs)\(line.isOut ? "" : "*") (\(line.balls)b, \(line.fours)x4, \(line.sixes)x6)")
            }
            out.append("Extras \(inn.extras.total) (\(MatchText.extras(inn.extras)))")
            if !inn.fallOfWickets.isEmpty {
                let fow = inn.fallOfWickets.map {
                    "\($0.runs)-\($0.wicketNumber) (\(match.name(of: $0.batter)), \(oversText(legalBalls: $0.ballsIntoInnings, ballsPerOver: inn.ballsPerOver)) ov)"
                }
                out.append("Fall of wickets: " + fow.joined(separator: ", "))
            }
            out.append("Bowling (O-M-R-W):")
            for line in inn.bowling where line.legalBalls > 0 || line.runsConceded > 0 {
                out.append("\(match.name(of: line.player)) \(MatchText.figures(line))")
            }
        }
        out.append("")
        out.append("Scored with Crick Routes")
        return out.joined(separator: "\n")
    }
}

/// One edit a scorecard line offers (context menu and a VoiceOver action).
struct EditAction {
    let title: String
    let icon: String
    let request: EditRequest
    let run: (EditRequest) -> Void
}

/// Long-press menu plus VoiceOver custom actions for a scorecard line's edits.
private struct EditActions: ViewModifier {
    let actions: [EditAction]

    func body(content: Content) -> some View {
        if actions.isEmpty {
            content
        } else {
            content
                .contextMenu {
                    ForEach(actions, id: \.title) { a in
                        Button { a.run(a.request) } label: { Label(a.title, systemImage: a.icon) }
                    }
                }
                .accessibilityActions {
                    ForEach(actions, id: \.title) { a in
                        Button(a.title) { a.run(a.request) }
                    }
                }
        }
    }
}
