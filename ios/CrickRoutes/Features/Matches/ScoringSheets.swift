import SwiftUI
import CRScoring
import CRDesign

/// One sheet for every step of the pad. Content follows the engine: a pending `newBatter` or
/// `newBowler` prompt wins over the user's action, so a wicket flows straight into "who's
/// in next?" and a sixth ball into "who bowls next?" without the sheet closing.
struct ScoringSheetHost: View {
    let session: ScoringSession
    @Binding var action: PadAction?

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if session.state.prompt == nil && !isShot {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { action = nil }
                                .accessibilityIdentifier("scoringSheet.cancel")
                        }
                    }
                }
                .background(CRColor.backgroundRaised.opacity(0.001))
        }
    }

    private var isShot: Bool {
        if case .shot = action { true } else { false }
    }

    @ViewBuilder
    private var content: some View {
        // Where the ball went comes first, even when the ball ended the over or took a
        // wicket: skipping or saving it hands straight over to the prompt.
        if case let .shot(request) = action {
            ShotPlacementSheet(session: session, request: request) { action = nil }
        } else {
            promptOrAction
        }
    }

    @ViewBuilder
    private var promptOrAction: some View {
        switch session.state.prompt {
        case .newBatter:
            NewBatterPicker(session: session) { action = nil }
        case .newBowler:
            BowlerPicker(session: session, endOfOver: true) { action = nil }
        case nil:
            switch action {
            case .extra(let kind): ExtrasPicker(session: session, kind: kind) { action = nil }
            case .wicket: WicketFlow(session: session) { action = nil }
            case .otherRuns: OtherRunsPicker(session: session) { action = nil }
            case .changeBowler: BowlerPicker(session: session, endOfOver: false) { action = nil }
            case .retiredHurt: RetiredHurtPicker(session: session) { action = nil }
            case .shot, nil: Color.clear
            }
        default:
            Color.clear.onAppear { action = nil }
        }
    }
}

// MARK: - Extras

struct ExtrasPicker: View {
    let session: ScoringSession
    let kind: ExtraKind
    let done: () -> Void
    @State private var noBallByes = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                Text(explainer).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                if kind == .noBall {
                    Picker("Runs", selection: $noBallByes) {
                        Text("Off the bat").tag(false)
                        Text("Byes").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: CRSpacing.xs), count: 3), spacing: CRSpacing.xs) {
                    ForEach(options, id: \.self) { runs in
                        Button { commit(runs) } label: {
                            VStack(spacing: 0) {
                                Text(label(runs)).crNumberFont(26, weight: .bold)
                                if let caption = caption(runs) { Text(caption).font(CRFont.micro).opacity(0.7) }
                            }
                            .foregroundStyle(CRColor.textPrimary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(KeyStyle(fill: CRColor.surface, stroke: CRColor.surfaceStroke))
                        .accessibilityLabel(spoken(runs))
                    }
                }
            }
            .padding(CRSpacing.m)
        }
        .navigationTitle(title)
    }

    private var title: String {
        switch kind {
        case .wide: "Wide"
        case .noBall: "No ball"
        case .bye: "Byes"
        case .legBye: "Leg byes"
        }
    }

    private var explainer: String {
        let wd = session.match.config.wideRuns, nb = session.match.config.noBallRuns
        switch kind {
        case .wide: return "\(wd) run for the wide, plus any runs taken or a boundary."
        case .noBall: return noBallByes ? "\(nb) run for the no ball, plus byes run." : "\(nb) run for the no ball, plus runs off the bat."
        case .bye, .legBye: return "Runs the batters took. The bowler isn't charged."
        }
    }

    private var options: [Int] {
        switch kind {
        case .wide: [0, 1, 2, 3, 4]
        case .noBall: noBallByes ? [1, 2, 3, 4] : [0, 1, 2, 3, 4, 6]
        case .bye, .legBye: [1, 2, 3, 4]
        }
    }

    private func label(_ runs: Int) -> String {
        switch kind {
        case .wide, .noBall: runs == 0 ? "+0" : "+\(runs)"
        case .bye, .legBye: "\(runs)"
        }
    }

    private func caption(_ runs: Int) -> String? {
        if kind == .noBall && !noBallByes && (runs == 4 || runs == 6) { return runs == 4 ? "four" : "six" }
        if runs == 4 { return "boundary" }
        return nil
    }

    private func spoken(_ runs: Int) -> String {
        "\(title) plus \(runs)"
    }

    private func commit(_ runs: Int) {
        let ball: BallEvent = switch kind {
        case .wide: .wide(runs)
        case .noBall: noBallByes ? .noBall(byes: runs) : .noBall(bat: runs, boundary: runs == 4 || runs == 6)
        case .bye: .byes(runs)
        case .legBye: .legByes(runs)
        }
        if session.record(.ball(ball)) { done() }
    }
}

struct OtherRunsPicker: View {
    let session: ScoringSession
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            Text("Runs the batters ran, not a boundary.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            HStack(spacing: CRSpacing.xs) {
                ForEach([4, 5, 7], id: \.self) { runs in
                    Button { if session.record(.ball(.runs(runs))) { done() } } label: {
                        Text("\(runs)").crNumberFont(28, weight: .bold).foregroundStyle(CRColor.textPrimary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(KeyStyle(fill: CRColor.surface, stroke: CRColor.surfaceStroke))
                    .accessibilityLabel("\(runs) runs")
                }
            }
            Spacer()
        }
        .padding(CRSpacing.m)
        .navigationTitle("Other runs")
    }
}

// MARK: - Wicket

/// Wicket in ≤ 3 taps: how out → fielder / which batter (only when needed) → new batter
/// (the new batter step is `NewBatterPicker`, shown by the host once the engine asks).
struct WicketFlow: View {
    let session: ScoringSession
    let done: () -> Void

    @State private var kind: DismissalKind?
    @State private var batter: PlayerID?
    @State private var runs = 0
    @State private var delivery: ExtraKind?
    @State private var fielder: PlayerID?
    @State private var offWide = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: CRSpacing.xs), count: 2)
    private static let kinds: [(DismissalKind, String)] = [
        (.bowled, "circle.slash"), (.caught, "hand.raised.fill"), (.lbw, "figure.stand"), (.runOut, "figure.run"),
        (.stumped, "hand.point.up.left.fill"), (.hitWicket, "xmark.octagon"), (.retiredOut, "rectangle.portrait.and.arrow.right"),
        (.obstructingField, "hand.raised.slash"),
    ]

    var body: some View {
        Group {
            switch kind {
            case nil: howOut
            case .caught?: fielderStep(title: "Caught by", kind: .caught)
            case .stumped?: fielderStep(title: "Stumped by", kind: .stumped)
            case .runOut?: runOutStep
            case .retiredOut?, .obstructingField?: whichBatterStep
            default: EmptyView()
            }
        }
        .navigationTitle(kind.map(MatchText.kindName) ?? "How out?")
        .toolbar {
            if kind != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Back") { kind = nil }
                }
            }
        }
    }

    private var striker: PlayerID? { session.state.striker }
    private var fielders: [PlayerID] { session.squad(session.innings?.bowlingTeam) }

    private var howOut: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.s) {
                if let striker {
                    Text("\(session.name(striker)) on strike").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                }
                LazyVGrid(columns: columns, spacing: CRSpacing.xs) {
                    ForEach(Self.kinds, id: \.0) { k, icon in
                        Button { choose(k) } label: {
                            Label(MatchText.kindName(k), systemImage: icon)
                                .font(CRFont.headline)
                                .foregroundStyle(CRColor.textPrimary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .padding(.horizontal, CRSpacing.m)
                        }
                        .buttonStyle(KeyStyle(fill: CRColor.surface, stroke: CRColor.surfaceStroke))
                    }
                }
            }
            .padding(CRSpacing.m)
        }
    }

    private func choose(_ k: DismissalKind) {
        switch k {
        case .bowled, .lbw, .hitWicket:
            guard let striker else { return }
            commit(BallEvent.out(k, striker))
        default:
            batter = striker
            runs = 0
            delivery = nil
            fielder = nil
            offWide = false
            kind = k
        }
    }

    private func fielderStep(title: String, kind: DismissalKind) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.s) {
                if kind == .stumped {
                    Toggle("Off a wide", isOn: $offWide).tint(CRColor.accent).font(CRFont.body)
                        .padding(.bottom, CRSpacing.xs)
                }
                HStack {
                    Text(kind == .caught ? "Tap the catcher." : "Tap the keeper.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    Spacer()
                    Button { commitFielded(kind, fielder: nil) } label: { Text("Skip") }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .accessibilityLabel("Skip, fielder not known")
                }
                PlayerGrid(session: session, players: fielders) { commitFielded(kind, fielder: $0) }
            }
            .padding(CRSpacing.m)
        }
    }

    private func commitFielded(_ kind: DismissalKind, fielder: PlayerID?) {
        guard let striker else { return }
        let wicket = Wicket(kind: kind, batter: striker, fielder: fielder)
        commit(BallEvent(extra: kind == .stumped && offWide ? .wide : nil, wicket: wicket))
    }

    private var batterChoice: some View {
        HStack(spacing: CRSpacing.xs) {
            ForEach([session.state.striker, session.state.nonStriker].compactMap { $0 }, id: \.self) { p in
                CRChip(session.name(p) + (p == striker ? " ▸" : ""), isOn: batter == p) { batter = p }
            }
        }
    }

    private var runOutStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRMicroLabel("Who's out?")
                    batterChoice
                }
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRMicroLabel("Runs completed")
                    HStack(spacing: CRSpacing.xs) {
                        ForEach(0...3, id: \.self) { n in CRChip("\(n)", isOn: runs == n) { runs = n } }
                    }
                }
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRMicroLabel("Delivery")
                    HStack(spacing: CRSpacing.xs) {
                        CRChip("Legal", isOn: delivery == nil) { delivery = nil }
                        CRChip("Wide", isOn: delivery == .wide) { delivery = .wide }
                        CRChip("No ball", isOn: delivery == .noBall) { delivery = .noBall }
                    }
                }
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRMicroLabel("Fielder (optional)")
                    PlayerMenu(title: "Run out by", players: fielders.compactMap(session.match.player), selection: fielder) { fielder = $0 }
                }
                Button { commitRunOut() } label: { Text("Record run out") }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .disabled(batter == nil)
            }
            .padding(CRSpacing.m)
        }
    }

    private func commitRunOut() {
        guard let batter else { return }
        let wicket = Wicket(kind: .runOut, batter: batter, fielder: fielder)
        let ball: BallEvent = switch delivery {
        case .wide?: BallEvent(extra: .wide, extraRuns: runs, wicket: wicket)
        case .noBall?: BallEvent(batRuns: runs, extra: .noBall, wicket: wicket)
        default: BallEvent(batRuns: runs, wicket: wicket)
        }
        commit(ball)
    }

    private var whichBatterStep: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            Text(kind == .retiredOut ? "Retired out isn't a delivery. Who's retiring?" : "Who obstructed the field?")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            PlayerGrid(session: session, players: [session.state.striker, session.state.nonStriker].compactMap { $0 }) { p in
                commit(BallEvent(wicket: Wicket(kind: kind ?? .retiredOut, batter: p)))
            }
            Spacer()
        }
        .padding(CRSpacing.m)
    }

    private func commit(_ ball: BallEvent) {
        if session.record(.ball(ball)) { done() }
    }
}

// MARK: - New batter

struct NewBatterPicker: View {
    let session: ScoringSession
    let done: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                if let summary = lastOut { summaryCard(summary) }
                CRMicroLabel("Who's in next?")
                if let inn = session.innings, session.state.yetToBat.contains(where: { inn.batter($0)?.retiredAtCap == true }) {
                    // House rules: everyone else has batted, so a retired batter comes back.
                    Text("Everyone else has batted, so a retired batter can come back and carry on their innings.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                PlayerGrid(session: session, players: session.state.yetToBat) { p in
                    if session.record(.newBatter(p)) { done() }
                }
                undoButton
            }
            .padding(CRSpacing.m)
        }
        .navigationTitle("New batter")
    }

    private var undoButton: some View {
        Button { session.undo() } label: { Label("Undo last ball", systemImage: "arrow.uturn.backward") }
            .buttonStyle(CRSecondaryButtonStyle())
            .disabled(!session.canUndo)
    }

    /// The batter who just left: dismissal (or retired hurt) and their innings.
    private var lastOut: (name: String, how: String, score: String)? {
        guard let inn = session.innings else { return nil }
        let id: PlayerID?
        switch session.match.events.last {
        case let .retiredHurt(p)?: id = p
        // House rules: a ball with no wicket that asks for a batter retired someone at the cap.
        case let .ball(ball)?: id = ball.wicket?.batter ?? inn.batting.last { $0.retiredAtCap && !session.isBatting($0.player) }?.player
        default: id = inn.fallOfWickets.last?.batter
        }
        guard let id, let line = inn.batter(id) else { return nil }
        return (session.name(id), MatchText.dismissal(line, in: session.match), "\(line.runs) (\(line.balls))")
    }

    private func summaryCard(_ s: (name: String, how: String, score: String)) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(s.how).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            Spacer()
            Text(s.score).crNumberFont(20, weight: .bold).foregroundStyle(CRColor.textPrimary)
        }
        .crCard(padding: CRSpacing.s)
        .accessibilityElement(children: .combine)
    }
}

struct RetiredHurtPicker: View {
    let session: ScoringSession
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            Text("Not out. In this version they can't come back to bat.")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            PlayerGrid(session: session, players: [session.state.striker, session.state.nonStriker].compactMap { $0 }) { p in
                if session.record(.retiredHurt(p)) { done() }
            }
            Spacer()
        }
        .padding(CRSpacing.m)
        .navigationTitle("Retired hurt")
    }
}

// MARK: - Bowler

/// End of over: the over summary, then who bowls next. Ineligible bowlers are shown dimmed
/// with the reason (eligibility comes from the engine's `eligibleBowlers`).
struct BowlerPicker: View {
    let session: ScoringSession
    let endOfOver: Bool
    let done: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                if endOfOver, let over = session.innings?.overs.last(where: \.isComplete) { overSummary(over) }
                CRMicroLabel(endOfOver ? "Who bowls next?" : "New bowler for the rest of this over")
                VStack(spacing: CRSpacing.xs) {
                    ForEach(candidates, id: \.self) { p in row(p) }
                }
                if endOfOver {
                    Button { session.undo() } label: { Label("Undo last ball", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .disabled(!session.canUndo)
                }
            }
            .padding(CRSpacing.m)
        }
        .navigationTitle(endOfOver ? "End of over" : "Change bowler")
    }

    /// Eligible bowlers first (those who've bowled, in bowling order, then the rest of the
    /// squad), then the ones who can't bowl now, dimmed.
    private var candidates: [PlayerID] {
        let squad = session.squad(session.innings?.bowlingTeam)
        let used = (session.innings?.bowling.map(\.player) ?? []).filter(squad.contains)
        let ordered = used + squad.filter { !used.contains($0) }
        let eligible = Set(session.state.eligibleBowlers)
        return ordered.filter(eligible.contains) + ordered.filter { !eligible.contains($0) }
    }

    private func row(_ p: PlayerID) -> some View {
        let reason = session.bowlerBlockReason(p)
        let line = session.innings?.bowler(p)
        return Button {
            if session.record(.newBowler(p)) { done() }
        } label: {
            HStack(spacing: CRSpacing.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.name(p)).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    if let reason {
                        Text(reason).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    } else if line == nil || line?.legalBalls == 0 {
                        Text("Yet to bowl").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    }
                }
                Spacer()
                if let line, line.legalBalls > 0 || line.runsConceded > 0 {
                    Text(MatchText.figures(line)).crNumberFont(15).foregroundStyle(CRColor.textSecondary)
                }
                Image(systemName: reason == nil ? "chevron.right" : "nosign")
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            }
            .padding(.horizontal, CRSpacing.m).frame(minHeight: 56)
            .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            .opacity(reason == nil ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(reason != nil)
        .accessibilityHint(reason ?? "")
        .accessibilityIdentifier("bowlerPicker.row")
    }

    private func overSummary(_ over: OverSummary) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Over \(over.number)").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(session.name(over.bowler)).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                Spacer()
                Text("\(over.runs) \(over.runs == 1 ? "run" : "runs")\(over.wickets > 0 ? " · \(over.wickets) wkt" : "")")
                    .crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textPrimary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(over.balls.enumerated()), id: \.offset) { _, ball in BallChip(ball: ball, size: 32) }
                }
            }
            if let inn = session.innings {
                Text("\(MatchText.scoreLine(inn, in: session.match)) · CRR \(MatchText.rate(inn.runRate))")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        }
        .crCard(padding: CRSpacing.s)
    }
}

// MARK: - Player grid

/// Two-column grid of big player buttons (one tap commits).
struct PlayerGrid: View {
    let session: ScoringSession
    let players: [PlayerID]
    let onPick: (PlayerID) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: CRSpacing.xs), GridItem(.flexible(), spacing: CRSpacing.xs)],
                  spacing: CRSpacing.xs) {
            ForEach(players, id: \.self) { p in
                Button { onPick(p) } label: {
                    Text(session.name(p))
                        .font(CRFont.headline)
                        .foregroundStyle(CRColor.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, CRSpacing.s)
                        .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
