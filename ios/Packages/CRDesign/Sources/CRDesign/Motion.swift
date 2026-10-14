import SwiftUI
import UIKit

// MARK: - Motion tokens for screens that arrive

/// Entrance and page motion (docs/DESIGN.md › Motion). Everything here plays once, explains where
/// things came from, and becomes static under Reduce Motion: nothing loops.
extension CRMotion {
    /// One element of a screen settling in place (title, rows, buttons).
    public static var entrance: Animation {
        UIAccessibility.isReduceMotionEnabled ? reduced : .spring(response: 0.5, dampingFraction: 0.86)
    }

    /// Gap between staggered elements, and the longest anyone waits for the last one.
    public static let staggerStep: Double = 0.06
    public static let staggerCap: Double = 0.42
    /// How far an entering element travels up into place, in points.
    public static let entranceOffset: CGFloat = 14

    /// The delay of the `index`th element of a staggered entrance (0 for the first), capped so a
    /// long list never keeps the buttons waiting.
    public static func staggerDelay(_ index: Int) -> Double {
        min(Double(max(index, 0)) * staggerStep, staggerCap)
    }

    /// A page or step change: slides in from the direction of travel and fades. A plain fade
    /// under Reduce Motion.
    public static func pageTransition(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }
}

// MARK: - Staggered entrance

extension View {
    /// Fades and lifts the view into place when it appears, `CRMotion.staggerDelay(order)` after
    /// the first element. Give a screen's parts increasing `order`s, top to bottom. Under Reduce
    /// Motion the view is simply there. VoiceOver sees it at once either way.
    public func crEntrance(_ order: Int = 0) -> some View {
        modifier(CREntranceModifier(order: order))
    }
}

private struct CREntranceModifier: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let visible = shown || reduceMotion
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : CRMotion.entranceOffset)
            .onAppear {
                guard !shown else { return }
                if reduceMotion {
                    shown = true
                } else {
                    withAnimation(CRMotion.entrance.delay(CRMotion.staggerDelay(order))) { shown = true }
                }
            }
    }
}

// MARK: - Animated strip (hero)

/// The brand mark, delivered: the ball runs down the strip from the bowler's end, the bounce lands
/// as a selected pitch-map marker, and the route carries on towards the bat. Plays once when it
/// appears (about 1.4 s) and ends on exactly `CRStripMark`. Under Reduce Motion it is the static
/// mark. Decorative: hidden from VoiceOver, so say what matters in text next to it.
public struct CRStripHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inbound: CGFloat = 0
    @State private var outbound: CGFloat = 0
    @State private var landed = false
    @State private var ball = StripGeometry.release
    @State private var ballShown = false
    @State private var played = false

    public init() {}

    /// The phases' lengths, in seconds: before the run-up, ball to bounce, bounce to bat.
    private static let timing = (wait: 0.25, inbound: 0.55, outbound: 0.5)

    public var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let k = side / StripGeometry.side
            let still = reduceMotion
            ZStack {
                Canvas { ctx, size in
                    ctx.scaleBy(x: size.width / StripGeometry.side, y: size.height / StripGeometry.side)
                    StripGeometry.drawGround(&ctx)
                }
                StripSegment(from: StripGeometry.release, to: StripGeometry.bounce)
                    .trim(from: 0, to: still ? 1 : inbound)
                    .stroke(CRColor.accent, style: dots(k))
                StripSegment(from: StripGeometry.bounce, to: StripGeometry.exit)
                    .trim(from: 0, to: still ? 1 : outbound)
                    .stroke(CRColor.accent.opacity(0.55), style: dots(k))
                StripDisc(center: StripGeometry.bounce, radius: StripGeometry.ringRadius)
                    .stroke(CRColor.accent.opacity(0.6), lineWidth: StripGeometry.ringWidth * k)
                    .scaleEffect(still || landed ? 1 : 0.3, anchor: StripGeometry.unit(StripGeometry.bounce))
                    .opacity(still || landed ? 1 : 0)
                StripDisc(center: StripGeometry.bounce, radius: StripGeometry.markerRadius)
                    .fill(CRColor.accent)
                    .scaleEffect(still || landed ? 1 : 0.2, anchor: StripGeometry.unit(StripGeometry.bounce))
                    .opacity(still || landed ? 1 : 0)
                // The ball in flight, at the head of the route.
                Circle()
                    .fill(CRColor.chalk)
                    .overlay(Circle().stroke(CRColor.accent, lineWidth: 6 * k))
                    .frame(width: 44 * k, height: 44 * k)
                    .position(x: ball.x * k, y: ball.y * k)
                    .opacity(!still && ballShown ? 1 : 0)
            }
            .frame(width: side, height: side)
            .clipped()
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .task { await play() }
    }

    private func dots(_ k: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: StripGeometry.routeWidth * k, lineCap: .round,
                    dash: [max(k, 0.01), StripGeometry.routeGap * k])
    }

    private func play() async {
        guard !played, !reduceMotion else { return }
        played = true
        let t = Self.timing
        try? await Task.sleep(for: .seconds(t.wait))
        ballShown = true
        withAnimation(.easeIn(duration: t.inbound)) {
            inbound = 1
            ball = StripGeometry.bounce
        }
        try? await Task.sleep(for: .seconds(t.inbound))
        withAnimation(CRMotion.markerDrop) { landed = true }
        withAnimation(.easeOut(duration: t.outbound)) {
            outbound = 1
            ball = StripGeometry.exit
        }
        try? await Task.sleep(for: .seconds(t.outbound))
        withAnimation(.easeOut(duration: 0.2)) { ballShown = false }
    }
}

/// A straight piece of the ball's route, in the strip's design space.
struct StripSegment: Shape {
    let from: CGPoint
    let to: CGPoint

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: StripGeometry.point(from, in: rect))
        p.addLine(to: StripGeometry.point(to, in: rect))
        return p
    }
}

/// A circle in the strip's design space (the bounce marker and its ring).
struct StripDisc: Shape {
    let center: CGPoint
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = StripGeometry.point(center, in: rect)
        let r = radius / StripGeometry.side * rect.width
        return Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }
}

// MARK: - Buttons for stacked choices

/// Full-width and outlined: the quieter of two stacked choices ("Create a profile on this phone"
/// under "Continue with Google"). Same size as `CRPrimaryButtonStyle`.
public struct CROutlineButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration) { label in
            label
                .font(CRFont.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.xs)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(CRColor.textPrimary)
                .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
        }
    }
}

/// Full-width text with no outline: the last of several stacked choices ("Continue as a guest").
/// Still a 54 pt target.
public struct CRQuietButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration) { label in
            label
                .font(CRFont.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.xs)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(CRColor.textSecondary)
                .contentShape(Rectangle())
        }
    }
}

/// Press feedback shared by the stacked-choice buttons: a slight shrink, or a dim under Reduce Motion.
private struct PressBody<Styled: View>: View {
    let configuration: ButtonStyleConfiguration
    let style: (ButtonStyleConfiguration.Label) -> Styled
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(configuration: ButtonStyleConfiguration, @ViewBuilder style: @escaping (ButtonStyleConfiguration.Label) -> Styled) {
        self.configuration = configuration
        self.style = style
    }

    var body: some View {
        style(configuration.label)
            .opacity(isEnabled ? (configuration.isPressed && reduceMotion ? 0.7 : 1) : 0.5)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(CRMotion.animation(CRMotion.select, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
