import SwiftUI
import CRContract
import CRDomain
import CREngines
import CRBallVision
import CRDesign

/// Live mode (beta, docs/LIVE_SPEED.md): calibrate on the live picture, record at 240 fps, and
/// see each ball's speed and length a moment after it bounces. When recording stops the video
/// goes to the full analysis, which is the result that is kept.
struct LiveModeScreen: View {
    let onFinish: (LiveSessionOutcome?) -> Void
    @State private var model: LiveModeModel
    @State private var camera = LiveCaptureController()
    @State private var calibrating: CalibrationModel?
    @State private var elapsed = 0
    @State private var timer: Timer?
    @State private var freezing = false
    private let demo: Bool
    /// Speed gun mode (Features/SpeedGun): the bowler's HUD and voice instead of the ball card.
    private let speedGun: SpeedGunOptions?

    init(setup: SessionSetup, zones: ZoneClassifier?, speedGun: SpeedGunOptions? = nil, demo: Bool = false,
         onFinish: @escaping (LiveSessionOutcome?) -> Void) {
        _model = State(initialValue: LiveModeModel(setup: setup, zones: zones, voice: speedGun.map(LiveVoice.speedGun) ?? .standard))
        self.speedGun = speedGun
        self.demo = demo
        self.onFinish = onFinish
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            backdrop
            OrientedOverlay(orientation: model.orientation) { overlay.padding(CRSpacing.m) }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .task {
            model.start()
            model.updateThermal(LiveThermalLevel(ProcessInfo.processInfo.thermalState))
            #if DEBUG
            if demo { await LiveModeDebug.run(model); return }
            #endif
            await camera.configure()
            let recorder = camera.recorder
            model.recordingTime = { recorder.recordingTime }
        }
        .onDisappear {
            timer?.invalidate()
            model.stop()
            camera.shutdown()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
            model.updateThermal(LiveThermalLevel(ProcessInfo.processInfo.thermalState))
        }
        .sensoryFeedback(trigger: model.latest?.number) { _, _ in
            model.latest?.hasSpeed == true ? .success : .warning
        }
        .fullScreenCover(item: $calibrating) { m in
            CalibrationScreen(model: m) { outcome in
                calibrating = nil
                model.finishCalibration(outcome)
            }
        }
    }

    // MARK: Camera picture

    @ViewBuilder private var backdrop: some View {
        if demo {
            Text("Camera preview (demo)").font(CRFont.caption).foregroundStyle(.white.opacity(0.4))
        } else {
            switch camera.status {
            case .ready, .recording, .finishing:
                LiveCameraPreview(session: camera.session, device: camera.device).ignoresSafeArea()
            case .configuring:
                ProgressView().tint(CRColor.accent)
            case .denied:
                message("Camera access is off", "Turn it on in Settings › Crick Routes to record here.")
            case .unavailable(let reason):
                message("Camera unavailable", reason)
            }
        }
    }

    // MARK: Overlay

    private var overlay: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            topBar
            if let line = model.guidance ?? LiveCopy.fps(camera.activeFPS) {
                Text(line)
                    .font(CRFont.callout.weight(.semibold))
                    .foregroundStyle(model.phoneMoved ? CRColor.warning : .white)
                    .padding(.horizontal, CRSpacing.s).padding(.vertical, CRSpacing.xs)
                    .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("liveMode.guidance")
            }
            if model.gravityRejected && !model.isRecording {
                note(LiveCopy.gravityNotUsed)
            }
            if let detail = model.heatChip?.detail { note(detail) }
            if let notice = model.notice { note(notice) }
            Spacer(minLength: 0)
            if speedGun != nil, model.latest != nil {
                SpeedGunHUDView(hud: SpeedGunHUD(results: model.results, skipped: model.skippedCount),
                                wide: model.orientation == .up || model.orientation == .down)
            } else if let latest = model.latest {
                LiveBallCard(result: latest, animates: model.animates)
                    .animation(model.animates ? CRMotion.markerDrop : nil, value: latest.number)
                if model.results.count > 1 { LiveRunningList(summary: model.summary) }
            } else if model.isRecording && model.isCalibrated {
                note("Watching for the next ball…")
            }
            bottomBar
        }
    }

    private var topBar: some View {
        HStack(spacing: CRSpacing.xs) {
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 44, height: 44)
            }
            .foregroundStyle(.white)
            .background(Color.black.opacity(0.6), in: Circle())
            .accessibilityLabel(model.isRecording ? "Stop and analyse" : "Close")
            CRStatusChip(model.isCalibrated ? "Calibrated" : (model.phoneMoved ? "Phone moved" : "Not calibrated"),
                         status: model.isCalibrated ? .good : .poor)
                .accessibilityIdentifier("liveMode.calibration")
            if let chip = model.heatChip {
                CRStatusChip(chip.text, status: chip.severity == .good ? .good : (chip.severity == .fair ? .fair : .poor))
                    .accessibilityIdentifier("liveMode.heat")
            }
            Spacer(minLength: 0)
            if let f = camera.formatDescription ?? (demo ? "240 fps (demo)" : nil) {
                Text(f).font(CRFont.caption).foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 32)
                    .background(Color.black.opacity(0.6), in: Capsule())
            }
            Button { model.voiceOn.toggle() } label: {
                Image(systemName: model.voiceOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
            }
            .foregroundStyle(.white)
            .background(Color.black.opacity(0.6), in: Circle())
            .accessibilityLabel("Say each ball")
            .accessibilityValue(model.voiceOn ? "On" : "Off")
            .accessibilityIdentifier("liveMode.voice")
        }
    }

    private var bottomBar: some View {
        HStack(alignment: .center, spacing: CRSpacing.m) {
            Button { Task { await calibrate() } } label: {
                Label(model.calibration == nil ? "Calibrate" : "Recalibrate", systemImage: "scope")
                    .font(CRFont.headline)
                    .padding(.horizontal, CRSpacing.m).frame(minHeight: 48)
                    .background(model.isCalibrated ? Color.black.opacity(0.7) : CRColor.accent, in: Capsule())
                    .foregroundStyle(model.isCalibrated ? .white : CRColor.onAccent)
            }
            .disabled(freezing || (!demo && camera.status != .ready && camera.status != .recording))
            .accessibilityIdentifier("liveMode.calibrate")
            Spacer(minLength: 0)
            if model.isRecording {
                Text(Duration.seconds(elapsed).formatted(.time(pattern: .minuteSecond)))
                    .crNumberFont(20, weight: .semibold).foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(CRColor.Contact.beaten, in: Capsule())
            }
            recordButton
        }
    }

    private var recordButton: some View {
        Button {
            if camera.status == .recording { Task { await stop() } } else if camera.status == .ready { start() }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
                RoundedRectangle(cornerRadius: model.isRecording ? 8 : 32)
                    .fill(CRColor.Contact.beaten)
                    .frame(width: model.isRecording ? 32 : 64, height: model.isRecording ? 32 : 64)
            }
        }
        .disabled(camera.status != .ready && camera.status != .recording)
        .accessibilityLabel(model.isRecording ? "Stop recording and analyse" : "Start recording")
        .accessibilityIdentifier("liveMode.record")
    }

    private func note(_ text: String) -> some View {
        Text(text).font(CRFont.caption.weight(.semibold)).foregroundStyle(.white)
            .padding(.horizontal, CRSpacing.s).padding(.vertical, 6)
            .background(Color.black.opacity(0.75), in: Capsule())
            .fixedSize(horizontal: false, vertical: true)
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: CRSpacing.s) {
            Image(systemName: "video.slash.fill").font(.system(size: 36)).foregroundStyle(CRColor.textSecondary)
            Text(title).font(CRFont.title2).foregroundStyle(.white)
            Text(detail).font(CRFont.callout).foregroundStyle(CRColor.textSecondary).multilineTextAlignment(.center)
        }
        .padding(CRSpacing.xl)
    }

    // MARK: Actions

    /// Freezes the picture and opens the six taps on it (the recording, if any, carries on).
    private func calibrate() async {
        #if DEBUG
        if demo { calibrating = CalibrationDebug.demoModel(); return }
        #endif
        let o = model.orientation
        guard let size = camera.uprightSize(o) else { return }
        freezing = true
        defer { freezing = false }
        guard let still = await camera.snapshot(o) else { return }
        calibrating = model.calibrationModel(snapshot: still, width: size.width, height: size.height)
    }

    private func start() {
        let fps = camera.activeFPS ?? 0
        let recorder = camera.recorder
        var tap: LiveFrameTap?
        if fps >= BallThresholds.standard.minFPS {
            let pipeline = model.recordingStarted(fps: fps, format: camera.formatDescription,
                                                  clock: { recorder.recordingTime ?? 0 })
            tap = LiveFrameTap(pipeline: pipeline, orientation: model.orientation)
        } else {
            _ = model.recordingStarted(fps: fps, format: camera.formatDescription, clock: { recorder.recordingTime ?? 0 })
        }
        guard camera.startRecording(orientation: model.orientation, tap: tap) else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in Task { @MainActor in elapsed += 1 } }
    }

    private func stop() async {
        timer?.invalidate()
        timer = nil
        UIApplication.shared.isIdleTimerDisabled = false
        let r = await camera.stopRecording()
        guard let url = r.url else { onFinish(nil); return }
        onFinish(model.recordingStopped(videoURL: url, framesRecorded: r.frames, framesDropped: r.dropped))
    }

    private func close() {
        if camera.status == .recording { Task { await stop() } } else { onFinish(nil) }
    }
}
