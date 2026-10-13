#if os(iOS)
  import ExpoModulesCore
  @preconcurrency import AVFoundation
  @preconcurrency import CoreMotion
  import UIKit
  import CRContract
  import CRDomain
  import CREngines
  import CRBallVision

  /// A native view owns the camera once: the recorder and analysis tap share actual sensor buffers.
  @MainActor final class CrLiveCameraView: ExpoView {
    let onBall = EventDispatcher()
    let onTrack = EventDispatcher()
    let onNotice = EventDispatcher()
    let onFinished = EventDispatcher()
    private let capture = LiveCaptureController()
    private let preview = AVCaptureVideoPreviewLayer()
    private let motion = CMMotionManager()
    private var moved = PhoneMovedDetector()
    private var snapshotMoved = PhoneMovedDetector()
    private var lifecycleEpoch = 0
    private var orientation: UprightOrientation = .right
    private var snapshotOrientation: UprightOrientation = .right
    private var snapshotGravity: (x: Double, y: Double, z: Double)?
    private var snapshotSize: (width: Int, height: Int)?
    private var lastGravity: (x: Double, y: Double, z: Double)?
    private var fitted: PitchCalibration?
    private var calibration: Calibration?
    private var segments: [CalibrationSegment] = []
    private var results: [LiveBallResult] = []
    private var eventBox = LiveBridgeEvents()
    var voiceEnabled = false
    private let speaker = AVSpeechSynthesizer()
    private var pipeline: LiveBallPipeline?
    private var recording = false
    private var configuring = false
    private var finishTask: Task<String, Error>?
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []
    required init(appContext: AppContext? = nil) {
      super.init(appContext: appContext)
      preview.videoGravity = .resizeAspect
      layer.addSublayer(preview)
      // Observers are delivered on the main queue; Swift cannot see that through the closure type.
      nonisolated(unsafe) weak var owner = self
      observers.append(
        NotificationCenter.default.addObserver(
          forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { _ in
          MainActor.assumeIsolated {
            guard let owner else { return }
            Task { await owner.close() }
          }
        })
      observers.append(
        NotificationCenter.default.addObserver(
          forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { owner?.updateThermal() } })
    }
    override func layoutSubviews() {
      super.layoutSubviews()
      preview.frame = bounds
    }
    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window == nil { Task { await close() } }
    }
    deinit { for observer in observers { NotificationCenter.default.removeObserver(observer) } }
    private func fail(_ message: String) -> NSError {
      NSError(domain: "CrLiveCamera", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
    private func json<T: Encodable>(_ value: T) throws -> String {
      String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }
    func configure() async throws -> String {
      guard !configuring else { throw fail("Camera setup is already running.") }
      configuring = true
      let epoch = lifecycleEpoch
      defer { configuring = false }
      guard motion.isDeviceMotionAvailable else {
        throw fail("Live measurement requires the phone’s motion sensor.")
      }
      if capture.activeFPS == nil {
        await capture.configure()
      } else {
        let session = capture.session
        await Task.detached { if !session.isRunning { session.startRunning() } }.value
      }
      guard epoch == lifecycleEpoch, window != nil else {
        capture.shutdown()
        throw fail("Camera setup cancelled because the screen closed.")
      }
      guard let fps = capture.activeFPS, let size = capture.uprightSize(orientation) else {
        throw fail(
          "Camera access is unavailable. Allow camera permission in Settings and try again.")
      }
      preview.session = capture.session
      preview.connection?.videoRotationAngle = CGFloat(orientation.rawValue)
      motion.deviceMotionUpdateInterval = 1 / 30
      motion.startDeviceMotionUpdates(to: .main) { [weak self] sample, _ in
        guard let sample else { return }
        let g = (sample.gravity.x, sample.gravity.y, sample.gravity.z)
        let rate = (sample.rotationRate.x, sample.rotationRate.y, sample.rotationRate.z)
        let time = sample.timestamp
        Task { @MainActor in self?.motionSample(g: g, rate: rate, time: time) }
      }
      return try metadata(fps, size)
    }
    private func metadata(_ fps: Double, _ size: (width: Int, height: Int)) throws -> String {
      String(
        decoding: try JSONSerialization.data(withJSONObject: [
          "fps": fps, "width": size.width, "height": size.height,
          "format": capture.formatDescription ?? "",
        ]), as: UTF8.self)
    }
    private func motionSample(
      g: (Double, Double, Double), rate: (Double, Double, Double), time: Double
    ) {
      lastGravity = (g.0, g.1, g.2)
      if snapshotSize != nil {
        _ = snapshotMoved.add(
          MotionReading(
            gravity: (g.0, g.1, g.2), rotationRate: (rate.0, rate.1, rate.2), time: time))
      }
      if !recording && fitted == nil {
        orientation = UprightOrientation(gravityX: g.0, y: g.1)
        preview.connection?.videoRotationAngle = CGFloat(orientation.rawValue)
      }
      guard fitted != nil, !moved.hasMoved else { return }
      if moved.add(
        MotionReading(gravity: (g.0, g.1, g.2), rotationRate: (rate.0, rate.1, rate.2), time: time))
      {
        fitted = nil
        calibration = nil
        pipeline?.setCalibration(nil)
        if recording {
          segments.append(
            CalibrationSegment(start: capture.recorder.recordingTime ?? 0, calibration: nil))
        }
        onNotice([
          "kind": "moved",
          "message":
            "Phone moved: live pitch measurements paused. Recalibrate before the next ball.",
        ])
      }
    }
    func snapshot() async throws -> String {
      guard capture.activeFPS != nil, let size = capture.uprightSize(orientation) else {
        throw fail("Set up the camera first.")
      }
      snapshotOrientation = orientation
      snapshotSize = size
      snapshotGravity = lastGravity
      if let g = lastGravity { snapshotMoved.reset(reference: g) }
      guard let image = await capture.snapshot(orientation),
        let data = image.jpegData(compressionQuality: 0.9)
      else { throw fail("The camera frame could not be captured.") }
      let url = FileManager.default.temporaryDirectory.appendingPathComponent(
        "live-calibration-\(UUID().uuidString).jpg")
      try data.write(to: url, options: .atomic)
      return String(
        decoding: try JSONSerialization.data(withJSONObject: [
          "uri": url.absoluteString, "width": size.width, "height": size.height,
        ]), as: UTF8.self)
    }
    func calibrate(_ text: String) throws -> String {
      struct Request: Decodable {
        let points: [[Double]]
        let battingHand: BattingHand
      }
      let request = try JSONDecoder().decode(Request.self, from: Data(text.utf8))
      guard !snapshotMoved.hasMoved else {
        throw fail("The phone moved after this snapshot. Take a fresh calibration snapshot.")
      }
      guard let size = snapshotSize, request.points.count == 6,
        request.points.allSatisfy({
          $0.count == 2 && $0.allSatisfy({ $0.isFinite && (0...1).contains($0) })
        }), let g = snapshotGravity
      else { throw fail("Take a calibration snapshot and tap all six pitch points.") }
      let taps = PitchTapSequence(points: request.points.map { ImagePoint($0[0], $0[1]) })
      guard let check = PitchTapCheck.check(taps, width: size.width, height: size.height),
        check.isUsable, let pixelTaps = taps.pitchTaps(width: size.width, height: size.height)
      else {
        throw fail(
          "These points do not fit the pitch. Check near/far stumps and left/right crease ends.")
      }
      let gravity = snapshotOrientation.cameraGravity(deviceX: g.x, y: g.y, z: g.z)
      let fit = try PitchCalibration.fit(
        pixelTaps, width: size.width, height: size.height, checkedGravity: gravity)
      fitted = fit
      calibration = taps.contractCalibration(battingHand: request.battingHand, fitted: fit)
      orientation = snapshotOrientation
      moved.reset(reference: g)
      let segment = CalibrationSegment(
        start: recording ? capture.recorder.recordingTime ?? 0 : 0, calibration: calibration,
        gravity: fit.usedGravity ? gravity : nil)
      if recording { segments.append(segment) } else { segments = [segment] }
      pipeline?.setCalibration(LiveCalibration(fit, segment: segments.count - 1))
      return try json(segment)
    }
    func start(_ text: String) throws {
      struct Options: Decodable {
        let ballType: BallType?
        let bowlerType: BowlerType?
      }
      let options = try JSONDecoder().decode(Options.self, from: Data(text.utf8))
      guard !recording, finishTask == nil, let fps = capture.activeFPS, let fit = fitted,
        !moved.hasMoved
      else { throw fail("Calibrate the stationary camera before recording.") }
      guard fps >= 120 else {
        throw fail(
          "This camera format is too slow for live speed. Record a video for body-movement analysis instead."
        )
      }
      results = []
      eventBox = LiveBridgeEvents()
      segments = [CalibrationSegment(start: 0, calibration: calibration)]
      let recorder = capture.recorder
      let box = eventBox
      // ExpoView is non-Sendable; only this actor-isolated callback crosses the pipeline queue.
      let handleEvent: @MainActor @Sendable (LiveDeliveryDetector.Event) -> Void = { [weak self] event in
        self?.handle(event)
      }
      let stream = LiveBallPipeline(
        settings: .init(fps: fps, ballType: options.ballType, bowlerType: options.bowlerType),
        clock: { recorder.recordingTime ?? 0 },
        handler: { event in
          box.add(event)
          Task { @MainActor in handleEvent(event) }
        })
      stream.setCalibration(LiveCalibration(fit, segment: 0))
      pipeline = stream
      updateThermal()
      guard
        capture.startRecording(
          orientation: orientation, tap: LiveFrameTap(pipeline: stream, orientation: orientation))
      else {
        pipeline = nil
        throw fail("The video writer could not start.")
      }
      recording = true
    }
    private func handle(_ event: LiveDeliveryDetector.Event) {
      switch event {
      case .ball(let result):
        results.append(result)
        if let encoded = try? json(result) {
          onBall(["json": encoded, "source": "native-live", "isSimulated": false])
        }
        if UIAccessibility.isVoiceOverRunning {
          UIAccessibility.post(
            notification: .announcement, argument: LiveBallText.accessibility(result))
        } else if voiceEnabled {
          speaker.speak(AVSpeechUtterance(string: LiveBallText.accessibility(result)))
        }
      case .skipped(let skip): onNotice(["kind": "skipped", "message": LiveBallText.skipped(skip)])
      case .armed, .closed: break
      }
    }
    private func updateThermal() {
      let state =
        LiveThermalLevel(rawValue: ProcessInfo.processInfo.thermalState.rawValue) ?? .critical
      pipeline?.setMode(LiveThermalPolicy.mode(for: state))
      if let chip = LiveThermalPolicy.chip(for: state) {
        onNotice(["kind": "thermal", "message": chip.detail ?? chip.text])
      }
    }
    func stop() async throws -> String {
      if let task = finishTask { return try await task.value }
      guard recording else { throw fail("There is no recording to finish.") }
      recording = false
      let task = Task { @MainActor [self] in
        let output = await capture.stopRecording()
        if let stream = pipeline { await Task.detached { stream.waitUntilIdle() }.value }
        results = eventBox.balls
        pipeline = nil
        guard let source = output.url else {
          throw fail("The recording could not be finished. Check free space and try again.")
        }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
          .appendingPathComponent("Videos", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        try FileManager.default.moveItem(at: source, to: destination)
        try NativeVideo.excludeFromBackup(destination.absoluteString)
        let value: [String: Any] = [
          "videoUri": destination.absoluteString, "frames": output.frames,
          "dropped": output.dropped, "fps": capture.activeFPS ?? 0,
          "resultsJSON": try json(results), "segmentsJSON": try json(segments),
        ]
        let sidecar: [String: Any] = [
          "calibrationSegments": try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(segments)),
          "results": try JSONSerialization.jsonObject(with: JSONEncoder().encode(results)),
          "frames": output.frames, "dropped": output.dropped, "fps": capture.activeFPS ?? 0,
        ]
        try JSONSerialization.data(withJSONObject: sidecar).write(
          to: URL(fileURLWithPath: destination.path + ".live.json"), options: .atomic)
        try JSONSerialization.data(withJSONObject: [
          "source": "phone", "fileName": destination.lastPathComponent,
        ]).write(to: URL(fileURLWithPath: destination.path + ".source.json"), options: .atomic)
        let encoded = String(
          decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
        onFinished(["json": encoded])
        return encoded
      }
      finishTask = task
      defer { finishTask = nil }
      return try await task.value
    }
    func close() async {
      lifecycleEpoch += 1
      if recording || finishTask != nil { _ = try? await stop() }
      capture.shutdown()
      motion.stopDeviceMotionUpdates()
      speaker.stopSpeaking(at: .immediate)
    }
  }
  private final class LiveBridgeEvents: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [LiveBallResult] = []
    func add(_ event: LiveDeliveryDetector.Event) {
      if case .ball(let ball) = event { lock.withLock { values.append(ball) } }
    }
    var balls: [LiveBallResult] { lock.withLock { values } }
  }
#endif
