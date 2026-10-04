// Renders the opening-screen brainstorm: three concepts x four screens
// (launch, welcome 1, welcome 2, hand-off into the existing onboarding), each 402 x 874 pt @3x
// = 1206 x 2622 px, plus one overview strip per concept. Colours and type are the CRDesign tokens.
// Built together with ../icon-generators/IconMarks.swift. Usage: see ../render.sh

import SwiftUI
import AppKit
import UniformTypeIdentifiers

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let phone = CGSize(width: 402, height: 874)

@MainActor
func save(_ view: some View, size: CGSize, scale: CGFloat, to name: String, jpeg: Bool = false) {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = scale
    guard let image = renderer.cgImage else { fatalError("render failed: \(name)") }
    let url = outDir.appendingPathComponent(name)
    let type = (jpeg ? UTType.jpeg : UTType.png).identifier as CFString
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type, 1, nil) else { fatalError() }
    CGImageDestinationAddImage(dest, image, jpeg ? [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary : nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(url.path)")
}

// MARK: Tokens (design/tokens.json)

struct Theme {
    let dark: Bool
    func c(_ d: UInt32, _ l: UInt32, da: Double = 1, la: Double = 1) -> Color {
        dark ? Color(hex: d, a: da) : Color(hex: l, a: la)
    }
    var bg: Color { c(0x06100C, 0xF4F2EA) }
    var surface: Color { c(0x12211B, 0xFFFFFF) }
    var stroke: Color { c(0xFFFFFF, 0x0B1812, da: 0.08, la: 0.08) }
    var text: Color { c(0xF2EFE6, 0x0B1812) }
    var text2: Color { c(0xF2EFE6, 0x0B1812, da: 0.62, la: 0.62) }
    var text3: Color { c(0xF2EFE6, 0x0B1812, da: 0.5, la: 0.55) }
    var accent: Color { c(0xC8FF2E, 0x4B7A00) }
    var onAccent: Color { c(0x0A1406, 0xFFFFFF) }
    var turf: Color { c(0x0E2419, 0xD5E6D6) }
    var pitch: Color { c(0x5E4E31, 0xDCC693) }
    var simulated: Color { c(0x7FD1FF, 0x0B6A9E) }
    var warning: Color { c(0xFFB547, 0x8A5300) }
}

enum S { static let xxs = 4.0, xs = 8.0, s = 12.0, m = 16.0, l = 24.0, xl = 32.0, xxl = 48.0 }

// MARK: Shared pieces

struct Phone<Content: View>: View {
    let t: Theme
    @ViewBuilder var content: Content
    var body: some View {
        ZStack(alignment: .top) {
            t.bg
            content
            HStack {   // status bar
                Text("9:41").font(.system(size: 17, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "cellularbars"); Image(systemName: "wifi"); Image(systemName: "battery.100")
                }
                .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(t.text)
            .padding(.horizontal, 34).padding(.top, 19)
            Capsule().fill(.black).frame(width: 124, height: 36).padding(.top, 11)
            VStack { Spacer(); Capsule().fill(t.text).frame(width: 140, height: 5).padding(.bottom, 8) }
        }
        .frame(width: phone.width, height: phone.height)
        .clipped()
    }
}

struct Tile: View {   // the app icon as a launch-screen image
    let concept: IconConcept
    let size: CGFloat
    var body: some View {
        IconMark(concept: concept)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous))
    }
}

struct Primary: View {
    let t: Theme; let title: String
    var body: some View {
        Text(title).font(.system(size: 17, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(t.onAccent)
            .background(t.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct Secondary: View {
    let t: Theme; let title: String
    var body: some View {
        Text(title).font(.system(size: 17, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(t.text)
            .background(t.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(t.stroke, lineWidth: 1))
    }
}

struct Chip: View {
    let text: String; let color: Color
    var body: some View {
        Text(text.uppercased()).font(.system(size: 12, weight: .semibold)).tracking(0.6)
            .foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .overlay(Capsule().stroke(color.opacity(0.6), lineWidth: 1))
    }
}

struct Row: View {
    let t: Theme; let symbol: String; let title: String; let detail: String
    var chip: (String, Color)? = nil
    var body: some View {
        HStack(alignment: .top, spacing: S.s) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(t.text)
                .frame(width: 40, height: 40)
                .background(t.turf, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: S.xs) {
                    Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(t.text)
                    if let chip { Chip(text: chip.0, color: chip.1) }
                }
                Text(detail).font(.system(size: 15)).foregroundStyle(t.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

struct Dots: View {
    let t: Theme; let index: Int; var count = 3
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == index ? t.text : t.text3.opacity(0.5))
                    .frame(width: i == index ? 22 : 8, height: 8)
            }
        }
    }
}

struct TopBar: View {   // Skip on the welcome pages (as in today's first-launch flow)
    let t: Theme; var skip = true
    var body: some View {
        HStack { Spacer(); if skip { Text("Skip").font(.system(size: 17)).foregroundStyle(t.text2) } }
            .padding(.horizontal, S.m).padding(.top, 62).frame(height: 96)
    }
}

let promise: [(String, String, String)] = [
    ("nosign", "No ads. Ever.", "No ads, and no advertising or tracking code in the app."),
    ("chart.bar.fill", "Your stats, free forever.", "Scoring, scorecards and career stats will always be free."),
    ("iphone", "Your videos stay on your phone.", "Analysis runs on your iPhone. Videos leave it only if you share, save or export them."),
]
let promiseFooter = "Analysis is in beta. If anything in this promise changes we'll tell you here, and \u{201C}free forever\u{201D} won't."
let guestNote = "As a guest everything works. You can create a profile later in Me."

// MARK: Concept A · Floodlit (always dark, like the share cards)

struct FloodGlow: View {
    var body: some View {
        RadialGradient(colors: [Color(hex: Tok.volt, a: 0.16), .clear], center: .top, startRadius: 0, endRadius: 420)
            .frame(height: 520).frame(maxHeight: .infinity, alignment: .top)
    }
}

enum A {
    static let t = Theme(dark: true)
    static let mark = IconConcept.stumps

    static var launch: some View {
        Phone(t: t) { Tile(concept: mark, size: 132).frame(maxHeight: .infinity) }
    }

    static var welcome1: some View {
        Phone(t: t) {
            FloodGlow()
            VStack(alignment: .leading, spacing: 0) {
                TopBar(t: t)
                Tile(concept: mark, size: 64).padding(.bottom, S.l)
                Text("Score your matches.\nStudy your nets.")
                    .font(.system(size: 36, weight: .bold, design: .rounded)).foregroundStyle(t.text)
                    .padding(.bottom, S.s)
                Text("One app for the middle and the nets.")
                    .font(.system(size: 17)).foregroundStyle(t.text2).padding(.bottom, S.l)
                VStack(alignment: .leading, spacing: S.m) {
                    Row(t: t, symbol: "list.number", title: "Score ball by ball",
                        detail: "Undo always on screen. Every ball saved as you go, even offline. Scorecards and career stats.")
                    Divider().overlay(t.stroke)
                    Row(t: t, symbol: "video.fill", title: "Look back at your nets",
                        detail: "Film a session. On-device analysis looks at your footwork, head and balance.",
                        chip: ("Beta", t.warning))
                    HStack(spacing: S.xs) {
                        Image(systemName: "clock")
                        Text("Coming: ball tracking and pitch maps")
                    }
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(t.text3).padding(.leading, 52)
                }
                .padding(S.m)
                .background(t.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                Spacer()
                Dots(t: t, index: 0).frame(maxWidth: .infinity).padding(.bottom, S.m)
                Primary(t: t, title: "Next").padding(.bottom, 42)
            }
            .padding(.horizontal, S.m)
        }
    }

    static var welcome2: some View {
        Phone(t: t) {
            FloodGlow()
            VStack(alignment: .leading, spacing: 0) {
                TopBar(t: t)
                Text("Our promise")
                    .font(.system(size: 36, weight: .bold, design: .rounded)).foregroundStyle(t.text)
                    .padding(.bottom, S.s)
                Text("Crick Routes is built for players, not advertisers.")
                    .font(.system(size: 17)).foregroundStyle(t.text2).padding(.bottom, S.l)
                VStack(alignment: .leading, spacing: S.m) {
                    ForEach(promise.indices, id: \.self) { i in
                        if i > 0 { Divider().overlay(t.stroke) }
                        Row(t: t, symbol: promise[i].0, title: promise[i].1, detail: promise[i].2)
                    }
                }
                .padding(S.m)
                .background(t.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                Text(promiseFooter).font(.system(size: 13, weight: .medium)).foregroundStyle(t.text3)
                    .padding(.top, S.s).padding(.horizontal, S.xs)
                Spacer()
                Dots(t: t, index: 1).frame(maxWidth: .infinity).padding(.bottom, S.m)
                Primary(t: t, title: "Next").padding(.bottom, 42)
            }
            .padding(.horizontal, S.m)
        }
    }

    static var handoff: some View {
        Phone(t: t) {
            FloodGlow()
            VStack(alignment: .leading, spacing: 0) {
                TopBar(t: t, skip: false)
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 56, weight: .regular)).foregroundStyle(t.text)
                    .padding(.bottom, S.l)
                Text("Set up your profile")
                    .font(.system(size: 36, weight: .bold, design: .rounded)).foregroundStyle(t.text)
                    .padding(.bottom, S.s)
                Text("Your name and batting hand. Stored only on this phone: no email or phone number needed.")
                    .font(.system(size: 17)).foregroundStyle(t.text2)
                Spacer()
                Dots(t: t, index: 2).frame(maxWidth: .infinity).padding(.bottom, S.m)
                VStack(spacing: S.s) {
                    Primary(t: t, title: "Create your profile")
                    Secondary(t: t, title: "Continue as a guest")
                    Text(guestNote).font(.system(size: 13, weight: .medium)).foregroundStyle(t.text3)
                        .multilineTextAlignment(.center)
                }
                .padding(.bottom, 34)
            }
            .padding(.horizontal, S.m)
        }
    }
}

// MARK: Concept B · Nets to Middle (follows the phone's appearance; shown in light mode)

struct StripArt: View {   // top-down pitch with example markers, as on the pitch map
    let t: Theme
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let top = 18.0, bottom = h + 10
            func hw(_ y: Double) -> Double { 38 + (y - top) / (bottom - top) * 52 }
            var strip = Path()
            strip.move(to: CGPoint(x: w / 2 - hw(top), y: top)); strip.addLine(to: CGPoint(x: w / 2 + hw(top), y: top))
            strip.addLine(to: CGPoint(x: w / 2 + hw(bottom), y: bottom)); strip.addLine(to: CGPoint(x: w / 2 - hw(bottom), y: bottom))
            strip.closeSubpath()
            ctx.fill(strip, with: .color(t.pitch))
            for y in [50.0, 30.0] {
                var l = Path(); l.move(to: CGPoint(x: w / 2 - hw(y) - (y == 50 ? 14 : -14), y: y))
                l.addLine(to: CGPoint(x: w / 2 + hw(y) + (y == 50 ? 14 : -14), y: y))
                ctx.stroke(l, with: .color(.white.opacity(0.95)), lineWidth: 2.5)
            }
            // Net walls either side.
            for side in [-1.0, 1.0] {
                for i in 0..<9 {
                    let y0 = top + Double(i) * (h / 9)
                    var mesh = Path()
                    mesh.move(to: CGPoint(x: w / 2 + side * (hw(y0) + 26), y: y0))
                    mesh.addLine(to: CGPoint(x: w / 2 + side * (hw(y0 + h / 9) + 26), y: y0 + h / 9))
                    ctx.stroke(mesh, with: .color(t.text.opacity(0.18)), lineWidth: 1.5)
                }
            }
            let markers: [(Double, Double, Color, String)] = [
                (-10, 150, Color(hex: 0x0E7A4F), "circle"), (14, 118, Color(hex: 0x9E5F00), "diamond"),
                (-24, 190, Color(hex: 0x0E7A4F), "circle"), (22, 170, Color(hex: 0xC62D2D), "cross"),
                (4, 210, Color(hex: 0x6A4BC4), "square"),
            ]
            for m in markers {
                let p = CGPoint(x: w / 2 + m.0, y: m.1)
                let r = CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)
                switch m.3 {
                case "diamond":
                    var d = Path(); d.move(to: CGPoint(x: p.x, y: p.y - 8)); d.addLine(to: CGPoint(x: p.x + 8, y: p.y))
                    d.addLine(to: CGPoint(x: p.x, y: p.y + 8)); d.addLine(to: CGPoint(x: p.x - 8, y: p.y)); d.closeSubpath()
                    ctx.fill(d, with: .color(m.2))
                case "cross":
                    var x = Path(); x.move(to: CGPoint(x: r.minX, y: r.minY)); x.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
                    x.move(to: CGPoint(x: r.maxX, y: r.minY)); x.addLine(to: CGPoint(x: r.minX, y: r.maxY))
                    ctx.stroke(x, with: .color(m.2), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                case "square": ctx.fill(Path(roundedRect: r.insetBy(dx: 1, dy: 1), cornerRadius: 2), with: .color(m.2))
                default: ctx.fill(Path(ellipseIn: r), with: .color(m.2))
                }
            }
            let sel = CGPoint(x: w / 2 - 10, y: 150)
            ctx.stroke(Path(ellipseIn: CGRect(x: sel.x - 13, y: sel.y - 13, width: 26, height: 26)),
                       with: .color(t.accent), lineWidth: 3)
        }
    }
}

struct ArtCard<Content: View>: View {
    let t: Theme
    @ViewBuilder var content: Content
    var body: some View {
        ZStack { t.turf; content }
            .frame(height: 330)
            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }
}

struct StripProgress: View {   // page indicator: the ball travels down the 22 yards
    let t: Theme; let step: Int
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(t.pitch).frame(height: 10)
            HStack(spacing: 0) {
                ForEach(0..<3) { i in
                    Circle().fill(i <= step ? t.accent : t.text3.opacity(0.35)).frame(width: i == step ? 18 : 10)
                    if i < 2 { Spacer() }
                }
            }
        }
        .frame(width: 120, height: 18)
        .accessibilityLabel("Page \(step + 1) of 3")
    }
}

enum B {
    static let t = Theme(dark: false)
    static let mark = IconConcept.strip

    static var launch: some View {
        Phone(t: t) { Tile(concept: mark, size: 132).frame(maxHeight: .infinity) }
    }

    static func page(step: Int, @ViewBuilder art: () -> some View, title: String,
                     @ViewBuilder body: () -> some View, button: String) -> some View {
        Phone(t: t) {
            VStack(alignment: .leading, spacing: 0) {
                TopBar(t: t, skip: step < 2)
                ArtCard(t: t, content: art).padding(.bottom, S.l)
                Text(title).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(t.text)
                    .padding(.bottom, S.m)
                body()
                Spacer()
                HStack { StripProgress(t: t, step: step); Spacer() }.padding(.bottom, S.m)
                Primary(t: t, title: button).padding(.bottom, 42)
            }
            .padding(.horizontal, S.m)
        }
    }

    static var welcome1: some View {
        page(step: 0, art: {
            StripArt(t: t).padding(.horizontal, 60)
            VStack {
                HStack { Spacer(); Chip(text: "Example", color: t.simulated).padding(S.m) }
                Spacer()
                HStack(spacing: S.xs) {
                    Text("NETS").font(.system(size: 12, weight: .semibold)).tracking(0.6)
                    Image(systemName: "arrow.right")
                    Text("MIDDLE").font(.system(size: 12, weight: .semibold)).tracking(0.6)
                }
                .foregroundStyle(t.text)
                .padding(.horizontal, S.s).padding(.vertical, 6)
                .background(t.surface.opacity(0.9), in: Capsule())
                .padding(.bottom, S.m)
            }
        }, title: "From the nets to the middle", body: {
            VStack(alignment: .leading, spacing: S.m) {
                Row(t: t, symbol: "list.number", title: "Score your matches",
                    detail: "Ball by ball, saved as you go, even offline.")
                Row(t: t, symbol: "video.fill", title: "Study your nets",
                    detail: "On-device analysis of footwork, head and balance. Ball tracking is coming.",
                    chip: ("Beta", t.warning))
            }
        }, button: "Next")
    }

    static var welcome2: some View {
        page(step: 1, art: {
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous).fill(t.surface)
                    .frame(width: 150, height: 260)
                    .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(t.text.opacity(0.15), lineWidth: 2))
                VStack(spacing: S.s) {
                    Image(systemName: "play.rectangle.fill").font(.system(size: 44)).foregroundStyle(t.text2)
                    Image(systemName: "lock.fill").font(.system(size: 22)).foregroundStyle(t.text)
                    Text("On this phone").font(.system(size: 13, weight: .medium)).foregroundStyle(t.text2)
                }
            }
        }, title: "Our promise", body: {
            VStack(alignment: .leading, spacing: S.s) {
                ForEach(promise.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: S.xs) {
                        Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(t.accent)
                        Text(promise[i].1).font(.system(size: 17, weight: .semibold)).foregroundStyle(t.text)
                    }
                }
                Text(promiseFooter).font(.system(size: 13, weight: .medium)).foregroundStyle(t.text3)
                    .padding(.top, S.xxs)
            }
        }, button: "Next")
    }

    static var handoff: some View {
        Phone(t: t) {
            VStack(alignment: .leading, spacing: 0) {
                TopBar(t: t, skip: false)
                Text("Set up your profile").font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(t.text).padding(.bottom, S.s)
                Text("Stored only on this phone. No email or phone number needed.")
                    .font(.system(size: 17)).foregroundStyle(t.text2).padding(.bottom, S.l)
                VStack(alignment: .leading, spacing: S.m) {
                    Text("NAME").font(.system(size: 12, weight: .semibold)).tracking(0.6).foregroundStyle(t.text2)
                    Text("Your name").font(.system(size: 17)).foregroundStyle(t.text3)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).padding(.horizontal, S.s)
                        .background(t.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Text("BATS").font(.system(size: 12, weight: .semibold)).tracking(0.6).foregroundStyle(t.text2)
                    HStack(spacing: 0) {
                        Text("Right").font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 40)
                            .background(t.surface, in: RoundedRectangle(cornerRadius: 8)).padding(3)
                        Text("Left").font(.system(size: 15)).frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .foregroundStyle(t.text)
                    .background(t.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(S.m)
                .background(t.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                Spacer()
                HStack { StripProgress(t: t, step: 2); Spacer() }.padding(.bottom, S.m)
                VStack(spacing: S.s) {
                    Primary(t: t, title: "Create your profile")
                    Secondary(t: t, title: "Continue as a guest")
                    Text(guestNote).font(.system(size: 13, weight: .medium)).foregroundStyle(t.text3)
                        .multilineTextAlignment(.center)
                }
                .padding(.bottom, 34)
            }
            .padding(.horizontal, S.m)
        }
    }
}

// MARK: Concept C · Thumb-first (art on top, everything you touch in the bottom half)

struct BottomSheet<Content: View>: View {
    let t: Theme
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, S.l).padding(.top, S.l).padding(.bottom, 42)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(t.surface, in: UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous))
            .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

struct NextRow: View {   // Skip and Next side by side, both in thumb reach
    let t: Theme; let index: Int
    var body: some View {
        HStack(spacing: S.m) {
            Text("Skip").font(.system(size: 17)).foregroundStyle(t.text2).frame(minWidth: 64, minHeight: 56)
            Spacer()
            Dots(t: t, index: index)
            Spacer()
            Text("Next").font(.system(size: 17, weight: .semibold)).foregroundStyle(t.onAccent)
                .frame(width: 120, height: 56)
                .background(t.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

enum C {
    static let t = Theme(dark: true)
    static let mark = IconConcept.wagonWheel

    static var launch: some View {
        Phone(t: t) { Tile(concept: mark, size: 132).frame(maxHeight: .infinity) }
    }

    static var welcome1: some View {
        Phone(t: t) {
            IconMark(concept: mark, variant: .dark).frame(width: 360, height: 360).padding(.top, 84)
                .frame(width: phone.width)
                .frame(maxHeight: .infinity, alignment: .top)
            BottomSheet(t: t) {
                Text("1 OF 3").font(.system(size: 12, weight: .semibold)).tracking(0.6).foregroundStyle(t.text3)
                    .padding(.bottom, S.xs)
                Text("Score the match.\nStudy the nets.").font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(t.text).padding(.bottom, S.m)
                VStack(alignment: .leading, spacing: S.s) {
                    Row(t: t, symbol: "list.number", title: "Ball-by-ball scoring",
                        detail: "Saved every ball, even offline. Every shot's route on a wagon wheel.")
                    Row(t: t, symbol: "video.fill", title: "Net-session video",
                        detail: "Footwork, head and balance, on your iPhone. Ball tracking is coming.",
                        chip: ("Beta", t.warning))
                }
                .padding(.bottom, S.l)
                NextRow(t: t, index: 0)
            }
        }
    }

    static var welcome2: some View {
        Phone(t: t) {
            VStack(alignment: .leading, spacing: S.s) {
                ForEach([("0", "ads. Ever."), ("0", "paywalls on your own stats."), ("0", "videos uploaded unless you share them.")],
                        id: \.1) { n, label in
                    HStack(alignment: .firstTextBaseline, spacing: S.s) {
                        Text(n).font(.system(size: 64, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(t.text)
                        Text(label).font(.system(size: 17, weight: .semibold)).foregroundStyle(t.text2)
                    }
                }
            }
            .padding(.horizontal, S.l).padding(.top, 104)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            BottomSheet(t: t) {
                Text("2 OF 3").font(.system(size: 12, weight: .semibold)).tracking(0.6).foregroundStyle(t.text3)
                    .padding(.bottom, S.xs)
                Text("Our promise").font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(t.text).padding(.bottom, S.s)
                Text("No ads. Your stats, free forever. Your videos stay on your phone.")
                    .font(.system(size: 17)).foregroundStyle(t.text2).padding(.bottom, S.s)
                Text(promiseFooter).font(.system(size: 13, weight: .medium)).foregroundStyle(t.text3)
                    .padding(.bottom, S.l)
                NextRow(t: t, index: 1)
            }
        }
    }

    static var handoff: some View {
        Phone(t: t) {
            ZStack {
                Circle().fill(t.turf).frame(width: 300, height: 300)
                Circle().stroke(t.text.opacity(0.16), lineWidth: 3).frame(width: 290, height: 290)
                Image(systemName: "person.fill").font(.system(size: 96)).foregroundStyle(t.text2)
            }
            .padding(.top, 120).frame(maxHeight: .infinity, alignment: .top)
            BottomSheet(t: t) {
                Text("Set up your profile").font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(t.text).padding(.bottom, S.s)
                Text("Your name and batting hand, stored only on this phone. No email or phone number needed.")
                    .font(.system(size: 17)).foregroundStyle(t.text2).padding(.bottom, S.l)
                VStack(spacing: S.s) {
                    Primary(t: t, title: "Create your profile")
                    Secondary(t: t, title: "Continue as a guest")
                    Text(guestNote).font(.system(size: 13, weight: .medium)).foregroundStyle(t.text3)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: Overview strip

struct Overview: View {
    let title: String; let pitch: String; let screens: [AnyView]
    let labels = ["a · Launch", "b · Welcome 1: what it does", "c · Welcome 2: the promise", "d · Hand-off to onboarding"]
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 40, weight: .bold, design: .rounded))
                Text(pitch).font(.system(size: 22)).foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            HStack(alignment: .top, spacing: 40) {
                ForEach(screens.indices, id: \.self) { i in
                    VStack(spacing: 14) {
                        screens[i]
                            .clipShape(RoundedRectangle(cornerRadius: 56, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 56, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 2))
                        Text(labels[i]).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
        .padding(48)
        .frame(width: 1824, height: 1130, alignment: .topLeading)
        .background(Color(hex: 0x0B0F14))
    }
}

MainActor.assumeIsolated {
    let concepts: [(String, String, String, [AnyView])] = [
        ("a-floodlit", "A · Floodlit", "Always dark, like a night session and the share cards. Big type, one card per idea.",
         [AnyView(A.launch), AnyView(A.welcome1), AnyView(A.welcome2), AnyView(A.handoff)]),
        ("b-nets-to-middle", "B · Nets to Middle", "Follows the phone's light or dark mode (light shown). The pitch map is the picture; the ball travels down the strip as you go.",
         [AnyView(B.launch), AnyView(B.welcome1), AnyView(B.welcome2), AnyView(B.handoff)]),
        ("c-thumb-first", "C · Thumb-first", "Art up top, everything you touch in the bottom half: built for one hand at the nets.",
         [AnyView(C.launch), AnyView(C.welcome1), AnyView(C.welcome2), AnyView(C.handoff)]),
    ]
    let names = ["1-launch", "2-welcome-what", "3-welcome-promise", "4-handoff"]
    for (slug, title, pitch, screens) in concepts {
        for (i, s) in screens.enumerated() {
            save(s, size: phone, scale: 3, to: "opening-\(slug)-\(names[i]).png")
        }
        save(Overview(title: title, pitch: pitch, screens: screens), size: CGSize(width: 1824, height: 1130),
             scale: 1, to: "opening-\(slug)-overview.jpg", jpeg: true)
    }
}
