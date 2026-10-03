import SwiftUI
@preconcurrency import AVFoundation
import CRContract
import CRDesign

/// Guided recording: picks the highest frame-rate format available (slow-mo for a precise
/// pitch map), shows framing guides for the chosen camera position, records video only (no mic).
/// Live chips (stumps, level, fps, steady, storage) advise; they never block recording.
struct CaptureCoachView: View {
    static var isCameraAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    let cameraPosition: CameraPosition
    let onFinish: (URL?) -> Void

    @State private var camera = CameraController()
    @State private var elapsed: TimeInterval = 0
    @State private var timer: Timer?
    @State private var checks = RecordingChecks()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch camera.status {
            case .ready, .recording:
                CameraPreview(session: camera.session).ignoresSafeArea()
                FramingGuide(position: cameraPosition).allowsHitTesting(false)
            case .configuring:
                ProgressView().tint(CRColor.accent)
            case .denied:
                message("Camera access is off", "Turn it on in Settings › Crick Routes to record here, or close this and choose a video from your library.", showSettings: true)
            case .unavailable(let reason):
                message("Camera unavailable", reason, showSettings: false)
            }

            VStack {
                HStack {
                    Button { stop(); onFinish(nil) } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 44, height: 44)
                    }
                    .foregroundStyle(.white)
                    .crGlass(in: Circle(), interactive: true)
                    .accessibilityLabel("Close")
                    Spacer()
                    if let format = camera.formatDescription {
                        Text(format).font(CRFont.caption).foregroundStyle(.white)
                            .padding(.horizontal, 12).frame(height: 32).crGlass(in: Capsule())
                    }
                }
                if camera.status == .ready || camera.status == .recording {
                    LiveChecks(checks: checks)
                }
                Spacer()
                if camera.status == .recording {
                    Text(Duration.seconds(elapsed).formatted(.time(pattern: .minuteSecond)))
                        .crNumberFont(20, weight: .semibold).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(CRColor.Contact.beaten, in: Capsule())
                }
                recordButton.padding(.bottom, CRSpacing.l)
            }
            .padding(CRSpacing.m)
        }
        .task {
            await camera.configure()
            checks.setFrameRate(camera.activeFPS)
            checks.start()
        }
        .onDisappear { stop(); camera.shutdown(); checks.stop() }
        .onChange(of: camera.finishedURL) { _, url in if let url { onFinish(url) } }
    }

    private var recordButton: some View {
        Button {
            if camera.status == .recording { stop() } else if camera.status == .ready { start() }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
                RoundedRectangle(cornerRadius: camera.status == .recording ? 8 : 32)
                    .fill(CRColor.Contact.beaten)
                    .frame(width: camera.status == .recording ? 32 : 64, height: camera.status == .recording ? 32 : 64)
            }
            .animation(CRMotion.select, value: camera.status == .recording)
        }
        .disabled(camera.status != .ready && camera.status != .recording)
        .accessibilityLabel(camera.status == .recording ? "Stop recording" : "Start recording")
    }

    private func start() {
        camera.startRecording()
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in elapsed += 1 }
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        if camera.status == .recording { camera.stopRecording() }
    }

    private func message(_ title: String, _ detail: String, showSettings: Bool) -> some View {
        VStack(spacing: CRSpacing.s) {
            Image(systemName: "video.slash.fill").font(.system(size: 36)).foregroundStyle(CRColor.textSecondary)
            Text(title).font(CRFont.title2).foregroundStyle(.white)
            Text(detail).font(CRFont.callout).foregroundStyle(CRColor.textSecondary).multilineTextAlignment(.center)
            if showSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url).buttonStyle(CRSecondaryButtonStyle())
            }
        }
        .padding(CRSpacing.xl)
    }
}

/// The live chips under the top bar, and one line with the fix for the worst of them.
/// Always dark: they sit on the camera picture whatever the phone's appearance.
private struct LiveChecks: View {
    let checks: RecordingChecks

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xxs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CRSpacing.xs) {
                    ForEach(checks.checks) { check in
                        CRStatusChip(check.text, status: status(check.level),
                                     action: check.kind == .stumps ? { checks.stumpsConfirmed.toggle() } : nil)
                            .accessibilityIdentifier("liveCheck.\(check.kind.rawValue)")
                            .accessibilityHint(check.kind == .stumps ? "Tap when both sets of stumps are in view" : "")
                    }
                }
            }
            if let fix = checks.topFix {
                Text(fix).font(CRFont.caption).foregroundStyle(CRColor.textPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .crGlass(in: Capsule())
                    .accessibilityLabel("Tip: \(fix)")
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private func status(_ level: RecordingCheck.Level?) -> CRStatusChip.Status {
        switch level {
        case .good?: .good
        case .fair?: .fair
        case .poor?: .poor
        case nil: .unknown
        }
    }
}

/// Stump and crease guides so the user frames the pitch the way the analysis expects.
private struct FramingGuide: View {
    let position: CameraPosition

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                switch position {
                case .behindBowler, .behindBatter:
                    // Pitch receding into the distance.
                    Path { p in
                        p.move(to: CGPoint(x: w * 0.38, y: h * 0.82)); p.addLine(to: CGPoint(x: w * 0.47, y: h * 0.35))
                        p.addLine(to: CGPoint(x: w * 0.53, y: h * 0.35)); p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.82))
                    }
                    .stroke(CRColor.accent.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                default:
                    // Side-on: batter box with stumps at the side.
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(CRColor.accent.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                        .frame(width: w * 0.42, height: h * 0.55)
                        .position(x: w * 0.5, y: h * 0.52)
                    Rectangle().fill(CRColor.accent.opacity(0.7)).frame(width: 3, height: h * 0.12)
                        .position(x: w * 0.3, y: h * 0.73)
                }
                Text(hint).font(CRFont.caption).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6).crGlass(in: Capsule())
                    .position(x: w / 2, y: h * 0.3)
            }
        }
    }

    private var hint: String {
        switch position {
        case .behindBowler: "Line the pitch up with the guide · both sets of stumps visible"
        case .behindBatter: "Stand behind the batter · bowler's end in view"
        default: "Batter head-to-toe inside the box · stumps visible"
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspect
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

/// Owns the capture session. Session work runs on a private serial queue; state is
/// published back on the main actor.
@Observable
final class CameraController {
    enum Status: Equatable { case configuring, ready, recording, denied, unavailable(String) }

    private(set) var status: Status = .configuring
    private(set) var formatDescription: String?
    /// The frame rate the camera was set to, for the fps chip.
    private(set) var activeFPS: Double?
    private(set) var finishedURL: URL?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCaptureMovieFileOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "app.crickroutes.capture")
    @ObservationIgnored private lazy var delegate = RecordingDelegate { [weak self] url in
        Task { @MainActor in
            self?.status = .ready
            self?.finishedURL = url
        }
    }

    func configure() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { status = .denied; return }
        default:
            status = .denied
            return
        }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            status = .unavailable("This device has no rear camera. Choose a video from your library instead.")
            return
        }
        let session = session, output = output
        let configured: (String, Double?)? = await withCheckedContinuation { cont in
            queue.async {
                session.beginConfiguration()
                session.sessionPreset = .inputPriority
                defer { session.commitConfiguration() }
                guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input), session.canAddOutput(output) else {
                    cont.resume(returning: nil); return
                }
                session.addInput(input)
                session.addOutput(output)
                cont.resume(returning: Self.applyBestFormat(to: device))
            }
        }
        guard let configured else {
            status = .unavailable("The camera couldn't be set up. Try again, or choose a video from your library.")
            return
        }
        formatDescription = configured.0
        activeFPS = configured.1
        queue.async { session.startRunning() }
        status = .ready
    }

    /// Highest frame rate at ≥1080p (falls back to 720p), since frame rate drives pitch-map accuracy.
    private nonisolated static func applyBestFormat(to device: AVCaptureDevice) -> (String, Double?) {
        func height(_ f: AVCaptureDevice.Format) -> Int32 { CMVideoFormatDescriptionGetDimensions(f.formatDescription).height }
        func maxFPS(_ f: AVCaptureDevice.Format) -> Double { f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0 }
        let candidates = device.formats.filter { height($0) >= 1080 }.sorted { maxFPS($0) > maxFPS($1) }
        let fallback = device.formats.filter { height($0) >= 720 }.sorted { maxFPS($0) > maxFPS($1) }
        guard let best = candidates.first ?? fallback.first, (try? device.lockForConfiguration()) != nil else {
            return ("Standard video", nil)
        }
        let fps = maxFPS(best)
        device.activeFormat = best
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        device.unlockForConfiguration()
        return ("\(height(best))p · \(Int(fps)) fps", fps)
    }

    func startRecording() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString).mov")
        let output = output, delegate = delegate
        queue.async { output.startRecording(to: url, recordingDelegate: delegate) }
        status = .recording
    }

    func stopRecording() {
        let output = output
        queue.async { output.stopRecording() }
    }

    func shutdown() {
        let session = session
        queue.async { if session.isRunning { session.stopRunning() } }
    }
}

private final class RecordingDelegate: NSObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    let onFinish: @Sendable (URL?) -> Void
    init(onFinish: @escaping @Sendable (URL?) -> Void) { self.onFinish = onFinish }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                                from connections: [AVCaptureConnection], error: Error?) {
        // AVFoundation reports "stopped by user" as an error with a usable file.
        let success = error == nil || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true)
        onFinish(success ? outputFileURL : nil)
    }
}
