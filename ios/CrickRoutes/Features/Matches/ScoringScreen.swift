import SwiftUI
import CRScoring
import CRDesign

/// Loads a stored match into a `ScoringSession` and shows the scoring pad.
struct ScoringScreen: View {
    let matchID: String
    @Environment(AppEnvironment.self) private var env
    @State private var session: ScoringSession?
    /// A share QR (view-only snapshot or scorer handover) being shown.
    @State private var share: ShareKind?
    /// The live follow link sheet (stream M).
    @State private var liveLink = false

    var body: some View {
        Group {
            if let session {
                if env.canScore(session.match) {
                    VStack(spacing: 0) {
                        if let error = env.scoring.saveError {
                            StatusBanner(title: "Couldn't save", message: error) { env.scoring.dismissSaveError() }
                                .padding([.horizontal, .top], CRSpacing.m)
                        }
                        ScoringPad(session: session, onShare: { share = $0 }, onLiveLink: { liveLink = true })
                    }
                    .sheet(isPresented: $liveLink) { LiveLinkSheet(matchID: session.match.id, title: session.match.title) }
                    .toolbar {
                        ToolbarItem(placement: .principal) { ScoringRoleTitle(title: session.match.title, canScore: true) }
                    }
                } else {
                    ViewOnlyScoringView(session: session) { share = $0 }
                }
            } else {
                ContentUnavailableView("Match not found", systemImage: "questionmark.circle",
                                       description: Text("It may have been deleted. Go back to Matches to start a new one."))
            }
        }
        .background(CRColor.background)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            if session == nil, let match = env.scoring.match(matchID) {
                session = ScoringSession(match: match, store: env.scoring)
            } else {
                // Back from the scorecard or ball-by-ball list, where a past ball may have been edited.
                session?.reloadIfChanged()
            }
        }
        .sheet(item: $share) { kind in
            if let session { MatchShareSheet(match: session.match, kind: kind) }
        }
        .task {
            #if DEBUG
            try? await Task.sleep(for: .milliseconds(400))
            if share == nil { share = CollabDebug.matchShareKind }
            #endif
        }
    }
}

/// User-started steps shown in the scoring sheet (prompts from the engine are shown too).
enum PadAction: Equatable {
    case extra(ExtraKind)
    case wicket
    case otherRuns
    case changeBowler
    case retiredHurt
    /// Where the ball just recorded went (the field map).
    case shot(ShotRequest)
}

/// The one-thumb scoring pad (docs/SCORING.md §5): glass header, big keys, Undo always visible.
struct ScoringPad: View {
    let session: ScoringSession
    /// Shows a share QR for this match (the screen presents it).
    var onShare: (ShareKind) -> Void = { _ in }
    /// Opens the live follow link sheet (the screen presents it).
    var onLiveLink: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var action: PadAction?
    @State private var flash = 0.0
    @State private var callout: String?
    @State private var confirmEndInnings = false
    @AppStorage(ShotPromptMode.storageKey) private var shotMode: ShotPromptMode = .always

    var body: some View {
        let state = session.state
        VStack(spacing: 0) {
            if let error = session.replayError {
                ScoringMessageBanner(text: error).padding(CRSpacing.m)
            }

            switch state.prompt {
            case .matchOver:
                MatchResultView(session: session)
            case .openers, .toss:
                InningsBreakView(session: session)
            default:
                live
            }
        }
        .background(CRColor.background)
        .navigationTitle(session.match.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(isPresented: sheetShown) {
            ScoringSheetHost(session: session, action: $action)
                .presentationDetents(isShotAction ? [.large] : [.medium, .large])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(promptNeedsSheet)
        }
        .confirmationDialog("End this innings now?", isPresented: $confirmEndInnings, titleVisibility: .visible) {
            Button("End innings", role: .destructive) { session.record(.endInnings) }
        } message: {
            Text("Use this if the innings was declared or abandoned. You can undo it.")
        }
        .sensoryFeedback(trigger: session.moment) { _, moment in
            guard let moment else { return nil }
            switch moment.kind {
            case .wicket: return .impact(weight: .heavy, intensity: 1)
            case .four, .six: return .impact(weight: .medium, intensity: 0.9)
            case .other: return .impact(flexibility: .soft, intensity: 0.5)
            default: return .impact(weight: .light, intensity: 0.7)
            }
        }
        .onChange(of: session.moment) { _, moment in celebrate(moment) }
        .task {
            #if DEBUG
            if let request = CollabDebug.fieldMapRequest(session) {
                try? await Task.sleep(for: .milliseconds(400))
                action = .shot(request)
            }
            #endif
        }
        .task(id: session.message) {
            guard session.message != nil else { return }
            try? await Task.sleep(for: .seconds(3.5))
            session.message = nil
        }
    }

    private var isShotAction: Bool {
        if case .shot = action { true } else { false }
    }

    private var promptNeedsSheet: Bool {
        session.state.prompt == .newBatter || session.state.prompt == .newBowler
    }

    private var sheetShown: Binding<Bool> {
        Binding(get: { action != nil || promptNeedsSheet },
                set: { if !$0 { action = nil } })
    }

    // MARK: Live

    private var live: some View {
        VStack(spacing: CRSpacing.s) {
            // At large text sizes the header and pulse scroll; the keypad always stays put.
            ViewThatFits(in: .vertical) {
                context
                ScrollView { context.padding(.bottom, CRSpacing.s) }.scrollBounceBehavior(.basedOnSize)
            }
            if let message = session.message {
                ScoringMessageBanner(text: message)
                    .transition(.opacity)
            }
            if !session.wallRules.isEmpty { WallKeys(session: session) }
            Keypad(session: session, action: $action)
        }
        .padding(.horizontal, CRSpacing.m)
        .padding(.bottom, CRSpacing.xs)
        .animation(CRMotion.animation(CRMotion.select, reduceMotion: reduceMotion), value: session.message)
    }

    private var context: some View {
        VStack(spacing: CRSpacing.s) {
            ScoreHeader(session: session, flash: flash, callout: callout)
            Spacer(minLength: 0)
            MatchPulse(session: session)
            Spacer(minLength: 0)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink(value: MatchRoute.scorecard(session.match.id)) {
                Label("Scorecard", systemImage: "list.bullet.rectangle")
            }
            .tint(CRColor.textPrimary)
            .accessibilityIdentifier("scoring.scorecard")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { action = .otherRuns } label: { Label("Other runs (4 run, 5)", systemImage: "plus.circle") }
                Button { session.record(.swapStrike) } label: { Label("Swap strike", systemImage: "arrow.left.arrow.right") }
                Button { action = .changeBowler } label: { Label("Change bowler", systemImage: "arrow.triangle.2.circlepath") }
                Button { action = .retiredHurt } label: { Label("Retired hurt", systemImage: "cross.case") }
                Divider()
                Picker(selection: $shotMode) {
                    ForEach(ShotPromptMode.allCases) { Text($0.title).tag($0) }
                } label: {
                    Label("Ask where the ball went", systemImage: "scope")
                }
                .pickerStyle(.menu)
                Button { onShare(.match) } label: { Label("Share match (view only)", systemImage: "qrcode") }
                Button { onShare(.handover) } label: { Label("Hand over scoring", systemImage: "arrow.left.arrow.right.circle") }
                Button { onLiveLink() } label: { Label("Share live link", systemImage: "dot.radiowaves.left.and.right") }
                Divider()
                Button(role: .destructive) { confirmEndInnings = true } label: { Label("End innings", systemImage: "flag.checkered") }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
            .tint(CRColor.textPrimary)
            .disabled(session.state.prompt != nil)
        }
    }

    private func celebrate(_ moment: ScoringSession.Moment?) {
        guard let moment, moment.isBig else { return }
        let text = switch moment.kind {
        case .four: "FOUR"
        case .six: "SIX"
        default: "WICKET"
        }
        callout = text
        if !reduceMotion {
            withAnimation(.easeIn(duration: 0.06)) { flash = 1 } completion: {
                withAnimation(.easeOut(duration: 0.55)) { flash = 0 }
            }
        }
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            if callout == text { callout = nil }
        }
    }
}

// MARK: - Header

/// Glass header: score, overs, rates, chase, batters, bowler and this over.
struct ScoreHeader: View {
    let session: ScoringSession
    var flash: Double = 0
    var callout: String?

    var body: some View {
        let state = session.state
        let shape = RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous)
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            if let inn = state.currentInnings {
                scoreRow(inn)
                if let chase = MatchText.chase(inn) { chaseRow(inn, chase) }
                Divider().overlay(CRColor.surfaceStroke)
                battersRow(inn, state)
                bowlerRow(inn, state)
                thisOver(state)
            }
        }
        .padding(CRSpacing.m)
        .crGlass(in: shape)
        .overlay(shape.stroke(CRColor.accent.opacity(flash), lineWidth: 3))
        .background(shape.fill(CRColor.accent.opacity(flash * 0.18)))
    }

    private func scoreRow(_ inn: InningsState) -> some View {
        CRAdaptiveStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: CRSpacing.xs) {
                    TeamBadge(team: session.team(inn.battingTeam))
                    Text("Innings \(session.state.innings.count) · \(MatchText.format(session.match.config))")
                        .font(CRFont.micro).foregroundStyle(CRColor.textSecondary)
                }
                HStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
                    Text(MatchText.score(inn)).crNumberFont(44, weight: .bold).foregroundStyle(CRColor.textPrimary)
                        .contentTransition(.numericText())
                    Text("(\(inn.oversText))").crNumberFont(20, weight: .medium).foregroundStyle(CRColor.textSecondary)
                }
                .fixedSize()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(session.teamName(inn.battingTeam)) \(inn.runs) for \(inn.wickets), \(inn.oversText) overs")
            .accessibilityIdentifier("scoring.score")
            Spacer(minLength: 0)
            if let callout {
                Text(callout)
                    .crNumberFont(22, weight: .heavy)
                    .foregroundStyle(callout == "WICKET" ? CRColor.Contact.beaten : CRColor.Contact.middled)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            } else {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(MatchText.rate(inn.runRate)).crNumberFont(20).foregroundStyle(CRColor.textPrimary)
                    CRMicroLabel("CRR")
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Run rate \(MatchText.rate(inn.runRate))")
            }
        }
    }

    private func chaseRow(_ inn: InningsState, _ chase: String) -> some View {
        CRAdaptiveStack(spacing: CRSpacing.xs) {
            Text("Target \(inn.target ?? 0)").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            Text(chase).font(CRFont.caption.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
            Spacer(minLength: 0)
            if let rrr = inn.requiredRunRate {
                Text("RRR \(MatchText.rate(rrr))").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func battersRow(_ inn: InningsState, _ state: MatchState) -> some View {
        CRAdaptiveStack(spacing: CRSpacing.s) {
            batter(state.striker, inn, onStrike: true)
            if state.lastManStanding {
                // House rules: the last batter bats alone and keeps strike.
                Label("Last man standing", systemImage: "figure.cricket")
                    .font(CRFont.caption.weight(.semibold)).foregroundStyle(CRColor.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("scoring.lastManStanding")
            } else {
                batter(state.nonStriker, inn, onStrike: false)
            }
        }
    }

    private func batter(_ id: PlayerID?, _ inn: InningsState, onStrike: Bool) -> some View {
        let line = id.flatMap(inn.batter)
        return HStack(spacing: 6) {
            Image(systemName: onStrike ? "arrowtriangle.right.fill" : "circle")
                .font(.system(size: onStrike ? 12 : 6, weight: .bold))
                .frame(width: 12)
                .foregroundStyle(onStrike ? CRColor.textPrimary : CRColor.textTertiary)
            Text(id.map(session.name) ?? "New batter")
                .font(onStrike ? CRFont.headline : CRFont.callout)
                .foregroundStyle(id == nil ? CRColor.textSecondary : onStrike ? CRColor.textPrimary : CRColor.textSecondary)
                .lineLimit(2)
            if let line {
                Text("\(line.runs)").crNumberFont(17, weight: .bold).foregroundStyle(CRColor.textPrimary)
                Text("(\(line.balls))").crNumberFont(13, weight: .medium).foregroundStyle(CRColor.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(id.map { "\(session.name($0))\(onStrike ? ", on strike" : ""), \(line?.runs ?? 0) off \(line?.balls ?? 0)" } ?? "Waiting for new batter")
    }

    private func bowlerRow(_ inn: InningsState, _ state: MatchState) -> some View {
        HStack(spacing: CRSpacing.xs) {
            Image(systemName: "cricket.ball.fill").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                .frame(width: 12)
            Text(state.bowler.map(session.name) ?? "Next bowler")
                .font(CRFont.callout).foregroundStyle(state.bowler == nil ? CRColor.textTertiary : CRColor.textSecondary)
                .lineLimit(1)
            Spacer()
            if let line = state.bowler.flatMap(inn.bowler) {
                Text(MatchText.figures(line)).crNumberFont(15).foregroundStyle(CRColor.textPrimary)
                    .accessibilityLabel("\(line.oversText) overs, \(line.maidens) maidens, \(line.runsConceded) runs, \(line.wickets) wickets")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func thisOver(_ state: MatchState) -> some View {
        // A completed over with no prompt pending means the next over hasn't started yet.
        let over = state.thisOver.flatMap { $0.isComplete && state.prompt == nil ? nil : $0 }
        return CRAdaptiveStack(spacing: CRSpacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                CRMicroLabel(over.map { $0.isComplete ? "Over \($0.number)" : "This over" } ?? "This over")
                if state.isFreeHit {
                    // House rules: only a run out can dismiss off this ball.
                    Text("FREE HIT").crNumberFont(12, weight: .heavy).foregroundStyle(CRColor.warning)
                        .accessibilityLabel("Free hit: only a run out counts")
                        .accessibilityIdentifier("scoring.freeHit")
                }
            }
            .frame(minWidth: 74, alignment: .leading)
            .fixedSize()
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if let over, !over.balls.isEmpty {
                            ForEach(Array(over.balls.enumerated()), id: \.offset) { i, ball in
                                BallChip(ball: ball, isLatest: i == over.balls.count - 1 && !over.isComplete, size: 30).id(i)
                            }
                        } else {
                            Text("New over").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                                .frame(height: 30)
                        }
                    }
                }
                .onChange(of: over?.balls.count) { _, count in
                    if let count, count > 0 { proxy.scrollTo(count - 1, anchor: .trailing) }
                }
            }
            if let over, !over.balls.isEmpty {
                Text("\(over.runs)").crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textSecondary)
                    .accessibilityLabel("\(over.runs) runs this over")
            }
        }
    }
}

// MARK: - Between header and keys

/// Partnership and the last few overs: context without a wall of stats.
struct MatchPulse: View {
    let session: ScoringSession

    var body: some View {
        if let inn = session.innings {
            let lastWicket = inn.fallOfWickets.last
            let partnership = inn.runs - (lastWicket?.runs ?? 0)
            let balls = inn.legalBalls - (lastWicket?.ballsIntoInnings ?? 0)
            let recent = inn.overs.filter(\.isComplete).suffix(4)
            HStack(alignment: .top, spacing: CRSpacing.m) {
                VStack(alignment: .leading, spacing: 2) {
                    CRMicroLabel("Partnership")
                    Text("\(partnership) (\(balls))").crNumberFont(17).foregroundStyle(CRColor.textPrimary)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                if !recent.isEmpty {
                    VStack(alignment: .trailing, spacing: 4) {
                        CRMicroLabel("Recent overs")
                        HStack(spacing: 6) {
                            ForEach(Array(recent), id: \.number) { over in
                                VStack(spacing: 0) {
                                    Text("\(over.runs)\(over.wickets > 0 ? "/\(over.wickets)" : "")")
                                        .crNumberFont(15, weight: .bold)
                                        .foregroundStyle(over.wickets > 0 ? CRColor.Contact.beaten : CRColor.textPrimary)
                                    Text("ov \(over.number)").font(CRFont.micro).foregroundStyle(CRColor.textTertiary)
                                }
                                .frame(minWidth: 38)
                                .padding(.vertical, 4)
                                .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous))
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Over \(over.number): \(over.runs) runs, \(over.wickets) wickets")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, CRSpacing.xs)
        }
    }
}

// MARK: - House-rule keys

/// Box cricket (Cycle 2 #6): one tap per configured wall or roof, above the keypad and as tall
/// as its keys, so a wall hit is as quick as a single. "Roof OUT" records out caught (not out on
/// a free hit, where the key says so).
struct WallKeys: View {
    let session: ScoringSession

    var body: some View {
        HStack(spacing: CRSpacing.xs) {
            ForEach(session.wallRules, id: \.zone) { zone, rule in
                let out = rule.out && !session.state.isFreeHit
                Button { session.hitWall(zone) } label: {
                    VStack(spacing: 0) {
                        Text(out ? "OUT" : "+\(rule.out ? 0 : rule.runs)").crNumberFont(22, weight: .heavy)
                        Text(zone.title).font(CRFont.micro).opacity(0.85)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(out ? CRColor.Contact.onBeaten : CRColor.textPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(KeyStyle(fill: out ? CRColor.Contact.beaten.opacity(0.85) : CRColor.accent.opacity(0.14),
                                      stroke: out ? .clear : CRColor.accent.opacity(0.45)))
                .accessibilityLabel(out ? "\(zone.title): out caught" : "\(zone.title): \(rule.out ? 0 : rule.runs) \(rule.runs == 1 ? "run" : "runs")")
                .accessibilityIdentifier("scoring.key.wall.\(zone.rawValue)")
                .accessibilityHint("Records the ball")
                .accessibilityShowsLargeContentViewer()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: - Keypad

struct Keypad: View {
    let session: ScoringSession
    @Binding var action: PadAction?
    @AppStorage(ShotPromptMode.storageKey) private var shotMode: ShotPromptMode = .always

    private let columns = Array(repeating: GridItem(.flexible(), spacing: CRSpacing.xs), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: CRSpacing.xs) {
            runKey(0, caption: "dot")
            runKey(1)
            runKey(2)
            runKey(3)
            runKey(4, caption: "four")
            runKey(6, caption: "six")
            extraKey("Wd", caption: "wide", kind: .wide)
            extraKey("Nb", caption: "no ball", kind: .noBall)
            extraKey("Bye", caption: "byes", kind: .bye)
            extraKey("LB", caption: "leg byes", kind: .legBye)
            Button { action = .wicket } label: {
                keyLabel("OUT", caption: "wicket", fg: CRColor.Contact.onBeaten, size: 22, weight: .heavy)
            }
            .buttonStyle(KeyStyle(fill: CRColor.Contact.beaten, stroke: .clear))
            .accessibilityLabel("Wicket")
            .accessibilityIdentifier("scoring.key.out")
            .accessibilityHint("Choose how the batter was out")
            .accessibilityShowsLargeContentViewer()
            Button { session.undo() } label: {
                VStack(spacing: 2) {
                    Image(systemName: "arrow.uturn.backward").font(.system(size: 20, weight: .bold))
                    Text(session.undoRevertsEdit ? "Undo edit" : "Undo").font(CRFont.micro)
                }
                .foregroundStyle(CRColor.textPrimary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(KeyStyle(fill: .clear, stroke: CRColor.textTertiary))
            .disabled(!session.canUndo)
            .accessibilityLabel(session.undoRevertsEdit ? "Undo last edit" : "Undo last ball")
            .accessibilityIdentifier("scoring.key.undo")
            .accessibilityShowsLargeContentViewer()
        }
        // The keys are already big (78 pt, 30 pt numerals). Past XXXL they'd stop fitting four
        // across, so they stop growing there and a long press shows the Large Content Viewer.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func runKey(_ runs: Int, caption: String? = nil) -> some View {
        Button {
            let ball: BallEvent = runs == 4 ? .four : runs == 6 ? .six : .runs(runs)
            let striker = session.state.striker
            // The ball is recorded first, so the field map never slows the pad down.
            if session.record(.ball(ball)), let striker, shotMode.asks(runs: runs, boundary: ball.isBoundary) {
                action = .shot(ShotRequest(eventIndex: session.match.events.count - 1, batter: striker, runs: runs, boundary: ball.isBoundary))
            }
        } label: {
            keyLabel("\(runs)", caption: caption, fg: CRColor.textPrimary, size: 30, weight: .bold)
        }
        .buttonStyle(KeyStyle(fill: CRColor.surface, stroke: runs >= 4 ? CRColor.Contact.middled.opacity(0.6) : CRColor.surfaceStroke))
        .accessibilityLabel(runs == 0 ? "Dot ball" : runs == 4 ? "Four" : runs == 6 ? "Six" : "\(runs) \(runs == 1 ? "run" : "runs")")
        .accessibilityIdentifier("scoring.key.\(runs)")
        .accessibilityHint("Records the ball")
        .accessibilityShowsLargeContentViewer()
    }

    private func extraKey(_ title: String, caption: String, kind: ExtraKind) -> some View {
        Button { action = .extra(kind) } label: {
            keyLabel(title, caption: caption, fg: CRColor.warning, size: 22, weight: .bold)
        }
        .buttonStyle(KeyStyle(fill: CRColor.warning.opacity(0.1), stroke: CRColor.warning.opacity(0.35)))
        .accessibilityLabel(caption.capitalized)
        .accessibilityIdentifier("scoring.key.\(kind.rawValue)")
        .accessibilityHint("Choose the runs with it")
        .accessibilityShowsLargeContentViewer()
    }

    private func keyLabel(_ title: String, caption: String?, fg: Color, size: CGFloat, weight: Font.Weight) -> some View {
        VStack(spacing: 0) {
            Text(title).crNumberFont(size, weight: weight)
            if let caption { Text(caption).font(CRFont.micro).opacity(0.85) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(fg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct KeyStyle: ButtonStyle {
    let fill: Color
    let stroke: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: CRRadius.control + 4, style: .continuous)
        configuration.label
            .frame(minHeight: 78)
            .background(fill, in: shape)
            .overlay(shape.stroke(stroke, lineWidth: 1))
            .overlay(shape.fill(Color.white.opacity(configuration.isPressed ? 0.08 : 0)))
            .scaleEffect(configuration.isPressed && !UIAccessibility.isReduceMotionEnabled ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.35)
            .animation(CRMotion.select, value: configuration.isPressed)
            .contentShape(shape)
    }
}
