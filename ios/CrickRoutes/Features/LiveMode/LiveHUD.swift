import SwiftUI
import AVFoundation
import CRDomain
import CREngines
import CRDesign

// Live mode's heads-up display (docs/DESIGN.md "Live mode"): one big card for the latest ball and
// a short running list. Built for the nets: solid dark backing and heavy type so it reads in
// sunlight, Dynamic Type throughout, the same speed words as the results ("≈ 112 km/h · 104–120")
// with the Beta chip, and never a bare number.

/// The latest ball: "Ball 4", "≈ 112 km/h · 104–120" with Beta and its badge, the length, or the
/// reason and the fix when there is no speed.
struct LiveBallCard: View {
    let result: LiveBallResult
    var animates = true

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            HStack(spacing: CRSpacing.xs) {
                Text("Ball \(result.number)").font(CRFont.headline).foregroundStyle(.white)
                Spacer(minLength: 0)
                if result.hasSpeed {
                    BetaChip()
                    ConfidenceBadge(value: result.speedConfidence ?? 0, explains: false)
                }
            }
            if let speed = LiveBallText.speed(result) {
                Text(speed)
                    .crNumberFont(40, weight: .bold)
                    .foregroundStyle(CRColor.accent)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("Speed not measurable", systemImage: "eye.slash")
                    .font(CRFont.title2).foregroundStyle(.white)
            }
            Text(LiveBallText.length(result)).font(CRFont.body.weight(.semibold)).foregroundStyle(.white)
            if let fix = LiveBallText.fix(result) {
                Text(fix).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(CRSpacing.m)
        .frame(maxWidth: 520, alignment: .leading)
        .background(Color.black.opacity(0.86), in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 1))
        .environment(\.colorScheme, .dark)
        .id(result.number)
        .transition(animates ? .move(edge: .bottom).combined(with: .opacity) : .identity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LiveBallText.accessibility(result))
        .accessibilityIdentifier("liveHUD.card")
    }
}

/// The last few balls, the median and the fastest.
struct LiveRunningList: View {
    let summary: LiveBallSummary
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let m = summary.medianText {
                Text(m).font(CRFont.callout.weight(.semibold)).foregroundStyle(.white)
                    .accessibilityLabel(summary.medianAccessibility ?? m)
                    .accessibilityIdentifier("liveHUD.median")
            }
            if let f = summary.fastestText {
                Text(f).font(CRFont.callout.weight(.semibold)).foregroundStyle(.white)
                    .accessibilityLabel(summary.fastestAccessibility ?? f)
                    .accessibilityIdentifier("liveHUD.fastest")
            }
            // At accessibility sizes the card and the two summary lines are what fit.
            if !typeSize.isAccessibilitySize {
                ForEach(summary.recent(4).dropFirst()) { r in
                    Text(LiveBallText.speed(r).map { "Ball \(r.number) · \($0)" } ?? "Ball \(r.number) · Speed not measurable")
                        .font(CRFont.caption).foregroundStyle(.white.opacity(0.85))
                        .accessibilityLabel(LiveBallText.accessibility(r))
                }
            }
        }
        .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.xs)
        .frame(maxWidth: 520, alignment: .leading)
        .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
    }
}

/// Lays the overlay out for the way the phone is held. The screen stays portrait (as the rest of
/// the app); on a tripod in landscape the overlay turns with the phone, as the Camera app's controls do.
struct OrientedOverlay<Content: View>: View {
    let orientation: UprightOrientation
    @ViewBuilder let content: () -> Content

    /// Degrees to turn portrait-laid-out content so it reads upright (clockwise positive).
    static func degrees(_ o: UprightOrientation) -> Double {
        switch o {
        case .right: 0       // portrait
        case .up: 90         // the phone's top to the left
        case .down: -90      // the phone's top to the right
        case .left: 180      // upside down
        }
    }

    var body: some View {
        GeometryReader { geo in
            let sideways = orientation == .up || orientation == .down
            let w = sideways ? geo.size.height : geo.size.width
            let h = sideways ? geo.size.width : geo.size.height
            content()
                .frame(width: w, height: h)
                .rotationEffect(.degrees(Self.degrees(orientation)))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

// MARK: - Voice

/// Speaks a ball, or hands it to VoiceOver. A protocol so tests can listen.
protocol LiveSpeaking: AnyObject {
    /// The short call-out ("Ball 4, about 112").
    func say(_ text: String)
    /// For VoiceOver users: an announcement instead of a second voice.
    func announce(_ text: String)
}

final class SystemLiveSpeaker: LiveSpeaking {
    private let synthesizer = AVSpeechSynthesizer()

    func say(_ text: String) {
        // Ambient: mixes with other audio and is silenced by the Ring/Silent switch.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        let u = AVSpeechUtterance(string: text)
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        u.prefersAssistiveTechnologySettings = true
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(u)
    }

    func announce(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}

extension LiveThermalLevel {
    init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .serious
        }
    }
}
