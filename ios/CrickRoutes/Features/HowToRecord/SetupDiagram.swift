import SwiftUI
import CRDesign

/// Where the phone goes, drawn with shapes (no image assets): a top-down pitch with both sets of
/// stumps, and the phone placed for the chosen view. Not to scale; the facts beside it give the numbers.
struct SetupDiagram: View {
    let setup: CameraSetup

    var body: some View {
        Canvas { context, size in
            switch setup {
            case .behindBowler: drawBehindBowler(&context, size)
            case .sideOn: drawSideOn(&context, size)
            }
        }
        .frame(height: setup == .behindBowler ? 220 : 170)
        .background(CRColor.turf, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("setupDiagram")
    }

    private var accessibilityText: String {
        switch setup {
        case .behindBowler:
            "Diagram: the phone stands on a tall tripod 3 to 4 metres behind the bowler's stumps, in line with middle stump, looking down the pitch at the batter's stumps."
        case .sideOn:
            "Diagram: the phone stands level with the middle of the pitch, 16 to 18 metres away, square on, with both sets of stumps in view."
        }
    }

    // MARK: Behind the bowler: pitch runs up the screen, batter's end at the top.

    private func drawBehindBowler(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        let pitch = CGRect(x: w * 0.5 - 22, y: h * 0.08, width: 44, height: h * 0.58)
        ctx.fill(Path(roundedRect: pitch, cornerRadius: 3), with: .color(CRColor.pitch))
        stumps(&ctx, centerX: pitch.midX, y: pitch.minY + 8, horizontal: true)
        crease(&ctx, from: CGPoint(x: pitch.minX - 6, y: pitch.minY + 20), to: CGPoint(x: pitch.maxX + 6, y: pitch.minY + 20))
        stumps(&ctx, centerX: pitch.midX, y: pitch.maxY - 8, horizontal: true)
        crease(&ctx, from: CGPoint(x: pitch.minX - 6, y: pitch.maxY - 20), to: CGPoint(x: pitch.maxX + 6, y: pitch.maxY - 20))

        let phone = CGPoint(x: pitch.midX, y: h * 0.86)
        dashed(&ctx, from: CGPoint(x: phone.x, y: pitch.maxY + 4), to: CGPoint(x: phone.x, y: phone.y - 14))
        phoneMark(&ctx, at: phone)
        label(&ctx, "Batter", at: CGPoint(x: pitch.maxX + 12, y: pitch.minY + 8), anchor: .leading)
        label(&ctx, "Bowler", at: CGPoint(x: pitch.maxX + 12, y: pitch.maxY - 8), anchor: .leading)
        label(&ctx, "3–4 m", at: CGPoint(x: phone.x - 12, y: (pitch.maxY + phone.y) / 2), anchor: .trailing)
        label(&ctx, "2–2.5 m high", at: CGPoint(x: phone.x + 18, y: phone.y), anchor: .leading)
    }

    // MARK: Side-on: pitch runs across, phone square on below the middle.

    private func drawSideOn(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        let pitch = CGRect(x: w * 0.12, y: h * 0.14, width: w * 0.76, height: 30)
        ctx.fill(Path(roundedRect: pitch, cornerRadius: 3), with: .color(CRColor.pitch))
        stumps(&ctx, centerX: pitch.minX + 8, y: pitch.midY, horizontal: false)
        stumps(&ctx, centerX: pitch.maxX - 8, y: pitch.midY, horizontal: false)
        crease(&ctx, from: CGPoint(x: pitch.minX + 20, y: pitch.minY - 5), to: CGPoint(x: pitch.minX + 20, y: pitch.maxY + 5))
        crease(&ctx, from: CGPoint(x: pitch.maxX - 20, y: pitch.minY - 5), to: CGPoint(x: pitch.maxX - 20, y: pitch.maxY + 5))

        let phone = CGPoint(x: pitch.midX, y: h * 0.82)
        dashed(&ctx, from: CGPoint(x: phone.x, y: pitch.maxY + 4), to: CGPoint(x: phone.x, y: phone.y - 14))
        phoneMark(&ctx, at: phone, landscape: true)
        label(&ctx, "Bowler", at: CGPoint(x: pitch.minX, y: pitch.maxY + 14), anchor: .leading)
        label(&ctx, "Batter", at: CGPoint(x: pitch.maxX, y: pitch.maxY + 14), anchor: .trailing)
        label(&ctx, "16–18 m", at: CGPoint(x: phone.x + 10, y: (pitch.maxY + phone.y) / 2 + 4), anchor: .leading)
        label(&ctx, "Landscape", at: CGPoint(x: phone.x + 22, y: phone.y), anchor: .leading)
    }

    // MARK: Pieces

    private func stumps(_ ctx: inout GraphicsContext, centerX: CGFloat, y: CGFloat, horizontal: Bool) {
        for i in -1...1 {
            let r = horizontal
                ? CGRect(x: centerX + CGFloat(i) * 5 - 1.5, y: y - 1.5, width: 3, height: 3)
                : CGRect(x: centerX - 1.5, y: y + CGFloat(i) * 5 - 1.5, width: 3, height: 3)
            ctx.fill(Path(ellipseIn: r), with: .color(CRColor.chalk))
        }
    }

    private func crease(_ ctx: inout GraphicsContext, from a: CGPoint, to b: CGPoint) {
        var p = Path(); p.move(to: a); p.addLine(to: b)
        ctx.stroke(p, with: .color(CRColor.chalk), lineWidth: 1.5)
    }

    private func dashed(_ ctx: inout GraphicsContext, from a: CGPoint, to b: CGPoint) {
        var p = Path(); p.move(to: a); p.addLine(to: b)
        ctx.stroke(p, with: .color(CRColor.accent), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
    }

    private func phoneMark(_ ctx: inout GraphicsContext, at p: CGPoint, landscape: Bool = false) {
        let size = landscape ? CGSize(width: 26, height: 16) : CGSize(width: 16, height: 26)
        let r = CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height)
        ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(CRColor.accent))
    }

    private func label(_ ctx: inout GraphicsContext, _ text: String, at p: CGPoint, anchor: UnitPoint) {
        // Fixed size inside the drawing; the same facts are listed as Dynamic Type text beside it.
        ctx.draw(Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(CRColor.textPrimary), at: p, anchor: anchor)
    }
}
