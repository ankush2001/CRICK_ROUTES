import SwiftUI
import UIKit

// Values mirror design/tokens.json. Change them there first.

extension Color {
    /// Hex like "#RRGGBB" or "#RRGGBBAA".
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }

    static func dynamic(dark: String, light: String) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let hasAlpha = s.count == 8
        let r = CGFloat((v >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = CGFloat((v >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = CGFloat((v >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? CGFloat(v & 0xFF) / 255 : 1
        self.init(red: r, green: g, blue: b, alpha: a)
    }
}

public enum CRColor {
    public static let background = Color.dynamic(dark: "#06100C", light: "#F4F2EA")
    public static let backgroundRaised = Color.dynamic(dark: "#0C1914", light: "#FFFFFF")
    public static let surface = Color.dynamic(dark: "#12211B", light: "#FFFFFF")
    public static let surfaceStroke = Color.dynamic(dark: "#FFFFFF14", light: "#0B181214")
    public static let textPrimary = Color.dynamic(dark: "#F2EFE6", light: "#0B1812")
    public static let textSecondary = Color.dynamic(dark: "#F2EFE69E", light: "#0B18129E")
    public static let textTertiary = Color.dynamic(dark: "#F2EFE666", light: "#0B181266")
    /// Volt. Selection, primary action, current ball — never decorative.
    public static let accent = Color.dynamic(dark: "#C8FF2E", light: "#4B7A00")
    public static let onAccent = Color.dynamic(dark: "#0A1406", light: "#FFFFFF")
    public static let turf = Color.dynamic(dark: "#0E2419", light: "#D5E6D6")
    public static let pitch = Color.dynamic(dark: "#5E4E31", light: "#DCC693")
    public static let pitchBand = Color.dynamic(dark: "#FFFFFF0A", light: "#0000000A")
    public static let chalk = Color.dynamic(dark: "#F2EFE6CC", light: "#FFFFFFE6")
    public static let warning = Color.dynamic(dark: "#FFB547", light: "#8A5300")
    public static let simulated = Color.dynamic(dark: "#7FD1FF", light: "#0B6A9E")

    public enum Contact {
        public static let middled = Color.dynamic(dark: "#3DDC97", light: "#128A5A")
        public static let edge = Color.dynamic(dark: "#FFB547", light: "#B86E00")
        public static let beaten = Color.dynamic(dark: "#FF5D5D", light: "#C62D2D")
        public static let pads = Color.dynamic(dark: "#B79CFF", light: "#6A4BC4")
        public static let noContact = Color.dynamic(dark: "#8FA3B0", light: "#5F6F7A")
    }
}

public enum CRSpacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let s: CGFloat = 12
    public static let m: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
    public static let xxl: CGFloat = 48
}

public enum CRRadius {
    public static let chip: CGFloat = 10
    public static let control: CGFloat = 14
    public static let card: CGFloat = 22
    public static let sheet: CGFloat = 32
}

public enum CRFont {
    public static let display = Font.system(size: 44, weight: .bold, design: .rounded).monospacedDigit()
    public static let title = Font.system(size: 28, weight: .bold)
    public static let title2 = Font.system(size: 22, weight: .semibold)
    public static let headline = Font.system(size: 17, weight: .semibold)
    public static let body = Font.system(size: 17)
    public static let callout = Font.system(size: 15)
    public static let caption = Font.system(size: 13, weight: .medium)
    /// Uppercase label. Apply `.textCase(.uppercase)` + `.tracking(0.6)` via `CRMicroLabel`.
    public static let micro = Font.system(size: 12, weight: .semibold)
    public static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

public enum CRMotion {
    public static let select = Animation.spring(response: 0.3, dampingFraction: 0.8)
    public static let markerDrop = Animation.spring(response: 0.45, dampingFraction: 0.7)
    public static let sheet = Animation.spring(response: 0.4, dampingFraction: 0.9)
    public static let reduced = Animation.easeOut(duration: 0.15)

    /// Chooses the reduced-motion fallback automatically.
    public static func animation(_ preferred: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? reduced : preferred
    }
}
