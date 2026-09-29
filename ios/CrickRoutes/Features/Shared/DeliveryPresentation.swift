import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// The five visual outcome categories used on the pitch map, ball strip and filters.
enum ContactCategory: String, CaseIterable, Identifiable {
    case middled, edged, beaten, pads, left

    var id: String { rawValue }

    init(_ d: Delivery) {
        switch d.contact?.quality?.value {
        case .middled: self = .middled
        case .thickEdge, .thinEdge: self = .edged
        case .beaten: self = .beaten
        case .pads: self = .pads
        default: self = .left
        }
    }

    var title: String {
        switch self {
        case .middled: "Middled"
        case .edged: "Edged"
        case .beaten: "Beaten"
        case .pads: "Hit pad"
        case .left: "Left"
        }
    }

    var color: Color {
        switch self {
        case .middled: CRColor.Contact.middled
        case .edged: CRColor.Contact.edge
        case .beaten: CRColor.Contact.beaten
        case .pads: CRColor.Contact.pads
        case .left: CRColor.Contact.noContact
        }
    }

    /// Shape is a second channel so the map works without colour.
    var marker: MarkerShape {
        switch self {
        case .middled: .circle
        case .edged: .diamond
        case .beaten: .cross
        case .pads: .square
        case .left: .ring
        }
    }
}

enum MarkerShape {
    case circle, diamond, cross, square, ring

    func path(center c: CGPoint, radius r: CGFloat) -> Path {
        let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        switch self {
        case .circle, .ring:
            return Path(ellipseIn: rect)
        case .square:
            return Path(roundedRect: rect.insetBy(dx: r * 0.1, dy: r * 0.1), cornerRadius: r * 0.3)
        case .diamond:
            var p = Path()
            let k = r * 1.2
            p.move(to: CGPoint(x: c.x, y: c.y - k)); p.addLine(to: CGPoint(x: c.x + k, y: c.y))
            p.addLine(to: CGPoint(x: c.x, y: c.y + k)); p.addLine(to: CGPoint(x: c.x - k, y: c.y)); p.closeSubpath()
            return p
        case .cross:
            var p = Path()
            let k = r * 0.85
            p.move(to: CGPoint(x: c.x - k, y: c.y - k)); p.addLine(to: CGPoint(x: c.x + k, y: c.y + k))
            p.move(to: CGPoint(x: c.x + k, y: c.y - k)); p.addLine(to: CGPoint(x: c.x - k, y: c.y + k))
            return p
        }
    }

    var isStroked: Bool { self == .cross || self == .ring }
}

enum Copy {
    static func length(_ z: LengthZone) -> String {
        switch z {
        case .yorker: "Yorker"
        case .full: "Full"
        case .good: "Good length"
        case .backOfLength: "Back of length"
        case .short: "Short"
        }
    }

    static func lengthShort(_ z: LengthZone) -> String {
        switch z {
        case .yorker: "Yorker"
        case .full: "Full"
        case .good: "Good"
        case .backOfLength: "Back of length"
        case .short: "Short"
        }
    }

    static func line(_ z: LineZone) -> String {
        switch z {
        case .downLeg: "Down leg"
        case .legStump: "Leg stump"
        case .middle: "Middle"
        case .offStump: "Off stump"
        case .outsideOff: "Outside off"
        case .wideOutsideOff: "Wide outside off"
        }
    }

    static func shot(_ s: ShotType) -> String {
        switch s {
        case .leave: "Leave"
        case .forwardDefence: "Forward defence"
        case .backDefence: "Back defence"
        case .coverDrive: "Cover drive"
        case .straightDrive: "Straight drive"
        case .onDrive: "On drive"
        case .squareDrive: "Square drive"
        case .backFootPunch: "Back-foot punch"
        case .cut: "Cut"
        case .lateCut: "Late cut"
        case .pull: "Pull"
        case .hook: "Hook"
        case .flick: "Flick"
        case .glance: "Glance"
        case .sweep: "Sweep"
        case .reverseSweep: "Reverse sweep"
        case .loftedDrive: "Lofted drive"
        case .other, .unknown: "Other shot"
        }
    }

    static func timing(_ t: ContactTiming) -> String {
        switch t {
        case .early: "Early"
        case .onTime: "On time"
        case .late: "Late"
        case .missed: "Missed"
        case .unknown: "Unknown"
        }
    }

    static func movement(_ m: InitialMovement) -> String {
        switch m {
        case .forward: "Forward"
        case .back: "Back"
        case .across: "Across"
        case .none: "Stayed still"
        case .unknown: "Unknown"
        }
    }

    static func headStability(_ v: Double) -> String {
        v >= 0.75 ? "Still" : (v >= 0.6 ? "Some movement" : "Moving")
    }

    static func balance(_ v: Double) -> String {
        v >= 0.75 ? "Balanced" : (v >= 0.6 ? "Slightly off" : "Off balance")
    }

    static func bowler(_ b: Bowler?) -> String {
        guard let b else { return "Unknown bowler" }
        let kind: String = switch b.type {
        case .pace: "\(b.arm == .left ? "LA" : "RA") pace"
        case .spin: "\(b.arm == .left ? "LA" : "RA") spin"
        case .machine: "Machine"
        case .unknown: "Bowler"
        }
        if let name = b.name, b.type != .machine { return "\(name) · \(kind)" }
        return kind
    }

    /// 00:14.7 style video time.
    static func time(_ seconds: Double) -> String {
        let s = max(0, seconds)
        let m = Int(s) / 60
        let rest = s - Double(m * 60)
        return String(format: "%02d:%04.1f", m, rest)
    }
}

extension CRConfidencePill.Level {
    init(_ level: ConfidenceLevel) {
        switch level {
        case .high: self = .high
        case .medium: self = .medium
        case .low: self = .low
        }
    }
}
