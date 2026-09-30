import SwiftUI
import CRContract
import CRScoring
import CRDesign

/// Geometry of the top-down field used by the shot sheet and the wagon wheels.
///
/// Seen from behind the batter: straight down the ground is **up**, the batter stands at the
/// bottom end of the pitch in the middle of the oval. A right-hander's off side is on the
/// right; a left-hander's field is mirrored (`ShotPlacement.viewAngle`), so the numbers stored
/// are always in the batter frame.
struct FieldGeometry {
    let size: CGSize
    /// Inner ring (30-yard circle) and the boundary band, as fractions of the oval.
    static let innerScale: CGFloat = 0.5
    static let bandScale: CGFloat = 0.86

    var centre: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }
    var a: CGFloat { size.width / 2 - 3 }
    var b: CGFloat { size.height / 2 - 3 }
    var pitchLength: CGFloat { b * 0.3 }
    var pitchWidth: CGFloat { max(10, a * 0.09) }
    /// The striker's stumps.
    var origin: CGPoint { CGPoint(x: centre.x, y: centre.y + pitchLength / 2) }

    func oval(scale: CGFloat = 1) -> CGRect {
        CGRect(x: centre.x - a * scale, y: centre.y - b * scale, width: 2 * a * scale, height: 2 * b * scale)
    }

    /// Unit direction for a drawing angle (0 = up, positive = right), degrees.
    static func direction(_ viewAngle: Double) -> CGVector {
        let r = viewAngle * .pi / 180
        return CGVector(dx: sin(r), dy: -cos(r))
    }

    /// Distance from `origin` along `dir` to the oval scaled by `scale` around the centre.
    func reach(_ dir: CGVector, scale: CGFloat) -> CGFloat {
        let sa = a * scale, sb = b * scale
        let ox = origin.x - centre.x, oy = origin.y - centre.y
        let A = (dir.dx * dir.dx) / (sa * sa) + (dir.dy * dir.dy) / (sb * sb)
        let B = 2 * ((ox * dir.dx) / (sa * sa) + (oy * dir.dy) / (sb * sb))
        let C = (ox * ox) / (sa * sa) + (oy * oy) / (sb * sb) - 1
        let disc = max(0, B * B - 4 * A * C)
        return max(0, (-B + disc.squareRoot()) / (2 * A))
    }

    func point(viewAngle: Double, scale: CGFloat) -> CGPoint {
        let d = Self.direction(viewAngle)
        let t = reach(d, scale: scale)
        return CGPoint(x: origin.x + d.dx * t, y: origin.y + d.dy * t)
    }

    /// Where a recorded shot is drawn: inside the ring, between ring and rope, or at the rope.
    func point(for shot: ShotPlacement, hand: BattingHand?) -> CGPoint {
        let view = shot.viewAngle(for: hand)
        let d = Self.direction(view)
        let inner = reach(d, scale: Self.innerScale)
        let rope = reach(d, scale: 1)
        let t: CGFloat = switch shot.distance {
        case .inner: inner * 0.72
        case .outer: inner + (reach(d, scale: Self.bandScale) - inner) * 0.6
        case .boundary: rope * 0.965
        }
        return CGPoint(x: origin.x + d.dx * t, y: origin.y + d.dy * t)
    }

    /// A tap on the drawing as a batter-frame placement (type left for the caller).
    func placement(at p: CGPoint, hand: BattingHand?) -> ShotPlacement {
        let dx = p.x - origin.x, dy = p.y - origin.y
        let view = atan2(Double(dx), Double(-dy)) * 180 / .pi
        let angle = ShotPlacement.batterAngle(viewAngle: view, hand: hand)
        let d = Self.direction(view)
        let dist = hypot(dx, dy)
        let distance: ShotDistance = dist <= reach(d, scale: Self.innerScale) ? .inner
            : dist <= reach(d, scale: Self.bandScale) ? .outer : .boundary
        return ShotPlacement(angle: angle, distance: distance)
    }
}

/// The oval with pitch, 30-yard ring, region spokes and labels. Shots and a marker are drawn
/// on top. Purely visual: callers add the gesture and the accessibility.
struct FieldMapCanvas: View {
    var hand: BattingHand?
    var showLabels = true
    var highlight: ShotRegion?
    /// Lines from the batter (a wagon wheel).
    var shots: [PlacedShot] = []
    /// The ball being placed.
    var marker: ShotPlacement?

    var body: some View {
        Canvas { ctx, size in
            let g = FieldGeometry(size: size)
            // Field and rope.
            ctx.fill(Path(ellipseIn: g.oval()), with: .color(CRColor.turf))
            ctx.stroke(Path(ellipseIn: g.oval()), with: .color(CRColor.chalk.opacity(0.9)), lineWidth: 2)
            ctx.stroke(Path(ellipseIn: g.oval(scale: FieldGeometry.innerScale)), with: .color(CRColor.chalk.opacity(0.45)),
                       style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

            if let highlight {
                var wedge = Path()
                wedge.move(to: g.origin)
                let lo = highlight.range.lowerBound, hi = highlight.range.upperBound
                for step in 0...24 {
                    let batter = lo + (hi - lo) * Double(step) / 24
                    wedge.addLine(to: g.point(viewAngle: ShotPlacement.viewAngle(batterAngle: batter, hand: hand), scale: 1))
                }
                wedge.closeSubpath()
                ctx.fill(wedge, with: .color(CRColor.accent.opacity(0.14)))
            }

            // Region spokes.
            for region in ShotRegion.allCases {
                let edge = ShotPlacement.viewAngle(batterAngle: region.range.lowerBound, hand: hand)
                var spoke = Path()
                spoke.move(to: g.point(viewAngle: edge, scale: 0.18))
                spoke.addLine(to: g.point(viewAngle: edge, scale: 1))
                ctx.stroke(spoke, with: .color(CRColor.chalk.opacity(0.12)), lineWidth: 1)
            }

            // Pitch and creases.
            let pitch = CGRect(x: g.centre.x - g.pitchWidth / 2, y: g.centre.y - g.pitchLength / 2, width: g.pitchWidth, height: g.pitchLength)
            ctx.fill(Path(roundedRect: pitch, cornerRadius: 2), with: .color(CRColor.pitch))
            for y in [pitch.minY + 4, pitch.maxY - 4] {
                var crease = Path()
                crease.move(to: CGPoint(x: pitch.minX - 3, y: y))
                crease.addLine(to: CGPoint(x: pitch.maxX + 3, y: y))
                ctx.stroke(crease, with: .color(CRColor.chalk.opacity(0.8)), lineWidth: 1)
            }

            if showLabels {
                for region in ShotRegion.allCases {
                    let at = g.point(viewAngle: ShotPlacement.viewAngle(batterAngle: Double(region.centreAngle), hand: hand), scale: 0.72)
                    let text = Text(region.title).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(region == highlight ? CRColor.textPrimary : CRColor.textSecondary)
                    ctx.draw(text, at: at)
                }
            }

            // Wagon wheel lines: singles thin, fours solid green, sixes thick purple with a bigger dot.
            for shot in shots {
                let end = g.point(for: shot.shot, hand: hand)
                var line = Path()
                line.move(to: g.origin)
                line.addLine(to: end)
                let (color, width, dot) = Self.style(runs: shot.runs, boundary: shot.isBoundary)
                ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: end.x - dot / 2, y: end.y - dot / 2, width: dot, height: dot)), with: .color(color))
            }

            if let marker {
                let end = g.point(for: marker, hand: hand)
                var line = Path()
                line.move(to: g.origin)
                line.addLine(to: end)
                ctx.stroke(line, with: .color(CRColor.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: end.x - 9, y: end.y - 9, width: 18, height: 18)), with: .color(CRColor.accent))
                ctx.stroke(Path(ellipseIn: CGRect(x: end.x - 9, y: end.y - 9, width: 18, height: 18)), with: .color(CRColor.onAccent), lineWidth: 2)
            }

            // Batter.
            ctx.fill(Path(ellipseIn: CGRect(x: g.origin.x - 4, y: g.origin.y - 4, width: 8, height: 8)), with: .color(CRColor.textPrimary))
        }
    }

    static func style(runs: Int, boundary: Bool) -> (Color, CGFloat, CGFloat) {
        if boundary && runs >= 6 { return (CRColor.Contact.pads, 3, 9) }
        if boundary { return (CRColor.Contact.middled, 2.5, 7) }
        if runs == 0 { return (CRColor.textTertiary, 1, 4) }
        return (CRColor.textSecondary, 1.5, 5)
    }
}

/// "Leg side ◂ ▸ Off side" under a field (behind the batter), mirrored for left-handers.
struct FieldSidesLabel: View {
    let hand: BattingHand?

    var body: some View {
        HStack {
            Text(hand == .left ? "Off side" : "Leg side")
            Spacer()
            if hand == .left {
                Label("Left-hander: mirrored", systemImage: "arrow.left.and.right")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(CRColor.textSecondary)
            }
            Spacer()
            Text(hand == .left ? "Leg side" : "Off side")
        }
        .font(CRFont.micro)
        .foregroundStyle(CRColor.textTertiary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hand == .left ? "Left-handed batter: the field is mirrored, off side on the left" : "Leg side on the left, off side on the right")
    }
}

extension StrokeType {
    var title: String {
        switch self {
        case .drive: "Drive"
        case .cut: "Cut"
        case .pull: "Pull"
        case .hook: "Hook"
        case .flick: "Flick"
        case .glance: "Glance"
        case .sweep: "Sweep"
        case .reverseSweep: "Reverse sweep"
        case .loft: "Lofted"
        case .defence: "Defence"
        case .edge: "Edge"
        case .other: "Other"
        }
    }
}

extension ShotDistance {
    var title: String {
        switch self {
        case .inner: "Inner ring"
        case .outer: "Outfield"
        case .boundary: "Boundary"
        }
    }
}
