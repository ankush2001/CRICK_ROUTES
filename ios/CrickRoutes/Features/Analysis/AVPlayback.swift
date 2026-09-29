import SwiftUI
import AVFoundation
import Observation

/// Real footage behind the same `PlaybackController` interface the simulated clock uses,
/// so the analysis screen's sync logic is identical for both.
@Observable
final class AVPlaybackController: PlaybackController {
    private(set) var currentTime: Double = 0
    let duration: Double
    private(set) var isPlaying = false
    @ObservationIgnored var onTimeUpdate: ((Double) -> Void)?
    // nonisolated(unsafe): only touched from init (main) and deinit (last reference), so a
    // plain deinit can clean up without `isolated deinit`, which needs a newer OS runtime.
    @ObservationIgnored nonisolated(unsafe) let player: AVPlayer
    @ObservationIgnored nonisolated(unsafe) private var timeObserver: Any?
    @ObservationIgnored nonisolated(unsafe) private var endObserver: NSObjectProtocol?

    init(url: URL, duration: Double) {
        self.player = AVPlayer(url: url)
        self.duration = duration
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification,
                                                             object: player.currentItem, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isPlaying = false }
        }
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    func play() {
        player.play()
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    /// Frame-accurate seek — the pitch map expects the exact ball moment.
    func seek(to seconds: Double) {
        let t = min(max(0, seconds), duration)
        currentTime = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        onTimeUpdate?(t)
    }

    private func tick(_ t: Double) {
        guard t.isFinite, abs(t - currentTime) > 0.001 else { return }
        currentTime = t
        if isPlaying { onTimeUpdate?(t) }
    }
}

/// Bare video layer (no system controls) so our own overlay drives playback.
struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> LayerView {
        let v = LayerView()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        v.backgroundColor = .black
        return v
    }

    func updateUIView(_ uiView: LayerView, context: Context) {
        uiView.playerLayer.player = player
    }
}
