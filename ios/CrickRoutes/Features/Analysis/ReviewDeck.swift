import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// A deck of balls to confirm, correct or throw out. Each decision updates skills and
/// insights straight away. Swipe right = looks right, swipe left = skip for now.
struct ReviewDeck: View {
    let model: AnalysisModel
    var startInFixMode = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Snapshot taken when the deck opens, so cards don't reshuffle as labels change.
    @State private var remaining: [String] = []
    @State private var done: [String] = []
    @State private var total = 0
    @State private var fixing = false
    @State private var draft = Draft()
    @State private var drag: CGSize = .zero
    @State private var loaded = false

    private static let swipeThreshold: CGFloat = 110

    var body: some View {
        NavigationStack {
            VStack(spacing: CRSpacing.s) {
                storageNote
                if let id = remaining.first, let d = delivery(id) {
                    VideoStage(model: model)
                    ScrollView {
                        card(d)
                            .offset(x: drag.width)
                            .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag.width / 24)))
                            .gesture(swipe(d), including: fixing ? .subviews : .all)
                            .id(d.id)
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .scale(scale: 0.96).combined(with: .opacity),
                                removal: .opacity))
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    actions(d)
                } else if loaded {
                    finished
                }
            }
            .padding(.horizontal, CRSpacing.m)
            .padding(.bottom, CRSpacing.s)
            .background(CRColor.background)
            .navigationTitle(loaded && !remaining.isEmpty ? "Ball \(done.count + 1) of \(total)" : "Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                        .disabled(done.isEmpty || !model.canUndoReview)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(CRFont.headline)
                        .accessibilityIdentifier("reviewDeck.done")
                }
            }
        }
        .presentationBackground(CRColor.background)
        .onAppear(perform: load)
        .onDisappear {
            model.playback.pause()
            model.clearFilters()
        }
    }

    // MARK: Pieces

    private var storageNote: some View {
        Label(model.persistsEdits
              ? "Changes are saved on this phone as you go."
              : "Example session: changes last until you close the app and aren't saved.",
              systemImage: model.persistsEdits ? "internaldrive" : "info.circle")
            .font(CRFont.caption)
            .foregroundStyle(model.persistsEdits ? CRColor.textSecondary : CRColor.simulated)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, CRSpacing.xs)
    }

    private func card(_ d: Delivery) -> some View {
        let zones = model.zones(of: d)
        let confidence = ReviewQueue.reviewConfidence(d)
        return VStack(alignment: .leading, spacing: CRSpacing.m) {
            CRAdaptiveStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ball \(d.index)").font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                    Text("\(Copy.bowler(model.bowler(of: d))) · \(Copy.time(d.timing.release ?? d.timing.start))")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Spacer()
                CRFitRow(spacing: CRSpacing.xxs) {
                    // The least sure of this ball's shot, contact and overall reading.
                    ConfidenceBadge(value: confidence, simulated: model.result.engine.isSimulated)
                    if model.result.engine.isSimulated { CRSimulatedTag() }
                }
            }
            if !fixing {
                Text(confidence < ReviewQueue.lowConfidence
                     ? "We weren't sure about this one. Play the ball above and check what we saw."
                     : "Play the ball above. Does this match what happened?")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Grid(alignment: .leading, horizontalSpacing: CRSpacing.m, verticalSpacing: CRSpacing.m) {
                GridRow {
                    fact("Length", zones.map { Copy.length($0.length) }, zones?.confidence)
                    fact("Line", zones.map { Copy.line($0.line) }, zones?.confidence)
                }
                if !fixing {
                    GridRow {
                        fact("Shot", d.shot?.type.map { Copy.shot($0.value) }, d.shot?.type)
                        fact("Contact", d.contact?.quality.map { ReviewCopy.quality($0.value) }, d.contact?.quality)
                    }
                    GridRow {
                        fact("Runs", d.outcome?.runs.map { $0.value == 0 ? "Dot" : "\($0.value)" }, d.outcome?.runs,
                             missing: "Not labelled")
                        fact("Out?", d.outcome?.dismissal.map { ReviewCopy.dismissal($0.value) }, d.outcome?.dismissal,
                             missing: "Not labelled")
                    }
                }
            }

            if fixing { editor }
        }
        .crCard()
        .overlay(alignment: .topTrailing) { swipeHint }
        .accessibilityElement(children: .contain)
        .accessibilityActions {
            Button("Looks right") { act(.confirm, on: d) }
            Button("Fix details") { startFixing(d) }
            Button("Not a delivery") { act(.reject, on: d) }
            Button("Skip for now") { skip() }
        }
    }

    @ViewBuilder
    private var swipeHint: some View {
        if abs(drag.width) > 20 {
            let right = drag.width > 0
            Label(right ? "Looks right" : "Skip", systemImage: right ? "checkmark.circle.fill" : "arrow.uturn.forward.circle")
                .font(CRFont.caption.weight(.semibold))
                .foregroundStyle(right ? CRColor.Contact.middled : CRColor.textSecondary)
                .padding(8)
                .background(CRColor.surface, in: Capsule())
                .opacity(min(1, abs(drag.width) / Self.swipeThreshold))
                .padding(CRSpacing.s)
                .accessibilityHidden(true)
        }
    }

    private static let notMeasured = "Not measured"

    private func fact<V>(_ label: String, _ text: String?, _ m: Measured<V>?, missing: String = ReviewDeck.notMeasured) -> some View {
        fact(label, text, m?.confidence, userLabelled: m?.source == .userLabeled, missing: missing)
    }

    private func fact(_ label: String, _ text: String?, _ confidence: Double?, userLabelled: Bool = false,
                      missing: String = ReviewDeck.notMeasured) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            CRMicroLabel(label)
            if let text {
                Text(text).font(CRFont.headline)
                    .foregroundStyle(CRColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else if missing != Self.notMeasured {
                Text(missing).font(CRFont.headline).foregroundStyle(CRColor.textTertiary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            if userLabelled {
                Label("You labelled", systemImage: "hand.tap").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            } else if text != nil || missing == Self.notMeasured {
                // A measured fact carries its badge; one we couldn't measure says so, with no number.
                ConfidenceBadge(measurement: text == nil ? nil : (confidence ?? 0),
                                simulated: model.result.engine.isSimulated)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Editor

    private struct Draft: Equatable {
        var shot: ShotType?
        var quality: ContactQuality?
        var runs: Int?
        var dismissal: Dismissal?
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                CRMicroLabel("Shot")
                Menu {
                    Picker("Shot", selection: $draft.shot) {
                        ForEach(ShotType.knownCases.filter { $0 != .other }, id: \.self) { s in
                            Text(Copy.shot(s)).tag(Optional(s))
                        }
                        Text("Other shot").tag(Optional(ShotType.other))
                    }
                } label: {
                    HStack {
                        Text(draft.shot.map(Copy.shot) ?? "Choose shot").font(CRFont.headline)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                    .foregroundStyle(CRColor.textPrimary)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(CRColor.background, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                }
                .accessibilityLabel("Shot, \(draft.shot.map(Copy.shot) ?? "not set")")
                .onChange(of: draft.shot) { _, shot in
                    if shot == .leave { draft.quality = .noContact }
                }
            }

            chips("Contact", ReviewCopy.qualities, selected: draft.quality) { q in
                (ReviewCopy.quality(q), ContactCategory(q).symbol, ContactCategory(q).color)
            } set: { draft.quality = $0 }

            chips("Runs", [0, 1, 2, 3, 4, 6], selected: draft.runs) { r in
                (r == 0 ? "Dot" : "\(r)", nil, nil)
            } set: { draft.runs = $0 }

            chips("Out?", ReviewCopy.dismissals, selected: draft.dismissal) { d in
                (ReviewCopy.dismissal(d), nil, nil)
            } set: { draft.dismissal = $0 }
        }
    }

    private func chips<T: Hashable>(_ title: String, _ options: [T], selected: T?,
                                    describe: @escaping (T) -> (String, String?, Color?),
                                    set: @escaping (T) -> Void) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel(title)
            DrillTagLayout(spacing: CRSpacing.xs) {
                ForEach(options, id: \.self) { option in
                    let (text, symbol, tint) = describe(option)
                    let on = option == selected
                    Button { set(option) } label: {
                        HStack(spacing: 5) {
                            if let symbol {
                                Image(systemName: symbol).imageScale(.small)
                                    .foregroundStyle(on ? CRColor.onAccent : (tint ?? CRColor.textPrimary))
                            }
                            Text(text)
                        }
                        .font(CRFont.caption)
                        .padding(.horizontal, 12).frame(minHeight: 36)
                        .foregroundStyle(on ? CRColor.onAccent : CRColor.textPrimary)
                        .background(on ? AnyShapeStyle(CRColor.accent) : AnyShapeStyle(CRColor.background), in: Capsule())
                        .overlay(Capsule().stroke(on ? .clear : CRColor.surfaceStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title): \(text)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func actions(_ d: Delivery) -> some View {
        if fixing {
            HStack(spacing: CRSpacing.s) {
                Button("Cancel") { withAnimation(animation) { fixing = false } }
                    .buttonStyle(CRSecondaryButtonStyle())
                Button { saveCorrection(d) } label: { Label("Save", systemImage: "checkmark") }
                    .buttonStyle(CRPrimaryButtonStyle())
            }
        } else {
            CRAdaptiveStack(spacing: CRSpacing.s) {
                deckButton("Not a ball", symbol: "xmark", hint: "Removes it from every stat") { act(.reject, on: d) }
                deckButton("Fix", symbol: "pencil", hint: "Correct the shot, contact, runs or dismissal") { startFixing(d) }
                Button { act(.confirm, on: d) } label: { Label("Looks right", systemImage: "checkmark") }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .accessibilityHint("Confirms this ball. You can also swipe the card right.")
            }
        }
    }

    private func deckButton(_ title: String, symbol: String, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                Text(title).font(CRFont.caption)
            }
            .foregroundStyle(CRColor.textPrimary)
            .frame(minWidth: 76, minHeight: 54)
            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil)
            .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
    }

    private var finished: some View {
        VStack(spacing: CRSpacing.m) {
            Spacer()
            Image(systemName: "checkmark.seal").font(.system(size: 44, weight: .medium))
                .foregroundStyle(CRColor.Contact.middled)
            Text(done.isEmpty ? "Nothing to review" : "All caught up").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
            Text(done.isEmpty
                 ? "Every ball in this session is confirmed or confidently measured."
                 : "You reviewed \(done.count) \(done.count == 1 ? "ball" : "balls"). Skills and insights now use your labels.")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button("Done") { dismiss() }.buttonStyle(CRPrimaryButtonStyle())
        }
    }

    private var animation: Animation { CRMotion.animation(CRMotion.select, reduceMotion: reduceMotion) }

    private func swipe(_ d: Delivery) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { drag = CGSize(width: $0.translation.width, height: 0) }
            .onEnded { value in
                let dx = value.translation.width
                if dx > Self.swipeThreshold {
                    act(.confirm, on: d)
                } else if dx < -Self.swipeThreshold {
                    skip()
                } else {
                    withAnimation(animation) { drag = .zero }
                }
            }
    }

    private func load() {
        guard !loaded else { return }
        remaining = model.reviewQueue.map(\.id)
        total = remaining.count
        loaded = true
        focusCurrent()
        if startInFixMode, let id = remaining.first, let d = delivery(id) { startFixing(d) }
    }

    private func delivery(_ id: String) -> Delivery? {
        model.result.deliveries.first { $0.id == id }
    }

    /// Cue the video to the current ball and stop at its end.
    private func focusCurrent() {
        guard let id = remaining.first, let d = delivery(id) else { model.clearFilters(); return }
        model.playEvidence([id], title: "Reviewing ball \(d.index)", autoplay: false)
    }

    private func act(_ action: ReviewAction, on d: Delivery) {
        model.playback.pause()
        model.review(action, deliveryId: d.id)
        advance()
    }

    private func advance() {
        withAnimation(animation) {
            if !remaining.isEmpty { done.append(remaining.removeFirst()) }
            drag = .zero
            fixing = false
        }
        focusCurrent()
    }

    private func skip() {
        guard remaining.count > 1 else { withAnimation(animation) { drag = .zero }; return }
        model.playback.pause()
        withAnimation(animation) {
            remaining.append(remaining.removeFirst())
            drag = .zero
        }
        focusCurrent()
    }

    private func undo() {
        guard let last = done.popLast() else { return }
        model.undoReview()
        withAnimation(animation) {
            remaining.insert(last, at: 0)
            fixing = false
        }
        focusCurrent()
    }

    private func startFixing(_ d: Delivery) {
        draft = Draft(shot: d.shot?.type?.value, quality: d.contact?.quality?.value,
                      runs: d.outcome?.runs?.value, dismissal: d.outcome?.dismissal?.value)
        withAnimation(animation) { fixing = true }
    }

    private func saveCorrection(_ d: Delivery) {
        act(.correct(DeliveryCorrection(shotType: draft.shot, contactQuality: draft.quality,
                                        runs: draft.runs, dismissal: draft.dismissal)), on: d)
    }
}

/// Wording for review fields that the rest of the app doesn't show.
enum ReviewCopy {
    static let qualities: [ContactQuality] = [.middled, .thickEdge, .thinEdge, .beaten, .pads, .noContact]
    static let dismissals: [Dismissal] = [.none, .bowled, .caught, .lbw, .stumped, .runOut, .other]

    static func quality(_ q: ContactQuality) -> String {
        switch q {
        case .middled: "Middled"
        case .thickEdge: "Thick edge"
        case .thinEdge: "Thin edge"
        case .beaten: "Beaten"
        case .pads: "Hit pad"
        case .noContact: "No contact"
        case .unknown: "Unknown"
        }
    }

    static func dismissal(_ d: Dismissal) -> String {
        switch d {
        case .none: "Not out"
        case .bowled: "Bowled"
        case .caught: "Caught"
        case .lbw: "LBW"
        case .stumped: "Stumped"
        case .runOut: "Run out"
        case .other: "Other"
        case .unknown: "Unknown"
        }
    }
}

extension ContactCategory {
    /// Category for a contact quality on its own (used by the review editor).
    init(_ q: ContactQuality) {
        switch q {
        case .middled: self = .middled
        case .thickEdge, .thinEdge: self = .edged
        case .beaten: self = .beaten
        case .pads: self = .pads
        default: self = .left
        }
    }
}
