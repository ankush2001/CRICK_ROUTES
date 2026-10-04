// Crick Routes icon brainstorm: the four marks, drawn in code.
// Colours are the CRDesign tokens (design/tokens.json). Every mark is drawn on a 1024 x 1024 grid
// and scales to any size. Shared by icon-generators/main.swift and screen-generators/main.swift.

import SwiftUI

// MARK: Tokens (mirror design/tokens.json)

extension Color {
    init(hex: UInt32, a: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: a)
    }
}

enum Tok {
    static let bg: UInt32 = 0x06100C        // color.background.dark
    static let raised: UInt32 = 0x0C1914    // color.backgroundRaised.dark
    static let surface: UInt32 = 0x12211B   // color.surface.dark
    static let turf: UInt32 = 0x0E2419      // color.turf.dark
    static let pitchLight: UInt32 = 0xDCC693 // color.pitch.light
    static let chalk: UInt32 = 0xF2EFE6     // color.textPrimary.dark
    static let volt: UInt32 = 0xC8FF2E      // color.accent.dark
    static let onVolt: UInt32 = 0x0A1406    // color.onAccent.dark
}

// MARK: Variants (iOS 18+ app icon appearances)

enum IconVariant: String, CaseIterable {
    /// The normal (light-appearance) icon, full bleed and opaque.
    case standard
    /// Dark appearance: same foreground, no background (the system draws a dark one).
    case dark
    /// Tinted appearance: greyscale foreground on clear; the system colours it.
    case tinted
}

struct Palette {
    let variant: IconVariant
    var drawsBackground: Bool { variant == .standard }
    /// `grey` is the luminance used in the tinted (greyscale) variant.
    func c(_ hex: UInt32, grey: Double, a: Double = 1) -> Color {
        variant == .tinted ? Color(white: grey, opacity: a) : Color(hex: hex, a: a)
    }
}

enum IconConcept: Int, CaseIterable {
    case wagonWheel = 1, strip, stumps, monogram

    var slug: String {
        switch self {
        case .wagonWheel: "1-wagon-wheel"
        case .strip: "2-the-strip"
        case .stumps: "3-stumps-under-lights"
        case .monogram: "4-cr-route"
        }
    }
    var title: String {
        switch self {
        case .wagonWheel: "1 · Wagon Wheel"
        case .strip: "2 · The Strip"
        case .stumps: "3 · Stumps Under Lights"
        case .monogram: "4 · CR Route"
        }
    }
    var pitch: String {
        switch self {
        case .wagonWheel: "Your shots as routes from the crease; the volt one clears the rope."
        case .strip: "The 22 yards from above, with the ball pitching where the app shows it."
        case .stumps: "Three stumps in silhouette against the floodlights."
        case .monogram: "A C and an R whose leg runs on as the ball's route."
        }
    }
}

/// One mark, drawn on a 1024 grid and scaled to the view's size.
struct IconMark: View {
    let concept: IconConcept
    var variant: IconVariant = .standard

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 1024, y: size.height / 1024)
            let p = Palette(variant: variant)
            switch concept {
            case .wagonWheel: drawWagonWheel(&ctx, p)
            case .strip: drawStrip(&ctx, p)
            case .stumps: drawStumps(&ctx, p)
            case .monogram: drawMonogram(&ctx, p)
            }
        }
    }
}

private let full = CGRect(x: 0, y: 0, width: 1024, height: 1024)

private func darkBackground(_ ctx: inout GraphicsContext, _ p: Palette) {
    guard p.drawsBackground else { return }
    ctx.fill(Path(full), with: .linearGradient(
        Gradient(colors: [Color(hex: Tok.raised), Color(hex: Tok.bg)]),
        startPoint: .zero, endPoint: CGPoint(x: 0, y: 1024)))
}

private func point(_ o: CGPoint, deg: Double, _ len: Double) -> CGPoint {
    let r = deg * .pi / 180
    return CGPoint(x: o.x + cos(r) * len, y: o.y + sin(r) * len)
}

// MARK: 1 · Wagon Wheel (the "routes")

private func drawWagonWheel(_ ctx: inout GraphicsContext, _ p: Palette) {
    darkBackground(&ctx, p)
    let field = CGRect(x: 512 - 420, y: 512 - 420, width: 840, height: 840)
    ctx.fill(Path(ellipseIn: field), with: .color(p.c(Tok.turf, grey: 0.16)))
    ctx.stroke(Path(ellipseIn: field.insetBy(dx: 6, dy: 6)),
               with: .color(p.c(Tok.chalk, grey: 0.4, a: 0.16)), lineWidth: 10)
    // The pitch, batter's end at the top (as on the app's pitch map).
    ctx.fill(Path(roundedRect: CGRect(x: 475, y: 432, width: 74, height: 236), cornerRadius: 10),
             with: .color(p.c(Tok.pitchLight, grey: 0.55, a: 0.85)))
    let o = CGPoint(x: 512, y: 452)
    let chalk = StrokeStyle(lineWidth: 26, lineCap: .round)
    for (deg, len) in [(226.0, 320.0), (160.0, 290.0), (38.0, 300.0), (352.0, 270.0)] {
        var line = Path(); line.move(to: o); line.addLine(to: point(o, deg: deg, len))
        ctx.stroke(line, with: .color(p.c(Tok.chalk, grey: 0.55, a: 0.45)), style: chalk)
    }
    let end = point(o, deg: 298, 392)
    var hero = Path(); hero.move(to: o); hero.addLine(to: end)
    ctx.stroke(hero, with: .color(p.c(Tok.volt, grey: 1)), style: StrokeStyle(lineWidth: 42, lineCap: .round))
    ctx.fill(Path(ellipseIn: CGRect(x: end.x - 54, y: end.y - 54, width: 108, height: 108)),
             with: .color(p.c(Tok.volt, grey: 1)))
    ctx.fill(Path(ellipseIn: CGRect(x: o.x - 26, y: o.y - 26, width: 52, height: 52)),
             with: .color(p.c(Tok.chalk, grey: 0.85)))
}

// MARK: 2 · The Strip (22 yards from above)

private func drawStrip(_ ctx: inout GraphicsContext, _ p: Palette) {
    if p.drawsBackground {
        // Mowing stripes: one ground, then the lighter bands on top (no hairline seams between
        // bands when the icon is drawn at small sizes).
        ctx.fill(Path(full), with: .color(Color(hex: 0x0A1C13)))
        for i in stride(from: 0, to: 8, by: 2) {
            ctx.fill(Path(CGRect(x: 0, y: Double(i) * 128, width: 1024, height: 128)), with: .color(Color(hex: Tok.turf)))
        }
    }
    let top = 96.0, bottom = 1060.0
    func hw(_ y: Double) -> Double { 120 + (y - top) / (bottom - top) * 160 }
    var strip = Path()
    strip.move(to: CGPoint(x: 512 - hw(top), y: top))
    strip.addLine(to: CGPoint(x: 512 + hw(top), y: top))
    strip.addLine(to: CGPoint(x: 512 + hw(bottom), y: bottom))
    strip.addLine(to: CGPoint(x: 512 - hw(bottom), y: bottom))
    strip.closeSubpath()
    ctx.fill(strip, with: .linearGradient(
        Gradient(colors: [p.c(0xB59C66, grey: 0.48), p.c(Tok.pitchLight, grey: 0.6)]),
        startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)))
    let crease = p.c(0xFFFFFF, grey: 0.9, a: 0.92)
    func line(_ y: Double, over: Double, width: Double = 12) {
        var l = Path()
        l.move(to: CGPoint(x: 512 - hw(y) - over, y: y)); l.addLine(to: CGPoint(x: 512 + hw(y) + over, y: y))
        ctx.stroke(l, with: .color(crease), lineWidth: width)
    }
    line(250, over: 40); line(175, over: -40)       // batter's end
    line(905, over: 40); line(975, over: -40)       // bowler's end
    for dx in [-28.0, 0, 28] {                      // stumps
        ctx.fill(Path(ellipseIn: CGRect(x: 512 + dx - 11, y: 175 - 11, width: 22, height: 22)),
                 with: .color(p.c(Tok.onVolt, grey: 0.1)))
    }
    let bounce = CGPoint(x: 530, y: 560)
    var inbound = Path(); inbound.move(to: CGPoint(x: 504, y: 930)); inbound.addLine(to: bounce)
    ctx.stroke(inbound, with: .color(p.c(Tok.volt, grey: 1)),
               style: StrokeStyle(lineWidth: 18, lineCap: .round, dash: [1, 40]))
    var outbound = Path(); outbound.move(to: bounce); outbound.addLine(to: CGPoint(x: 518, y: 262))
    ctx.stroke(outbound, with: .color(p.c(Tok.volt, grey: 1, a: 0.55)),
               style: StrokeStyle(lineWidth: 18, lineCap: .round, dash: [1, 40]))
    // Marker as on the pitch map: the ball plus the volt "selected" ring.
    ctx.stroke(Path(ellipseIn: CGRect(x: bounce.x - 92, y: bounce.y - 92, width: 184, height: 184)),
               with: .color(p.c(Tok.volt, grey: 1, a: 0.6)), lineWidth: 16)
    ctx.fill(Path(ellipseIn: CGRect(x: bounce.x - 54, y: bounce.y - 54, width: 108, height: 108)),
             with: .color(p.c(Tok.volt, grey: 1)))
}

// MARK: 3 · Stumps Under Lights

private func drawStumps(_ ctx: inout GraphicsContext, _ p: Palette) {
    if p.drawsBackground { ctx.fill(Path(full), with: .color(Color(hex: Tok.bg))) }
    let c = CGPoint(x: 512, y: 452)
    ctx.drawLayer { layer in
        layer.fill(Path(ellipseIn: CGRect(x: c.x - 500, y: c.y - 500, width: 1000, height: 1000)),
                   with: .radialGradient(Gradient(colors: [p.c(Tok.volt, grey: 1, a: 0.30), .clear]),
                                         center: c, startRadius: 280, endRadius: 500))
        layer.fill(Path(ellipseIn: CGRect(x: c.x - 300, y: c.y - 300, width: 600, height: 600)),
                   with: .color(p.c(Tok.volt, grey: 1)))
        var crease = Path(); crease.move(to: CGPoint(x: 232, y: 812)); crease.addLine(to: CGPoint(x: 792, y: 812))
        layer.stroke(crease, with: .color(p.c(Tok.chalk, grey: 0.8, a: 0.9)),
                     style: StrokeStyle(lineWidth: 20, lineCap: .round))
        // Cut the stumps and bails out, so they read as silhouettes in every appearance.
        layer.blendMode = .destinationOut
        for x in [412.0, 512, 612] {
            layer.fill(Path(roundedRect: CGRect(x: x - 30, y: 262, width: 60, height: 620), cornerRadius: 30),
                       with: .color(.black))
        }
        layer.fill(Path(roundedRect: CGRect(x: 382, y: 220, width: 124, height: 30), cornerRadius: 15), with: .color(.black))
        layer.fill(Path(roundedRect: CGRect(x: 518, y: 220, width: 124, height: 30), cornerRadius: 15), with: .color(.black))
    }
}

// MARK: 4 · CR Route (monogram)

private func drawMonogram(_ ctx: inout GraphicsContext, _ p: Palette) {
    darkBackground(&ctx, p)
    let dx = 14.0
    let chalk = p.c(Tok.chalk, grey: 0.82)
    let stroke = StrokeStyle(lineWidth: 96, lineCap: .round, lineJoin: .round)
    var c = Path()
    c.addArc(center: CGPoint(x: 340 + dx, y: 512), radius: 186,
             startAngle: .degrees(-48), endAngle: .degrees(48), clockwise: true)
    ctx.stroke(c, with: .color(chalk), style: stroke)
    var r = Path()
    r.move(to: CGPoint(x: 616 + dx, y: 694))
    r.addLine(to: CGPoint(x: 616 + dx, y: 330))
    r.addLine(to: CGPoint(x: 684 + dx, y: 330))
    r.addArc(center: CGPoint(x: 684 + dx, y: 422), radius: 92,
             startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
    r.addLine(to: CGPoint(x: 616 + dx, y: 514))
    ctx.stroke(r, with: .color(chalk), style: stroke)
    let legStart = CGPoint(x: 668 + dx, y: 514), legEnd = CGPoint(x: 722 + dx, y: 606)
    var leg = Path(); leg.move(to: legStart); leg.addLine(to: legEnd)
    ctx.stroke(leg, with: .color(chalk), style: stroke)
    // The leg runs on as the ball's route.
    let dir = CGPoint(x: legEnd.x - legStart.x, y: legEnd.y - legStart.y)
    let n = (dir.x * dir.x + dir.y * dir.y).squareRoot()
    let u = CGPoint(x: dir.x / n, y: dir.y / n)
    let ball = CGPoint(x: legEnd.x + u.x * 196, y: legEnd.y + u.y * 196)
    var route = Path()
    route.move(to: CGPoint(x: legEnd.x + u.x * 78, y: legEnd.y + u.y * 78))
    route.addLine(to: CGPoint(x: ball.x - u.x * 70, y: ball.y - u.y * 70))
    ctx.stroke(route, with: .color(p.c(Tok.volt, grey: 1)),
               style: StrokeStyle(lineWidth: 26, lineCap: .round, dash: [1, 44]))
    ctx.fill(Path(ellipseIn: CGRect(x: ball.x - 52, y: ball.y - 52, width: 104, height: 104)),
             with: .color(p.c(Tok.volt, grey: 1)))
}
