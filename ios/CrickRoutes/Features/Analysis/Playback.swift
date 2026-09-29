import Foundation
import Observation

/// What the analysis screen needs from a video player. An `AVPlayer`-backed
/// implementation (video phase) replaces `SimulatedPlayback` without touching the UI.
@MainActor
protocol PlaybackController: AnyObject {
    var currentTime: Double { get }
    var duration: Double { get }
    var isPlaying: Bool { get }
    /// Called on every time update (≈30 Hz while playing, and after seeks).
    var onTimeUpdate: ((Double) -> Void)? { get set }
    func play()
    func pause()
    func seek(to seconds: Double)
}

/// A clock with no video behind it — used while sessions are simulated.
@Observable
final class SimulatedPlayback: PlaybackController {
    private(set) var currentTime: Double = 0
    let duration: Double
    private(set) var isPlaying = false
    @ObservationIgnored var onTimeUpdate: ((Double) -> Void)?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    init(duration: Double) {
        self.duration = duration
    }

    func play() {
        guard !isPlaying else { return }
        isPlaying = true
        ticker = Task { [weak self] in
            var last = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard let self else { return }
                let now = ContinuousClock.now
                let dt = (now - last) / .seconds(1)
                last = now
                self.advance(by: dt)
            }
        }
    }

    func pause() {
        isPlaying = false
        ticker?.cancel()
        ticker = nil
    }

    func seek(to seconds: Double) {
        currentTime = min(max(0, seconds), duration)
        onTimeUpdate?(currentTime)
    }

    private func advance(by dt: Double) {
        guard isPlaying else { return }
        currentTime = min(currentTime + dt, duration)
        onTimeUpdate?(currentTime)
        if currentTime >= duration { pause() }
    }
}
