import SwiftUI
import CRContract
import CRDesign

/// The "Analyse" tab: a four-step flow in one screen, with a stepper the user can tap back through.
struct NewAnalysisScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var flow: NewAnalysisFlow?
    @State private var path: [SessionRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let flow {
                    FlowContent(flow: flow, openSession: { path.append(SessionRoute(id: $0)) })
                } else {
                    Color.clear
                }
            }
            .background(CRColor.background)
            .navigationTitle("New analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SessionsScreen() } label: {
                        Label("History", systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            .navigationDestination(for: SessionRoute.self) { SessionAnalysisRoute(sessionId: $0.id) }
        }
        .task {
            guard flow == nil else { return }
            let f = NewAnalysisFlow(env: env)
            flow = f
            consumePendingBatter()
            if let path = LaunchOptions.importVideo {
                // Copy so the flow can take ownership of the file like a real import.
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("launch-\(UUID().uuidString).\((path as NSString).pathExtension)")
                try? FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: tmp)
                f.go(to: .source)
                await f.importVideo(at: tmp)
                if LaunchOptions.autoRun { f.startPipeline() }
            }
        }
        .onChange(of: env.pendingAnalysisBatter) { consumePendingBatter() }
    }

    /// A player profile asked for a new analysis of that player.
    private func consumePendingBatter() {
        guard let flow, let id = env.pendingAnalysisBatter else { return }
        env.pendingAnalysisBatter = nil
        guard !flow.isBusy else { return }
        path = []
        flow.startNewAnalysis(batterID: id)
    }
}

private struct FlowContent: View {
    @Bindable var flow: NewAnalysisFlow
    let openSession: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            FlowStepper(flow: flow)
                .padding(.horizontal, CRSpacing.m)
                .padding(.vertical, CRSpacing.s)
            Group {
                switch flow.step {
                case .setup: SetupStep(flow: flow)
                case .source: SourceStep(flow: flow)
                case .preview: PreviewStep(flow: flow)
                case .pipeline: PipelineStep(flow: flow, openSession: openSession)
                }
            }
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                              removal: .opacity))
        }
        .animation(reduceMotion ? CRMotion.reduced : CRMotion.sheet, value: flow.step)
    }
}

/// Step indicator. Completed steps are tappable to go back.
private struct FlowStepper: View {
    let flow: NewAnalysisFlow
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            steps
            // Four labels can't share a row at accessibility sizes; name the current step instead.
            if typeSize.isAccessibilitySize {
                Text("Step \(flow.step.rawValue + 1) of 4 · \(flow.step.title)")
                    .font(CRFont.caption).foregroundStyle(CRColor.textPrimary)
                    .accessibilityHidden(true)
            }
        }
    }

    private var steps: some View {
        HStack(spacing: CRSpacing.xs) {
            ForEach(NewAnalysisFlow.Step.allCases, id: \.self) { step in
                let state: StepState = step < flow.step ? .done : (step == flow.step ? .current : .upcoming)
                Button { flow.go(to: step) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule()
                            .fill(state == .upcoming ? AnyShapeStyle(CRColor.surface) : AnyShapeStyle(CRColor.accent))
                            .opacity(state == .done ? 0.55 : 1)
                            .frame(height: 4)
                        if !typeSize.isAccessibilitySize {
                            Text(step.title)
                                .font(CRFont.caption)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .foregroundStyle(state == .current ? CRColor.textPrimary
                                                 : state == .done ? CRColor.textSecondary : CRColor.textTertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(state == .upcoming)
                .allowsHitTesting(!flow.isBusy)
                .accessibilityLabel("\(step.title), step \(step.rawValue + 1) of 4")
                .accessibilityValue(state == .current ? "Current" : state == .done ? "Done" : "Not started")
                .accessibilityHint(state == .done ? "Goes back to this step" : "")
            }
        }
    }

    private enum StepState { case done, current, upcoming }
}

// MARK: - Step 1: session setup

private struct SetupStep: View {
    @Bindable var flow: NewAnalysisFlow
    @State private var addingBowler = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tell us about the session").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                    Text("This decides which measurements we can trust.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                }

                section("Session") {
                    Picker("Session", selection: $flow.setup.mode) {
                        Text("Nets").tag(SessionMode.nets)
                        Text("Bowling machine").tag(SessionMode.bowlingMachine)
                        Text("Match").tag(SessionMode.match)
                    }
                    .pickerStyle(.segmented)
                }

                section("Who's batting?") {
                    BatterRow(flow: flow)
                }

                section("Batting hand") {
                    Picker("Batting hand", selection: $flow.setup.battingHand) {
                        Text("Right-handed").tag(BattingHand.right)
                        Text("Left-handed").tag(BattingHand.left)
                    }
                    .pickerStyle(.segmented)
                }

                section("Camera") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: CRSpacing.xs), GridItem(.flexible())], spacing: CRSpacing.xs) {
                        cameraOption(.sideOnOff, "Side-on", "figure.cricket", "Best for footwork and head")
                        cameraOption(.behindBowler, "Behind bowler", "arrow.up.to.line", "Best for line and length")
                        cameraOption(.behindBatter, "Behind batter", "arrow.down.to.line", "Good for line")
                        cameraOption(.unknown, "Not sure", "questionmark", "We'll do our best")
                    }
                    Toggle(isOn: $flow.setup.onTripod) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Phone was on a tripod or fixed").font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                            Text("A still camera is needed for an accurate pitch map.").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        }
                    }
                    .tint(CRColor.accent)
                    .padding(.top, CRSpacing.xs)
                }

                section("Bowlers") {
                    VStack(spacing: CRSpacing.xs) {
                        ForEach(flow.setup.bowlers) { b in
                            HStack {
                                Image(systemName: b.type == .spin ? "tornado" : (b.type == .machine ? "gearshape.fill" : "bolt.fill"))
                                    .foregroundStyle(CRColor.accent).frame(width: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(b.name?.isEmpty == false ? b.name! : "Unnamed bowler").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                                    Text(bowlerDetail(b)).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                                }
                                Spacer()
                                if flow.setup.bowlers.count > 1 {
                                    Button { flow.removeBowler(b.id) } label: { Image(systemName: "minus.circle.fill") }
                                        .foregroundStyle(CRColor.textTertiary)
                                        .accessibilityLabel("Remove \(b.name ?? "bowler")")
                                }
                            }
                            .crCard(padding: CRSpacing.s)
                        }
                        Button { addingBowler = true } label: { Label("Add bowler", systemImage: "plus") }
                            .buttonStyle(CRSecondaryButtonStyle())
                    }
                }

                Button("Continue") { flow.go(to: .source) }
                    .buttonStyle(CRPrimaryButtonStyle())
            }
            .padding(CRSpacing.m)
        }
        .onAppear { flow.refreshBatter() }
        .sheet(isPresented: $addingBowler) {
            BowlerEditor { flow.addBowler($0) }
                .presentationDetents([.medium, .large])
        }
    }

    private func bowlerDetail(_ b: Bowler) -> String {
        var parts: [String] = []
        switch b.type {
        case .pace: parts.append("Pace")
        case .spin: parts.append("Spin")
        case .machine: parts.append("Machine")
        case .unknown: break
        }
        if b.type != .machine {
            if let arm = b.arm { parts.append(arm == .left ? "left-arm" : "right-arm") }
            if let angle = b.angle { parts.append(angle == .around ? "around" : "over") }
        }
        if let speed = b.nominalSpeedKph { parts.append("~\(Int(speed)) km/h") }
        return parts.joined(separator: " · ")
    }

    private func cameraOption(_ position: CameraPosition, _ title: String, _ symbol: String, _ hint: String) -> some View {
        let selected = flow.setup.cameraPosition == position
        return Button { withAnimation(CRMotion.select) { flow.setup.cameraPosition = position } } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(selected ? CRColor.accent : CRColor.textSecondary)
                Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(hint).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).lineLimit(2, reservesSpace: true)
            }
            .padding(CRSpacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous)
                .stroke(selected ? CRColor.accent : CRColor.surfaceStroke, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel(title)
            content()
        }
    }
}

private struct BowlerEditor: View {
    let onSave: (Bowler) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var type: BowlerType = .pace
    @State private var arm: BowlingArm = .right
    @State private var angle: BowlingAngle = .over
    @State private var knowsSpeed = false
    @State private var speed: Double = 110

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name (optional)", text: $name)
                    .textInputAutocapitalization(.words)
                Picker("Type", selection: $type) {
                    Text("Pace").tag(BowlerType.pace)
                    Text("Spin").tag(BowlerType.spin)
                    Text("Machine").tag(BowlerType.machine)
                }
                .pickerStyle(.segmented)
                if type != .machine {
                    Picker("Arm", selection: $arm) {
                        Text("Right-arm").tag(BowlingArm.right)
                        Text("Left-arm").tag(BowlingArm.left)
                    }
                    Picker("Angle", selection: $angle) {
                        Text("Over the wicket").tag(BowlingAngle.over)
                        Text("Around the wicket").tag(BowlingAngle.around)
                    }
                }
                Section {
                    Toggle(type == .machine ? "Machine speed setting" : "I know roughly how fast", isOn: $knowsSpeed)
                    if knowsSpeed {
                        HStack {
                            Slider(value: $speed, in: 50...150, step: 1)
                            Text("\(Int(speed)) km/h").crNumberFont(15).frame(width: 80, alignment: .trailing)
                        }
                    }
                } footer: {
                    Text("Speed is measured from video only with slow-mo footage. Otherwise we use what you enter here.")
                }
            }
            .navigationTitle("Add bowler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onSave(Bowler(id: "bwl_\(UUID().uuidString.prefix(8))", name: name.isEmpty ? nil : name, type: type,
                                      arm: type == .machine ? nil : arm, angle: type == .machine ? nil : angle,
                                      nominalSpeedKph: knowsSpeed ? speed : nil))
                        dismiss()
                    }
                }
            }
        }
    }
}
