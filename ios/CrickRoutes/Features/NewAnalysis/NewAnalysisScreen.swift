import SwiftUI
import CRContract
import CRDomain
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
            await consumePendingCameraClip()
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
        // The Home import card asked for a camera clip.
        .task(id: env.cameraLink.pendingImport?.id) { await consumePendingCameraClip() }
        #if DEBUG
        .fullScreenCover(item: $calibrationDemo) { model in
            CalibrationScreen(model: model) { _ in calibrationDemo = nil }
        }
        .onAppear { if CalibrationDebug.demoRequested, calibrationDemo == nil { calibrationDemo = CalibrationDebug.demoModel() } }
        .fullScreenCover(isPresented: $liveDemo) {
            LiveModeScreen(setup: SessionSetup(battingHand: .right, cameraPosition: .behindBowler), zones: env.zones, demo: true) { _ in
                liveDemo = false
            }
        }
        .onAppear { if LiveModeDebug.demoRequested { liveDemo = true } }
        #endif
    }

    #if DEBUG
    /// `-calibrationDemo`: the calibration screen on a drawn pitch (UI tests).
    @State private var calibrationDemo: CalibrationModel?
    /// `-liveDemo`: live mode with a seeded stream of balls and no camera (UI tests).
    @State private var liveDemo = false
    #endif

    /// The Home import card asked for a camera clip: copy it in, then the slow-motion question and setup.
    private func consumePendingCameraClip() async {
        guard let flow, let clip = env.cameraLink.pendingImport else { return }
        env.cameraLink.pendingImport = nil
        path = []
        await flow.importFromLibrary(clip, library: env.cameraLink.library)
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
        .sheet(item: $flow.slowMotionQuestion) { q in
            SlowMotionPrompt(question: q) { flow.answerSlowMotion($0) }
                .presentationDetents([.medium, .large])
                .interactiveDismissDisabled()
        }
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
    @State private var showingGuide = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tell us about the session").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                    Text("This decides which measurements we can trust.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                }

                // Cycle 3 #5: bowlers go straight into live mode with the speed goal.
                SpeedGunEntryCard()

                section("What do you want to measure?") {
                    GoalPicker(selected: flow.goal) { goal in
                        withAnimation(CRMotion.select) { flow.chooseGoal(goal) }
                    }
                    if let goal = flow.goal {
                        SetupCard(setup: goal.setup, note: goal.setupNote) { showingGuide = true }
                    } else {
                        otherAngleNote
                    }
                    otherAngleMenu
                    if flow.setup.cameraPosition == .behindBowler { BallTypePicker(ballType: $flow.setup.ballType) }
                    Toggle(isOn: $flow.setup.onTripod) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Phone was on a tripod or fixed").font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                            Text("A still camera is needed for an accurate pitch map.").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        }
                    }
                    .tint(CRColor.accent)
                    .padding(.top, CRSpacing.xs)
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

                Button("Continue") { flow.continueFromSetup() }
                    .accessibilityIdentifier("setup.continue")
                    .buttonStyle(CRPrimaryButtonStyle())
            }
            .padding(CRSpacing.m)
        }
        .onAppear { flow.refreshBatter() }
        .sheet(isPresented: $showingGuide) { HowToRecordSheet() }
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

    /// For a video already filmed from another angle: the camera positions no goal asks for.
    private var otherAngleMenu: some View {
        Menu {
            Picker("Filmed from", selection: $flow.setup.cameraPosition) {
                Text("Side-on").tag(CameraPosition.sideOnOff)
                Text("Behind the bowler").tag(CameraPosition.behindBowler)
                Text("Behind the batter").tag(CameraPosition.behindBatter)
                Text("Not sure").tag(CameraPosition.unknown)
            }
        } label: {
            Label("Already filmed from another angle?", systemImage: "camera.rotate")
                .font(CRFont.callout).foregroundStyle(CRColor.accent)
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("setup.otherAngle")
    }

    private var otherAngleNote: some View {
        Text(flow.setup.cameraPosition == .behindBatter
             ? "Filmed from behind the batter: good for line. We'll do our best with the rest."
             : "Camera position not sure: we'll do our best, and say \"not measurable\" where we can't tell.")
            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .crCard(padding: CRSpacing.s)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel(title)
            content()
        }
    }
}

/// Leather, tennis or not sure: the speed fit uses the ball's air drag (docs/LIVE_SPEED.md §6).
private struct BallTypePicker: View {
    @Binding var ballType: BallType?

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xxs) {
            Picker("Ball", selection: $ballType) {
                Text("Leather").tag(BallType?.some(.leather))
                Text("Tennis").tag(BallType?.some(.tennis))
                Text("Not sure").tag(BallType?.none)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("setup.ballType")
            Text("Ball speed allows for the ball's air drag. Not sure: each speed's range is a little wider.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, CRSpacing.xs)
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
