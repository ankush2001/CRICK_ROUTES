import SwiftUI

// MARK: - Glass

extension View {
    /// Floating-layer surface: Liquid Glass on iOS 26+, material blur before that.
    /// Use only for layers that float over content (controls, filter bars, sheets).
    @ViewBuilder
    public func crGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(CRColor.surfaceStroke, lineWidth: 1))
        }
    }

    /// Solid content card.
    public func crCard(padding: CGFloat = CRSpacing.m) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
    }
}

// MARK: - Labels

/// Small uppercase section/field label.
public struct CRMicroLabel: View {
    let text: String
    let color: Color
    public init(_ text: String, color: Color = CRColor.textTertiary) { self.text = text; self.color = color }
    public var body: some View {
        Text(text).font(CRFont.micro).tracking(0.6).textCase(.uppercase).foregroundStyle(color)
    }
}

public struct CRSectionHeader: View {
    let title: String
    let trailing: String?
    public init(_ title: String, trailing: String? = nil) { self.title = title; self.trailing = trailing }
    public var body: some View {
        CRAdaptiveStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
            Text(title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let trailing { Text(trailing).font(CRFont.caption).foregroundStyle(CRColor.textSecondary) }
        }
    }
}

/// Marks data produced by the simulated engine. Required wherever simulated values are shown.
public struct CRSimulatedTag: View {
    public init() {}
    public var body: some View {
        Label("Simulated", systemImage: "wand.and.sparkles")
            .font(CRFont.micro).tracking(0.4).textCase(.uppercase)
            .foregroundStyle(CRColor.simulated)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(CRColor.simulated.opacity(0.14), in: Capsule())
            .accessibilityLabel("Simulated analysis. Not based on your real batting.")
    }
}

// MARK: - Confidence

/// Superseded by `ConfidenceBadge`, which also carries the sample size, a "not measurable"
/// style and a "What does this mean?" explanation. Kept only so parallel branches still build.
@available(*, deprecated, message: "Use ConfidenceBadge: no measured number without a badge (docs/DESIGN.md)")
public struct CRConfidencePill: View {
    public enum Level: String { case high = "High", medium = "Medium", low = "Low" }
    let level: Level
    let detail: String?

    public init(_ level: Level, detail: String? = nil) { self.level = level; self.detail = detail }

    /// From a 0...1 value, using the token thresholds (≥0.8 high, <0.6 low).
    public init(value: Double, showPercent: Bool = true) {
        self.level = value >= 0.8 ? .high : (value < 0.6 ? .low : .medium)
        self.detail = showPercent ? "\(Int((value * 100).rounded()))%" : nil
    }

    public var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 2) {
                ForEach(0..<3) { i in
                    Capsule().frame(width: 3, height: 6 + CGFloat(i) * 3)
                        .opacity(i < bars ? 1 : 0.25)
                }
            }
            .frame(height: 12, alignment: .bottom)
            Text(detail ?? level.rawValue).font(CRFont.caption)
        }
        .foregroundStyle(level == .low ? CRColor.warning : CRColor.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(level.rawValue) confidence\(detail.map { ", \($0)" } ?? "")")
    }

    private var bars: Int { switch level { case .high: 3; case .medium: 2; case .low: 1 } }
}

// MARK: - Chips

public struct CRChip: View {
    let title: String
    let isOn: Bool
    let systemImage: String?
    let action: () -> Void

    public init(_ title: String, isOn: Bool, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title; self.isOn = isOn; self.systemImage = systemImage; self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).imageScale(.small) }
                Text(title)
            }
            .font(CRFont.caption)
            .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 32)
            .foregroundStyle(isOn ? CRColor.onAccent : CRColor.textPrimary)
            .background(isOn ? AnyShapeStyle(CRColor.accent) : AnyShapeStyle(CRColor.surface), in: Capsule())
            .overlay(Capsule().stroke(isOn ? .clear : CRColor.surfaceStroke, lineWidth: 1))
            // Looks 32 pt tall but takes a full 44 pt touch.
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Buttons

public struct CRPrimaryButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration)
    }

    private struct PrimaryButtonBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .font(CRFont.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.xs)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(isEnabled ? CRColor.onAccent : CRColor.textSecondary)
                .background(isEnabled ? CRColor.accent : CRColor.surface,
                            in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .opacity(configuration.isPressed && reduceMotion ? 0.8 : 1)
                .animation(CRMotion.animation(CRMotion.select, reduceMotion: reduceMotion), value: configuration.isPressed)
        }
    }
}

public struct CRSecondaryButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(CRFont.callout.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 44)
            .foregroundStyle(CRColor.accent)
            .background(CRColor.accent.opacity(0.12), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Stat

public struct CRStat: View {
    let value: String
    let label: String
    let size: CGFloat
    public init(_ value: String, label: String, size: CGFloat = 28) { self.value = value; self.label = label; self.size = size }
    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(CRFont.number(size, weight: .bold)).foregroundStyle(CRColor.textPrimary)
            Text(label).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Dynamic Type layout

/// A row that stacks vertically at accessibility text sizes, so long labels and big numbers
/// wrap instead of squeezing each other letter by letter. `Spacer`s inside collapse harmlessly.
public struct CRAdaptiveStack<Content: View>: View {
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

/// Lays its children out in a row when they fit, otherwise in a column (for chip and button
/// rows that overflow at large text sizes). Children keep their natural width.
public struct CRFitRow<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    public init(spacing: CGFloat = CRSpacing.xs, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing) { content }
            VStack(alignment: .leading, spacing: spacing) { content }
        }
    }
}
