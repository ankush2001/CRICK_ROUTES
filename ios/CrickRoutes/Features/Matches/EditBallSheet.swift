import SwiftUI
import CRScoring
import CRDesign

/// What the edit sheets can change (Cycle 1 #4).
enum EditRequest: Identifiable, Hashable {
    /// One ball, by its event index.
    case ball(Int)
    /// The bowler of some overs of an innings (1-based), preselecting a bowler's overs or one over.
    case overs(innings: Int, bowler: PlayerID?, over: Int?)
    /// Swap a player for someone else, everywhere in the match.
    case swap(PlayerID)

    var id: String {
        switch self {
        case let .ball(i): "ball-\(i)"
        case let .overs(inn, bowler, over): "overs-\(inn)-\(bowler?.rawValue ?? "")-\(over ?? 0)"
        case let .swap(p): "swap-\(p.rawValue)"
        }
    }
}

extension View {
    /// Presents the edit sheet for `request` on the stored match `matchID`.
    func matchEditSheets(matchID: String, request: Binding<EditRequest?>) -> some View {
        sheet(item: request) { r in
            NavigationStack {
                switch r {
                case let .ball(index): EditBallSheet(matchID: matchID, eventIndex: index)
                case let .overs(inn, bowler, over): OverBowlerSheet(matchID: matchID, innings: inn, bowler: bowler, over: over)
                case let .swap(player): SwapPlayerSheet(matchID: matchID, player: player)
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }
}

/// Edit one past ball: runs, extras, who faced it, who bowled it and how anyone got out. Uses
/// the scoring pad's big keys and chips; the preview shows what the change does to the score
/// before it's saved, and a change that doesn't fit the match says why and can't be saved.
struct EditBallSheet: View {
    let matchID: String
    let eventIndex: Int

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false
    @State private var runs = 0
    @State private var extra: ExtraKind?
    @State private var noBallByes = false
    @State private var ranThem = false
    @State private var kind: DismissalKind?
    @State private var outBatter: PlayerID?
    @State private var fielder: PlayerID?
    @State private var facing: PlayerID?
    @State private var bowler: PlayerID?
    @State private var newBatter: PlayerID?
    @State private var saveError: String?

    var body: some View {
        Group {
            if let match = env.scoring.match(matchID), let d = match.delivery(at: eventIndex) {
                if d.ball.isRetirement {
                    retirement(match, d)
                } else {
                    form(match, d)
                }
            } else {
                ContentUnavailableView("Ball not found", systemImage: "questionmark.circle",
                                       description: Text("It may have been undone."))
            }
        }
        .navigationTitle("Edit ball")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }.accessibilityIdentifier("editBall.cancel")
            }
        }
        .background(CRColor.background)
    }

    // MARK: Form

    private func form(_ match: Match, _ d: Delivery) -> some View {
        let edit = self.edit(d)
        let preview = CorrectionPreview.of(edit, on: match)
        return ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                header(match, d)
                section("Runs") { runKeys }
                section("Extra") { extraChips }
                section("Out") { wicketPicker(match, d) }
                section("Faced by") {
                    DrillTagLayout {
                        ForEach([d.striker, d.nonStriker].compactMap { $0 }, id: \.self) { p in
                            CRChip(match.name(of: p), isOn: (facing ?? d.striker) == p) { facing = p }
                        }
                    }
                }
                section("Bowled by (this ball)") {
                    PlayerMenu(title: "Bowler", players: field(match, d).compactMap(match.player), selection: bowler ?? d.bowler) { bowler = $0 }
                    Text("To change the bowler of a whole over, use Change bowler on the over.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                if parityChanges(d) {
                    note("Odd and even runs normally swap the batters. The balls after this one stay credited to the batter they were scored against.")
                }
                previewCard(match, d, preview)
                if let saveError { ScoringMessageBanner(text: saveError) }
                Button { save(edit) } label: { Label("Save change", systemImage: "checkmark") }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .disabled(!preview.isOK)
                    .accessibilityIdentifier("editBall.save")
                Text("The original ball stays in the record. The change is added to the match's change log with your name and the time.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            }
            .padding(CRSpacing.m)
        }
        .accessibilityIdentifier("editBall.form")
        .onAppear { load(d) }
    }

    private func header(_ match: Match, _ d: Delivery) -> some View {
        HStack(spacing: CRSpacing.s) {
            BallChip(ball: d.ball, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Ball \(d.label)\((try? match.state())?.innings.count ?? 1 > 1 ? ", innings \(d.innings + 1)" : "")")
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text("\(d.bowler.map(match.name(of:)) ?? "—") to \(match.name(of: d.striker)): \(d.ball.summary)")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            }
            Spacer(minLength: 0)
            if d.isEdited { EditedMarker() }
        }
        .accessibilityElement(children: .combine)
    }

    private var runKeys: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: CRSpacing.xs), count: 4), spacing: CRSpacing.xs) {
                ForEach(0...7, id: \.self) { n in
                    Button { runs = n } label: {
                        Text("\(n)").crNumberFont(26, weight: .bold)
                            .foregroundStyle(runs == n ? CRColor.onAccent : CRColor.textPrimary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(KeyStyle(fill: runs == n ? CRColor.accent : CRColor.surface, stroke: CRColor.surfaceStroke))
                    .accessibilityLabel("\(n) \(n == 1 ? "run" : "runs")")
                    .accessibilityAddTraits(runs == n ? .isSelected : [])
                    .accessibilityIdentifier("editBall.run.\(n)")
                    .accessibilityShowsLargeContentViewer()
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            if (runs == 4 || runs == 6) && (extra == nil || (extra == .noBall && !noBallByes)) {
                Toggle("Ran them (not a boundary)", isOn: $ranThem).tint(CRColor.accent).font(CRFont.body)
            }
            Text(runsCaption).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
    }

    private var runsCaption: String {
        switch extra {
        case nil: "Runs off the bat."
        case .wide?: "Runs taken off the wide, on top of the wide itself."
        case .noBall?: noBallByes ? "Byes run off the no ball." : "Runs off the bat, on top of the no ball."
        case .bye?, .legBye?: "Runs the batters took."
        }
    }

    private var extraChips: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            DrillTagLayout {
                CRChip("None", isOn: extra == nil) { extra = nil }
                CRChip("Wide", isOn: extra == .wide) { extra = .wide }
                CRChip("No ball", isOn: extra == .noBall) { extra = .noBall }
                CRChip("Byes", isOn: extra == .bye) { extra = .bye }
                CRChip("Leg byes", isOn: extra == .legBye) { extra = .legBye }
            }
            if extra == .noBall {
                Toggle("Byes off the no ball", isOn: $noBallByes).tint(CRColor.accent).font(CRFont.body)
            }
        }
    }

    private static let kinds: [DismissalKind] = [.bowled, .caught, .lbw, .runOut, .stumped, .hitWicket, .obstructingField]

    private func wicketPicker(_ match: Match, _ d: Delivery) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            DrillTagLayout {
                CRChip("Not out", isOn: kind == nil) { kind = nil }
                ForEach(Self.kinds, id: \.self) { k in
                    CRChip(MatchText.kindName(k), isOn: kind == k) { kind = k }
                }
            }
            if let kind {
                if kind.canDismissNonStriker {
                    CRMicroLabel("Who's out?")
                    DrillTagLayout {
                        ForEach([facing ?? d.striker, otherBatter(d)].compactMap { $0 }, id: \.self) { p in
                            CRChip(match.name(of: p), isOn: (outBatter ?? facing ?? d.striker) == p) { outBatter = p }
                        }
                    }
                }
                if [.caught, .runOut, .stumped].contains(kind) {
                    PlayerMenu(title: kind == .caught ? "Caught by" : kind == .stumped ? "Keeper" : "Run out by",
                               players: field(match, d).compactMap(match.player), selection: fielder) { fielder = $0 }
                }
                if d.ball.wicket == nil {
                    CRMicroLabel("Who came in next?")
                    PlayerMenu(title: "New batter", players: nextBatters(match, d).compactMap(match.player), selection: newBatter) { newBatter = $0 }
                }
            }
        }
    }

    private func previewCard(_ match: Match, _ d: Delivery, _ preview: CorrectionPreview) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("What changes")
            switch preview {
            case let .ok(after):
                HStack(spacing: CRSpacing.s) {
                    BallChip(ball: d.ball, size: 34)
                    Image(systemName: "arrow.right").foregroundStyle(CRColor.textTertiary).accessibilityHidden(true)
                    BallChip(ball: builtBall(d), size: 34)
                    Text(builtBall(d).summary).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("From \(d.ball.summary) to \(builtBall(d).summary)")
                ForEach(CorrectionPreview.effects(from: match, to: after), id: \.self) { line in
                    Text(line).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                }
            case .unchanged:
                Text("Change the runs, extra, dismissal, batter or bowler above.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            case let .rejected(message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                    .accessibilityIdentifier("editBall.problem")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .crCard(padding: CRSpacing.s)
    }

    private func retirement(_ match: Match, _ d: Delivery) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            header(match, d)
            note("A retirement isn't a delivery, so it can't be edited here. If it was a mistake and it's the last thing scored, undo it on the scoring pad.")
            Spacer()
        }
        .padding(CRSpacing.m)
    }

    // MARK: Helpers

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel(title)
            content()
        }
    }

    private func note(_ text: String) -> some View {
        Label(text, systemImage: "info.circle").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
    }

    private func otherBatter(_ d: Delivery) -> PlayerID? {
        (facing ?? d.striker) == d.striker ? d.nonStriker : d.striker
    }

    private func field(_ match: Match, _ d: Delivery) -> [PlayerID] {
        guard let inn = (try? match.state())?.innings[safe: d.innings] else { return [] }
        return match.team(inn.bowlingTeam)?.playerIDs ?? []
    }

    private func nextBatters(_ match: Match, _ d: Delivery) -> [PlayerID] {
        guard let inn = (try? match.state())?.innings[safe: d.innings] else { return [] }
        let batted = Set(inn.batting.map(\.player))
        return (match.team(inn.battingTeam)?.playerIDs ?? []).filter { !batted.contains($0) || $0 == newBatter }
    }

    private func load(_ d: Delivery) {
        guard !loaded else { return }
        loaded = true
        let b = d.ball
        extra = b.extra
        switch b.extra {
        case nil: runs = b.batRuns
        case .noBall?:
            noBallByes = b.extraRuns > 0
            runs = noBallByes ? b.extraRuns : b.batRuns
        case .wide?, .bye?, .legBye?: runs = b.extraRuns
        }
        ranThem = (b.batRuns == 4 || b.batRuns == 6) && !b.isBoundary
        kind = b.wicket?.kind
        outBatter = b.wicket?.batter
        fielder = b.wicket?.fielder
    }

    private func builtBall(_ d: Delivery) -> BallEvent {
        let boundary = (runs == 4 || runs == 6) && !ranThem
        var ball: BallEvent = switch extra {
        case nil: BallEvent(batRuns: runs, isBoundary: boundary)
        case .wide?: .wide(runs)
        case .noBall?: noBallByes ? .noBall(byes: runs) : .noBall(bat: runs, boundary: boundary)
        case .bye?: .byes(runs)
        case .legBye?: .legByes(runs)
        }
        if let kind {
            let who = kind.canDismissNonStriker ? (outBatter ?? facing ?? d.striker) : (facing ?? d.striker)
            ball.wicket = Wicket(kind: kind, batter: who, fielder: [.caught, .runOut, .stumped].contains(kind) ? fielder : nil)
        }
        ball.shot = d.ball.shot
        return ball
    }

    private func edit(_ d: Delivery) -> CorrectionEdit {
        let facingOverride = facing.flatMap { $0 == d.striker ? nil : $0 }
        let bowlerOverride = bowler.flatMap { $0 == d.bowler ? nil : $0 }
        return .ball(target: d.eventIndex, ball: builtBall(d), striker: facingOverride, bowler: bowlerOverride,
                     newBatter: kind != nil && d.ball.wicket == nil ? newBatter : nil)
    }

    private func parityChanges(_ d: Delivery) -> Bool {
        builtBall(d).runsRun % 2 != d.ball.runsRun % 2
    }

    private func save(_ edit: CorrectionEdit) {
        if let problem = env.applyCorrection(edit, to: matchID) {
            saveError = problem
        } else {
            dismiss()
        }
    }
}

/// Marks a ball or over that a correction changed. Words and an icon, never colour alone.
struct EditedMarker: View {
    var body: some View {
        Label("Edited", systemImage: "pencil")
            .font(CRFont.micro)
            .foregroundStyle(CRColor.textSecondary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(CRColor.surface, in: Capsule())
            .overlay(Capsule().stroke(CRColor.surfaceStroke, lineWidth: 1))
            .accessibilityLabel("Edited")
            .accessibilityIdentifier("editedMarker")
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
