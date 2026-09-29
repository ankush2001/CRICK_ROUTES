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
    /// Hints and decoration. ≥4.5:1 on dark surfaces, ≥3.5:1 in light mode, so key information
    /// uses `textSecondary` instead.
    public static let textTertiary = Color.dynamic(dark: "#F2EFE680", light: "#0B18128C")
    /// Volt. Selection, primary action, current ball — never decorative.
    public static let accent = Color.dynamic(dark: "#C8FF2E", light: "#4B7A00")
    public static let onAccent = Color.dynamic(dark: "#0A1406", light: "#FFFFFF")
    public static let turf = Color.dynamic(dark: "#0E2419", light: "#D5E6D6")
    public static let pitch = Color.dynamic(dark: "#5E4E31", light: "#DCC693")
    public static let pitchBand = Color.dynamic(dark: "#FFFFFF0A", light: "#0000000A")
    public static let chalk = Color.dynamic(dark: "#F2EFE6CC", light: "#FFFFFFE6")
    /// Text drawn on the pitch strip (chalk lines are too faint for words in light mode).
    public static let pitchLabel = Color.dynamic(dark: "#F2EFE6BF", light: "#3D2F14CC")
    public static let warning = Color.dynamic(dark: "#FFB547", light: "#8A5300")
    public static let simulated = Color.dynamic(dark: "#7FD1FF", light: "#0B6A9E")

    public enum Contact {
        public static let middled = Color.dynamic(dark: "#3DDC97", light: "#0E7A4F")
        public static let edge = Color.dynamic(dark: "#FFB547", light: "#9E5F00")
        public static let beaten = Color.dynamic(dark: "#FF5D5D", light: "#C62D2D")
        public static let pads = Color.dynamic(dark: "#B79CFF", light: "#6A4BC4")
        /// Text on a `beaten` (wicket) fill: dark on the bright dark-mode red, white in light mode.
        public static let onBeaten = Color.dynamic(dark: "#1A0606", light: "#FFFFFF")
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

/// Type scale. Every token follows Dynamic Type: text styles for words, and
/// `crNumberFont(_:weight:)` for big rounded numerals (scaled, with a cap so a score never
/// outgrows the screen). Sizes below are the defaults at the standard "Large" setting.
public enum CRFont {
    /// 44 pt numerals. Prefer `.crNumberFont(44, weight: .bold)` so it scales.
    public static let display = number(44, weight: .bold)
    public static let largeTitle = Font.system(.largeTitle, weight: .bold)          // 34
    public static let title = Font.system(.title, weight: .bold)                    // 28
    public static let title2 = Font.system(.title2, weight: .semibold)              // 22
    public static let headline = Font.system(.headline, weight: .semibold)          // 17
    public static let body = Font.system(.body)                                     // 17
    public static let callout = Font.system(.subheadline)                           // 15
    public static let caption = Font.system(.footnote, weight: .medium)             // 13
    /// Uppercase label, the smallest text in the app (12 pt). Apply `.textCase(.uppercase)` +
    /// `.tracking(0.6)` via `CRMicroLabel`.
    public static let micro = Font.system(.caption, weight: .semibold)              // 12

    /// Rounded numerals scaled for the current Dynamic Type size at the moment of the call.
    /// Views should use `.crNumberFont(_:weight:)`, which also updates live; this is for
    /// places that need a `Font` value (e.g. `Canvas` text).
    public static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: CRNumberScale.scaled(size, by: UIFontMetrics.default.scaledValue(for: 17) / 17),
                weight: weight, design: .rounded).monospacedDigit()
    }
}

/// How numerals grow with Dynamic Type: in step with body text, but capped so a 44 pt score
/// stops at about 57 pt and small numbers at 48 pt (enough for the largest accessibility sizes
/// while keeping a scoreboard on one screen).
public enum CRNumberScale {
    public static func scaled(_ size: CGFloat, by factor: CGFloat) -> CGFloat {
        let cap = max(size * 1.3, 48)
        return min(size * max(factor, 0.8), max(cap, size))
    }
}

private struct CRNumberFontModifier: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    /// Tracks body text: 17 at "Large".
    @ScaledMetric(relativeTo: .body) private var body17: CGFloat = 17

    func body(content: Content) -> some View {
        content.font(.system(size: CRNumberScale.scaled(size, by: body17 / 17), weight: weight, design: .rounded).monospacedDigit())
    }
}

extension View {
    /// Rounded, monospaced numerals of `size` points at the default text size, scaled with
    /// Dynamic Type (capped, see `CRNumberScale`).
    public func crNumberFont(_ size: CGFloat, weight: Font.Weight = .semibold) -> some View {
        modifier(CRNumberFontModifier(size: size, weight: weight))
    }
}

/// Motion tokens. `select`, `markerDrop` and `sheet` read the system Reduce Motion setting
/// each time they're used and become a short fade-speed ease when it's on, so every
/// `withAnimation(CRMotion.select)` respects it without extra plumbing.
public enum CRMotion {
    public static var select: Animation { UIAccessibility.isReduceMotionEnabled ? reduced : .spring(response: 0.3, dampingFraction: 0.8) }
    public static var markerDrop: Animation { UIAccessibility.isReduceMotionEnabled ? reduced : .spring(response: 0.45, dampingFraction: 0.7) }
    public static var sheet: Animation { UIAccessibility.isReduceMotionEnabled ? reduced : .spring(response: 0.4, dampingFraction: 0.9) }
    public static let reduced = Animation.easeOut(duration: 0.15)

    /// Chooses the reduced-motion fallback automatically.
    public static func animation(_ preferred: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? reduced : preferred
    }
}
