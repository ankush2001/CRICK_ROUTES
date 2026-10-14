import SwiftUI

// MARK: - Strip mark

/// The brand mark ("The Strip", the app icon): the 22 yards from above, with the ball's route
/// and the bounce drawn as a selected pitch-map marker. Drawn from the tokens, so it follows
/// light and dark mode (the app icon itself is always the dark version). Decorative: hide it from
/// VoiceOver where it's used. Same geometry as design/brainstorm/icon-generators/IconMarks.swift.
public struct CRStripMark: View {
    public init() {}

    public var body: some View {
        Canvas { ctx, size in
            let side = min(size.width, size.height)
            ctx.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            ctx.scaleBy(x: side / 1024, y: side / 1024)
            ctx.clip(to: Path(CGRect(x: 0, y: 0, width: 1024, height: 1024)))
            StripGeometry.drawGround(&ctx)
            StripGeometry.drawBall(&ctx)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The mark's geometry in its 1024 × 1024 design space, shared by `CRStripMark` and the animated
/// `CRStripHero` so the two always line up.
enum StripGeometry {
    static let side: CGFloat = 1024
    /// Where the ball's route starts (bowler's end), bounces, and leaves (towards the bat).
    static let release = CGPoint(x: 504, y: 930)
    static let bounce = CGPoint(x: 530, y: 560)
    static let exit = CGPoint(x: 518, y: 262)
    static let ringRadius: CGFloat = 92
    static let ringWidth: CGFloat = 16
    static let markerRadius: CGFloat = 54
    static let routeWidth: CGFloat = 18
    static let routeGap: CGFloat = 40

    /// A point of the design space inside `rect` (a square).
    static func point(_ p: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + p.x / side * rect.width, y: rect.minY + p.y / side * rect.height)
    }

    /// `p` as a unit point (for scale anchors).
    static func unit(_ p: CGPoint) -> UnitPoint { UnitPoint(x: p.x / side, y: p.y / side) }

    /// Turf, mowing stripes, the strip, creases and stumps: everything but the ball.
    static func drawGround(_ ctx: inout GraphicsContext) {
        ctx.fill(Path(CGRect(x: 0, y: 0, width: 1024, height: 1024)), with: .color(CRColor.turf))
        for i in stride(from: 1, to: 8, by: 2) {   // mowing stripes
            ctx.fill(Path(CGRect(x: 0, y: Double(i) * 128, width: 1024, height: 128)), with: .color(CRColor.pitchBand))
        }
        let top = 96.0, bottom = 1060.0
        func hw(_ y: Double) -> Double { 120 + (y - top) / (bottom - top) * 160 }
        var strip = Path()
        strip.move(to: CGPoint(x: 512 - hw(top), y: top))
        strip.addLine(to: CGPoint(x: 512 + hw(top), y: top))
        strip.addLine(to: CGPoint(x: 512 + hw(bottom), y: bottom))
        strip.addLine(to: CGPoint(x: 512 - hw(bottom), y: bottom))
        strip.closeSubpath()
        ctx.fill(strip, with: .color(CRColor.pitch))
        func line(_ y: Double, over: Double) {
            var l = Path()
            l.move(to: CGPoint(x: 512 - hw(y) - over, y: y)); l.addLine(to: CGPoint(x: 512 + hw(y) + over, y: y))
            ctx.stroke(l, with: .color(CRColor.chalk), lineWidth: 12)
        }
        line(250, over: 40); line(175, over: -40)       // batter's end
        line(905, over: 40); line(975, over: -40)       // bowler's end
        for dx in [-28.0, 0, 28] {                      // stumps
            ctx.fill(Path(ellipseIn: CGRect(x: 512 + dx - 11, y: 164, width: 22, height: 22)),
                     with: .color(CRColor.textPrimary))
        }
    }

    /// The ball's dotted route and the bounce, drawn as a selected pitch-map marker.
    static func drawBall(_ ctx: inout GraphicsContext) {
        let dots = StrokeStyle(lineWidth: routeWidth, lineCap: .round, dash: [1, routeGap])
        var inbound = Path(); inbound.move(to: release); inbound.addLine(to: bounce)
        ctx.stroke(inbound, with: .color(CRColor.accent), style: dots)
        var outbound = Path(); outbound.move(to: bounce); outbound.addLine(to: exit)
        ctx.stroke(outbound, with: .color(CRColor.accent.opacity(0.55)), style: dots)
        ctx.stroke(Path(ellipseIn: circle(bounce, ringRadius)), with: .color(CRColor.accent.opacity(0.6)), lineWidth: ringWidth)
        ctx.fill(Path(ellipseIn: circle(bounce, markerRadius)), with: .color(CRColor.accent))
    }

    static func circle(_ center: CGPoint, _ radius: CGFloat) -> CGRect {
        CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    }
}

// MARK: - Strip page indicator

/// A page indicator drawn as a little 22-yard strip: the ball (volt) travels down it, one stop
/// per page. Use it in place of page dots in multi-page flows such as the welcome pages.
/// VoiceOver reads it as "Page, 2 of 3".
public struct CRStripProgress: View {
    let page: Int
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `page` is zero-based.
    public init(page: Int, count: Int) {
        self.count = max(count, 1)
        self.page = min(max(page, 0), self.count - 1)
    }

    /// "2 of 3" for `page` 1 of 3 (zero-based).
    public static func accessibilityValue(page: Int, count: Int) -> String {
        let count = max(count, 1)
        return "\(min(max(page, 0), count - 1) + 1) of \(count)"
    }

    private let width: CGFloat = 96
    private let ball: CGFloat = 16

    private func x(_ i: Int) -> CGFloat {
        guard count > 1 else { return width / 2 }
        let inset = ball / 2
        return inset + CGFloat(i) / CGFloat(count - 1) * (width - ball)
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(CRColor.pitch).frame(width: width, height: 8)
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .fill(i < page ? CRColor.accent.opacity(0.6) : CRColor.chalk)
                    .frame(width: 6, height: 6)
                    .offset(x: x(i) - 3)
            }
            Circle()
                .fill(CRColor.accent)
                .overlay(Circle().stroke(CRColor.accent.opacity(0.35), lineWidth: 3).padding(-4))
                .frame(width: ball, height: ball)
                .offset(x: x(page) - ball / 2)
                .animation(CRMotion.animation(CRMotion.markerDrop, reduceMotion: reduceMotion), value: page)
        }
        .frame(width: width, height: 24)
        .accessibilityElement()
        .accessibilityLabel("Page")
        .accessibilityValue(Self.accessibilityValue(page: page, count: count))
    }
}
