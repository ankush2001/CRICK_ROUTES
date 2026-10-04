import SwiftUI

// MARK: - Thresholds

/// Confidence tokens for a **single** measurement (one field on one ball), mirroring
/// `design/tokens.json` → `encoding.confidence`. Change them there first.
///
/// Numbers built from many balls (skills, insights, progress) don't use these: their level is
/// worked out in `CRDomain` (`ConfidenceLevel`) from the sample size and the mean confidence,
/// and the app passes that level straight to `ConfidenceBadge`.
public enum CRConfidence {
    /// A 0–1 confidence at or above this is high.
    public static let highAtLeast = 0.8
    /// A 0–1 confidence below this is low (drawn hollow and faded elsewhere).
    public static let lowBelow = 0.6
}

// MARK: - Badge

/// How sure we are about a measured number, and how many balls it rests on:
/// "Medium · 18 balls". No measured number is shown without one (see docs/DESIGN.md).
///
/// - `.measured(level, sampleSize:)` shows the level and, when the number is built from several
///   balls, the sample size. A single measurement passes `sampleSize: nil`.
/// - `.notMeasurable` has its own dashed style and never shows a number.
/// - `simulated` adds the simulated mark and says so to VoiceOver. Screens keep their
///   `CRSimulatedTag` as well.
/// - When `explains` is on (the default) the badge is a button with a 44 pt target that opens
///   "What does this mean?". Turn it off inside another button or link.
public struct ConfidenceBadge: View {
    public enum Level: String, CaseIterable, Sendable {
        case high, medium, low

        /// From one 0–1 confidence value, using the `CRConfidence` token thresholds.
        public init(value: Double) {
            self = value >= CRConfidence.highAtLeast ? .high : (value < CRConfidence.lowBelow ? .low : .medium)
        }

        public var title: String {
            switch self {
            case .high: "High"
            case .medium: "Medium"
            case .low: "Low"
            }
        }
    }

    public enum Reading: Equatable, Sendable {
        case measured(Level, sampleSize: Int?)
        case notMeasurable
    }

    public let reading: Reading
    public let simulated: Bool
    public let explains: Bool
    /// "How accurate is this?" paragraphs for the sheet: what the evaluation set measured for this
    /// metric (or that it hasn't been checked). Nil shows no card (simulated data never gets one).
    public private(set) var accuracy: [String]?

    @State private var explaining = false

    public init(_ reading: Reading, simulated: Bool = false, explains: Bool = true) {
        self.reading = reading
        self.simulated = simulated
        self.explains = explains
    }

    /// A number built from `sampleSize` balls, or a single measurement when `sampleSize` is nil.
    public init(_ level: Level, sampleSize: Int? = nil, simulated: Bool = false, explains: Bool = true) {
        self.init(.measured(level, sampleSize: sampleSize), simulated: simulated, explains: explains)
    }

    /// One 0–1 confidence value (a single measurement), levelled by the token thresholds.
    public init(value: Double, sampleSize: Int? = nil, simulated: Bool = false, explains: Bool = true) {
        self.init(Level(value: value), sampleSize: sampleSize, simulated: simulated, explains: explains)
    }

    /// The same badge with a "How accurate is this?" card in its sheet.
    public func accuracy(_ lines: [String]?) -> ConfidenceBadge {
        var copy = self
        copy.accuracy = lines
        return copy
    }

    /// Something we couldn't measure reliably. Never shows a number.
    public static func notMeasurable(simulated: Bool = false, explains: Bool = true) -> ConfidenceBadge {
        ConfidenceBadge(.notMeasurable, simulated: simulated, explains: explains)
    }

    public var body: some View {
        if explains {
            Button { explaining = true } label: {
                ConfidenceBadgeChip(reading: reading, simulated: simulated)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ConfidenceBadgeText.accessibilityLabel(reading, simulated: simulated))
            .accessibilityHint(ConfidenceBadgeText.accessibilityHint)
            .accessibilityIdentifier(ConfidenceBadgeText.identifier(reading))
            .sheet(isPresented: $explaining) {
                ConfidenceExplanationSheet(reading: reading, simulated: simulated, accuracy: accuracy)
            }
        } else {
            ConfidenceBadgeChip(reading: reading, simulated: simulated)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ConfidenceBadgeText.accessibilityLabel(reading, simulated: simulated))
                .accessibilityIdentifier(ConfidenceBadgeText.identifier(reading))
        }
    }
}

// MARK: - Words

/// Everything the badge says, kept apart from the drawing so it can be unit-tested.
public enum ConfidenceBadgeText {
    /// "1 ball", "18 balls".
    public static func balls(_ n: Int) -> String { "\(n) \(n == 1 ? "ball" : "balls")" }

    /// What the badge shows: "Medium · 18 balls", "High", "Not measurable".
    public static func label(_ reading: ConfidenceBadge.Reading) -> String {
        switch reading {
        case .measured(let level, let n?): "\(level.title) · \(balls(n))"
        case .measured(let level, nil): level.title
        case .notMeasurable: "Not measurable"
        }
    }

    /// What VoiceOver says: "Medium confidence, based on 18 balls".
    public static func accessibilityLabel(_ reading: ConfidenceBadge.Reading, simulated: Bool = false) -> String {
        let base = switch reading {
        case .measured(let level, let n?): "\(level.title) confidence, based on \(balls(n))"
        case .measured(let level, nil): "\(level.title) confidence"
        case .notMeasurable: "Not measurable"
        }
        return simulated ? "\(base). Simulated" : base
    }

    public static let accessibilityHint = "Explains what this means"

    /// `confidenceBadge.<high|medium|low|notMeasurable>`, for UI tests.
    public static func identifier(_ reading: ConfidenceBadge.Reading) -> String {
        switch reading {
        case .measured(let level, _): "confidenceBadge.\(level.rawValue)"
        case .notMeasurable: "confidenceBadge.notMeasurable"
        }
    }

    public static let explanationTitle = "What does this mean?"
    public static let accuracyTitle = "How accurate is this?"

    /// The paragraphs of "What does this mean?", in order.
    public static func explanation(_ reading: ConfidenceBadge.Reading, simulated: Bool = false) -> [String] {
        var parts: [String] = []
        switch reading {
        case .measured(let level, let n):
            switch level {
            case .high: parts.append("We saw this clearly, on enough balls to trust it.")
            case .medium: parts.append("A fair read. Use it as a guide: more balls, or a clearer video, would make it firmer.")
            case .low: parts.append("A rough read: too few balls, or they were hard to see. Don't change your game on this alone.")
            }
            if let n {
                parts.append("It's based on \(balls(n)) where we could measure it clearly. Balls we couldn't see well are left out, not guessed.")
            } else {
                parts.append("It's one measurement, from one ball.")
            }
        case .notMeasurable:
            parts.append("We couldn't measure this reliably from this video, so we show no number rather than guess.")
            parts.append("A steady camera side-on or behind the batter, good light and a longer session usually unlock it.")
        }
        parts.append("Confidence depends on how many balls a number uses and how clearly the video showed each one. High, medium and low describe how sure we are, not how well you batted.")
        if simulated {
            parts.insert("Simulated: this comes from the demo engine, not from your batting.", at: 0)
        }
        return parts
    }
}

// MARK: - Drawing

/// The visible chip. Level is shown by bars and words, not colour alone.
struct ConfidenceBadgeChip: View {
    let reading: ConfidenceBadge.Reading
    let simulated: Bool

    @ScaledMetric(relativeTo: .footnote) private var bar: CGFloat = 3

    var body: some View {
        HStack(alignment: .center, spacing: bar * 1.7) {
            glyph
            Text(ConfidenceBadgeText.label(reading))
                .font(CRFont.caption)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if simulated {
                Image(systemName: "wand.and.sparkles")
                    .imageScale(.small)
                    .foregroundStyle(CRColor.simulated)
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(background, in: RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous))
        .overlay {
            if reading == .notMeasurable {
                RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous)
                    .strokeBorder(CRColor.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
    }

    @ViewBuilder
    private var glyph: some View {
        switch reading {
        case .measured(let level, _):
            HStack(alignment: .bottom, spacing: bar * 0.7) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .frame(width: bar, height: bar * (2 + CGFloat(i)))
                        .opacity(i < bars(level) ? 1 : 0.25)
                }
            }
            .frame(height: bar * 4, alignment: .bottom)
        case .notMeasurable:
            Image(systemName: "eye.slash").imageScale(.small)
        }
    }

    private func bars(_ level: ConfidenceBadge.Level) -> Int {
        switch level {
        case .high: 3
        case .medium: 2
        case .low: 1
        }
    }

    private var tint: Color {
        if case .measured(.low, _) = reading { return CRColor.warning }
        return CRColor.textSecondary
    }

    private var background: Color {
        switch reading {
        case .measured(.low, _): CRColor.warning.opacity(0.12)
        case .measured: CRColor.textPrimary.opacity(0.06)
        case .notMeasurable: .clear
        }
    }
}

/// "What does this mean?": a short sheet opened by tapping a badge.
struct ConfidenceExplanationSheet: View {
    let reading: ConfidenceBadge.Reading
    let simulated: Bool
    var accuracy: [String]? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CRSpacing.m) {
                    CRFitRow(spacing: CRSpacing.xs) {
                        ConfidenceBadge(reading, simulated: simulated, explains: false)
                        if simulated { CRSimulatedTag() }
                    }
                    ForEach(Array(ConfidenceBadgeText.explanation(reading, simulated: simulated).enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .font(CRFont.body)
                            .foregroundStyle(CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let accuracy, !accuracy.isEmpty {
                        VStack(alignment: .leading, spacing: CRSpacing.xs) {
                            Text(ConfidenceBadgeText.accuracyTitle)
                                .font(CRFont.headline)
                                .foregroundStyle(CRColor.textPrimary)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(Array(accuracy.enumerated()), id: \.offset) { _, text in
                                Text(text)
                                    .font(CRFont.callout)
                                    .foregroundStyle(CRColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(CRSpacing.s)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CRColor.textPrimary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("confidenceBadge.accuracy")
                    }
                }
                .padding(CRSpacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(CRColor.background)
            .navigationTitle(ConfidenceBadgeText.explanationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("confidenceBadge.done")
                }
            }
        }
        // Half height normally; full height at accessibility text sizes so the words fit.
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

#Preview("Badges") {
    VStack(alignment: .leading, spacing: 12) {
        ConfidenceBadge(.high, sampleSize: 24)
        ConfidenceBadge(.medium, sampleSize: 18)
        ConfidenceBadge(.low, sampleSize: 9, simulated: true)
        ConfidenceBadge(value: 0.72)
        ConfidenceBadge.notMeasurable()
    }
    .padding()
    .background(CRColor.background)
}
