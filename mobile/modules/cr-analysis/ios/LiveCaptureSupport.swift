// Exact original capture implementation; checked by analysisEnginePlugin.test.ts.
#if os(iOS)
import SwiftUI
@preconcurrency import AVFoundation
import CoreImage
import CRBallVision
import CREngines

/// Live mode's camera (docs/LIVE_SPEED.md §2): the best high-frame-rate format, 4:2:0 frames to an
/// `AVAssetWriter` (the whole recording) and, at the same time, to `LiveFrameTap` (copies only).
/// The writer never waits for the analysis. Session work runs on one private queue.
@MainActor @Observable
final class LiveCaptureController {
    enum Status: Equatable { case configuring, ready, recording, finishing, denied, unavailable(String) }

    private(set) var status: Status = .configuring
    /// "1080p · 240 fps": the real format, never rounded up.
    private(set) var formatDescription: String?
    private(set) var activeFPS: Double?
    /// The camera buffers' (sensor) size, e.g. 1920 × 1080.
    private(set) var storedSize: (width: Int, height: Int)?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored let recorder = LiveRecorder()
    @ObservationIgnored private let output = AVCaptureVideoDataOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "app.crickroutes.live-capture", qos: .userInteractive)
    @ObservationIgnored private(set) var device: AVCaptureDevice?

    static var isCameraAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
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
            status = .unavailable("This device has no rear camera.")
            return
        }
        self.device = device
        let session = session, output = output, recorder = recorder, queue = queue
        let configured: (String, Double, Int, Int)? = await withCheckedContinuation { cont in
            queue.async {
                session.beginConfiguration()
                session.sessionPreset = .inputPriority
                defer { session.commitConfiguration() }
                guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input), session.canAddOutput(output) else {
                    cont.resume(returning: nil); return
                }
                session.addInput(input)
                // Full-range 4:2:0: what the encoder takes directly and what `LiveFrameTap` reads.
                output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
                // Late frames wait instead of being dropped: the recording must have them all.
                output.alwaysDiscardsLateVideoFrames = false
                output.setSampleBufferDelegate(recorder, queue: queue)
                session.addOutput(output)
                // No stabilisation: it shifts the picture against the calibration taps.
                if let c = output.connection(with: .video), c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }
                cont.resume(returning: Self.applyBestFormat(to: device))
            }
        }
        guard let configured else {
            status = .unavailable("The camera couldn't be set up. Close this and try again.")
            return
        }
        formatDescription = configured.0
        activeFPS = configured.1
        storedSize = (configured.2, configured.3)
        queue.async { session.startRunning() }
        status = .ready
    }

    /// The highest frame rate at 1080p or more (falls back to 720p): frame rate is what times the ball.
    private nonisolated static func applyBestFormat(to device: AVCaptureDevice) -> (String, Double, Int, Int)? {
        func dims(_ f: AVCaptureDevice.Format) -> CMVideoDimensions { CMVideoFormatDescriptionGetDimensions(f.formatDescription) }
        func maxFPS(_ f: AVCaptureDevice.Format) -> Double { f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0 }
        let byRate: (AVCaptureDevice.Format, AVCaptureDevice.Format) -> Bool = {
            maxFPS($0) != maxFPS($1) ? maxFPS($0) > maxFPS($1) : dims($0).width < dims($1).width
        }
        let candidates = device.formats.filter { min(dims($0).width, dims($0).height) >= 1080 }.sorted(by: byRate)
        let fallback = device.formats.filter { min(dims($0).width, dims($0).height) >= 720 }.sorted(by: byRate)
        guard let best = candidates.first ?? fallback.first, (try? device.lockForConfiguration()) != nil else { return nil }
        let fps = maxFPS(best)
        device.activeFormat = best
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        device.unlockForConfiguration()
        let d = dims(best)
        return ("\(min(d.width, d.height))p · \(Int(fps.rounded())) fps", fps, Int(d.width), Int(d.height))
    }

    /// The upright size of a recording in `orientation`.
    func uprightSize(_ o: UprightOrientation) -> (width: Int, height: Int)? {
        storedSize.map { o.uprightSize(storedWidth: $0.width, storedHeight: $0.height) }
    }

    /// The next camera frame, upright, for the calibration taps.
    func snapshot(_ o: UprightOrientation) async -> UIImage? {
        let recorder = recorder
        return await withCheckedContinuation { cont in recorder.requestSnapshot(o) { cont.resume(returning: $0) } }
    }

    /// Starts writing every frame to a new file, and handing them to `tap` (nil: no live analysis).
    func startRecording(orientation: UprightOrientation, tap: LiveFrameTap?) -> Bool {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString).mov")
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return false }
        let settings = output.recommendedVideoSettingsForAssetWriter(writingTo: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        // Upright on playback, the same rotation the tap uses for the crops (portrait = 90°).
        input.transform = CGAffineTransform(rotationAngle: CGFloat(orientation.rawValue) * .pi / 180)
        guard writer.canAdd(input) else { return false }
        writer.add(input)
        guard writer.startWriting() else { return false }
        recorder.begin(writer: writer, input: input, tap: tap, clock: session.synchronizationClock ?? CMClockGetHostTimeClock())
        status = .recording
        return true
    }

    /// Stops and finishes the file. Frames written and frames the camera dropped, for the live log.
    func stopRecording() async -> (url: URL?, frames: Int, dropped: Int) {
        status = .finishing
        let result = await recorder.finish()
        status = .ready
        return result
    }

    func shutdown() {
        let session = session
        queue.async { if session.isRunning { session.stopRunning() } }
    }
}

/// Runs on the capture queue: writes every frame, taps it for live analysis, answers snapshot requests.
nonisolated final class LiveRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var tap: LiveFrameTap?
    private var firstPTS: CMTime?
    private var clockSource: CMClock = CMClockGetHostTimeClock()
    private var frames = 0
    private var notWritten = 0
    private var dropped = 0
    private var snapshotRequest: (UprightOrientation, @Sendable (UIImage?) -> Void)?
    private let context = CIContext()

    nonisolated func begin(writer: AVAssetWriter, input: AVAssetWriterInput, tap: LiveFrameTap?, clock: CMClock) {
        lock.withLock {
            self.writer = writer
            self.input = input
            self.tap = tap
            clockSource = clock
            firstPTS = nil
            frames = 0
            notWritten = 0
            dropped = 0
        }
    }

    /// Seconds into the recording now, on the capture clock (any thread).
    nonisolated var recordingTime: Double? {
        lock.withLock { firstPTS.map { (CMClockGetTime(clockSource) - $0).seconds } }
    }

    nonisolated func requestSnapshot(_ o: UprightOrientation, _ done: @escaping @Sendable (UIImage?) -> Void) {
        lock.withLock { snapshotRequest = (o, done) }
    }

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let (writer, input, tap, snap): (AVAssetWriter?, AVAssetWriterInput?, LiveFrameTap?, (UprightOrientation, @Sendable (UIImage?) -> Void)?) = lock.withLock {
            let s = snapshotRequest
            snapshotRequest = nil
            return (self.writer, self.input, self.tap, s)
        }
        if let (o, done) = snap, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) {
            let context = context
            let image = CIImage(cvPixelBuffer: pb).oriented(Self.cgOrientation(o))
            DispatchQueue.global(qos: .userInitiated).async {
                done(context.createCGImage(image, from: image.extent).map { UIImage(cgImage: $0) })
            }
        }
        guard let writer, let input, writer.status == .writing else { return }
        let first: CMTime = lock.withLock {
            if let f = firstPTS { return f }
            firstPTS = pts
            return pts
        }
        if first == pts { writer.startSession(atSourceTime: pts) }
        if input.isReadyForMoreMediaData, input.append(sampleBuffer) {
            lock.withLock { frames += 1 }
        } else {
            lock.withLock { notWritten += 1 }
        }
        if let tap, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) { tap.process(pb, time: (pts - first).seconds) }
    }

    nonisolated func captureOutput(_ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        lock.withLock { dropped += 1 }
    }

    nonisolated func finish() async -> (url: URL?, frames: Int, dropped: Int) {
        let (writer, input, frames, dropped): (AVAssetWriter?, AVAssetWriterInput?, Int, Int) = lock.withLock {
            let r = (self.writer, self.input, self.frames, self.dropped + self.notWritten)
            self.writer = nil
            self.input = nil
            self.tap = nil
            return r
        }
        guard let writer, let input, writer.status == .writing else { return (nil, frames, dropped) }
        input.markAsFinished()
        await writer.finishWriting()
        return (writer.status == .completed ? writer.outputURL : nil, frames, dropped)
    }

    nonisolated static func cgOrientation(_ o: UprightOrientation) -> CGImagePropertyOrientation {
        switch o {
        case .up: .up
        case .right: .right
        case .down: .down
        case .left: .left
        }
    }
}

/// The camera picture, kept level with the horizon in any orientation (the screen itself stays portrait).
struct LiveCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let device: AVCaptureDevice?

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var coordinator: AVCaptureDevice.RotationCoordinator?
        var observation: NSKeyValueObservation?
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspect
        if let device {
            let c = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: v.previewLayer)
            v.coordinator = c
            v.previewLayer.connection?.videoRotationAngle = c.videoRotationAngleForHorizonLevelPreview
            v.observation = c.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak v] c, _ in
                let angle = c.videoRotationAngleForHorizonLevelPreview
                Task { @MainActor in v?.previewLayer.connection?.videoRotationAngle = angle }
            }
        }
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

#endif
