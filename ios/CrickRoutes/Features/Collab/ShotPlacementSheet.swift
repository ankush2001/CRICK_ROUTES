import SwiftUI
import CRContract
import CRScoring
import CRDesign

/// When the field map opens after a scoring key. Scoring speed comes first: Skip is one tap
/// and "Never" turns it off.
enum ShotPromptMode: String, CaseIterable, Identifiable {
    case always, boundaries, never

    static let storageKey = "scoring.shotPrompt"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .always: "Always"
        case .boundaries: "Boundaries only"
        case .never: "Never"
        }
    }

    /// Asked after runs off the bat (1, 2, 3, 4, 6); dots are never asked.
    func asks(runs: Int, boundary: Bool) -> Bool {
        switch self {
        case .always: runs > 0
        case .boundaries: boundary
        case .never: false
        }
    }
}

/// The ball the field map is for: recorded already, so the pad never waits on the sheet.
struct ShotRequest: Equatable {
    let eventIndex: Int
    let batter: PlayerID
    let runs: Int
    let boundary: Bool
}

/// "Where did it go?": tap the field, adjust the stroke, Save. Skip leaves the ball as it is.
/// VoiceOver users pick a region from a list instead of the drawing.
struct ShotPlacementSheet: View {
    let session: ScoringSession
    let request: ShotRequest
    let done: () -> Void

    @AppStorage(ShotPromptMode.storageKey) private var mode: ShotPromptMode = .always
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var placement: ShotPlacement?
    @State private var listMode = false

    private var hand: BattingHand? { session.match.player(request.batter)?.battingHand }

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            header
            if voiceOver || listMode {
                regionList
            } else {
                field
            }
            distanceRow
            strokeRow
            footer
        }
        .padding(.horizontal, CRSpacing.m)
        .padding(.bottom, CRSpacing.s)
        .frame(maxHeight: .infinity, alignment: .top)
        .navigationTitle("Where did it go?")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Skip", action: done)
                    .tint(CRColor.textPrimary)
                    .accessibilityIdentifier("fieldMap.skip")
                    .accessibilityHint("Keeps the ball without a placement")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .fontWeight(.semibold)
                    .tint(CRColor.accent)
                    .disabled(placement == nil)
                    .accessibilityIdentifier("fieldMap.save")
            }
        }
        .onAppear {
            // Re-opening a placed ball (not used by the pad today) shows what's stored.
            let events = session.match.events
            if events.indices.contains(request.eventIndex), case let .ball(ball) = events[request.eventIndex] { placement = ball.shot }
        }
    }

    private var header: some View {
        HStack(spacing: CRSpacing.xs) {
            Text(session.name(request.batter)).font(CRFont.headline).foregroundStyle(CRColor.textPrimary).lineLimit(1)
            Text(runsText).crNumberFont(15, weight: .bold)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .foregroundStyle(request.boundary ? CRColor.onAccent : CRColor.textPrimary)
                .background(request.boundary ? CRColor.Contact.middled : CRColor.surface, in: Capsule())
            Spacer()
            if !voiceOver {
                Button(listMode ? "Map" : "List") { listMode.toggle() }
                    .font(CRFont.callout.weight(.semibold))
                    .tint(CRColor.textSecondary)
                    .accessibilityLabel(listMode ? "Show the field map" : "Pick a region from a list")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var runsText: String {
        request.boundary ? (request.runs == 6 ? "SIX" : "FOUR") : "\(request.runs) \(request.runs == 1 ? "run" : "runs")"
    }

    // MARK: Field

    private var field: some View {
        VStack(spacing: CRSpacing.xxs) {
            GeometryReader { geo in
                FieldMapCanvas(hand: hand, highlight: placement?.region, marker: placement)
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { value in
                        place(FieldGeometry(size: geo.size).placement(at: value.location, hand: hand))
                    })
            }
            .aspectRatio(0.92, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Field map")
            .accessibilityValue(placement.map { "\($0.region.title), \($0.distance.title)" } ?? "Nothing placed")
            .accessibilityHint("Turn on the region list to place the ball with VoiceOver")
            .accessibilityIdentifier("fieldMap")
            FieldSidesLabel(hand: hand)
        }
    }

    private var regionList: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: CRSpacing.xs), GridItem(.flexible())], spacing: CRSpacing.xs) {
                ForEach(ShotRegion.allCases, id: \.self) { region in
                    let selected = placement?.region == region
                    Button {
                        place(ShotPlacement(angleDeg: region.centreAngle, distance: placement?.distance ?? (request.boundary ? .boundary : .outer)))
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(region.title).font(CRFont.callout.weight(.semibold))
                            Text(region.isOffSide ? "Off side" : region == .straight ? "Straight" : "Leg side")
                                .font(CRFont.micro).opacity(0.75)
                        }
                        .foregroundStyle(selected ? CRColor.onAccent : CRColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .padding(.horizontal, CRSpacing.s)
                        .background(selected ? CRColor.accent : CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .frame(maxHeight: 330)
    }

    // MARK: Distance and stroke

    @ViewBuilder
    private var distanceRow: some View {
        if let placement {
            Picker("Distance", selection: Binding(get: { placement.distance }, set: { self.placement?.distance = $0 })) {
                ForEach(ShotDistance.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(request.boundary)
            .accessibilityHint(request.boundary ? "A boundary always reaches the rope" : "")
        }
    }

    private var strokeRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CRSpacing.xs) {
                    ForEach(StrokeType.allCases, id: \.self) { type in
                        let selected = placement?.type == type
                        Button { placement?.type = type } label: {
                            Text(type.title)
                                .font(CRFont.callout.weight(.semibold))
                                .foregroundStyle(selected ? CRColor.onAccent : CRColor.textPrimary)
                                .padding(.horizontal, 14).frame(minHeight: 40)
                                .background(selected ? CRColor.accent : CRColor.surface, in: Capsule())
                                .overlay(Capsule().stroke(CRColor.surfaceStroke, lineWidth: selected ? 0 : 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(placement == nil)
                        .opacity(placement == nil ? 0.4 : 1)
                        .id(type)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .onChange(of: placement?.type) { _, type in
                if let type { withAnimation { proxy.scrollTo(type, anchor: .center) } }
            }
        }
        .accessibilityLabel("Stroke")
    }

    private var footer: some View {
        HStack {
            Text(placement == nil ? "Tap where the ball went." : "Stroke picked from the region; change it if needed.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            Spacer(minLength: CRSpacing.xs)
            Menu {
                Picker("Ask where it went", selection: $mode) {
                    ForEach(ShotPromptMode.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                Label("Ask: \(mode.title)", systemImage: "slider.horizontal.3")
                    .font(CRFont.caption.weight(.semibold))
            }
            .tint(CRColor.textSecondary)
            .accessibilityLabel("Ask where the ball went: \(mode.title)")
        }
    }

    // MARK: Actions

    private func place(_ p: ShotPlacement) {
        var p = p
        if request.boundary { p.distance = .boundary }
        // Keep a stroke the scorer already picked; otherwise preselect from the region.
        p.type = placement?.region == p.region ? placement?.type ?? p.region.defaultShot : p.region.defaultShot
        placement = p
    }

    private func save() {
        guard let placement else { return }
        session.setShot(placement, forEventAt: request.eventIndex)
        done()
    }
}
