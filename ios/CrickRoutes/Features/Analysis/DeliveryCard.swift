import SwiftUI
import CRContract
import CRDomain
import CRDesign

typealias CRContractDelivery = CRContract.Delivery

/// Everything known about one ball, each fact with its own confidence.
/// Anything the engine couldn't measure says so instead of being hidden or guessed.
struct DeliveryCard: View {
    let model: AnalysisModel
    let delivery: CRContractDelivery
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let category = ContactCategory(delivery)
        let zones = model.zones(of: delivery)
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            CRAdaptiveStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ball \(delivery.index)").font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                    Text("\(Copy.bowler(model.bowler(of: delivery))) · \(Copy.time(delivery.timing.release ?? delivery.timing.start))")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Spacer(minLength: 0)
                CRFitRow(spacing: CRSpacing.xxs) {
                    Label(category.title, systemImage: category.symbol)
                        .font(CRFont.caption)
                        .foregroundStyle(category.color)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(category.color.opacity(0.14), in: Capsule())
                    if simulated { CRSimulatedTag() }
                }
            }

            // Two columns normally; one at accessibility text sizes so nothing is cut short.
            let columns = typeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: CRSpacing.m, alignment: .topLeading), count: columns),
                      alignment: .leading, spacing: CRSpacing.m) {
                field("Length", lengthText(zones), zones?.confidence ?? lengthMarker?.confidence, accuracy: .lengthBand)
                field("Line", zones.map { Copy.line($0.line) }, zones?.confidence)
                field("Shot", delivery.shot?.type.map { Copy.shot($0.value) }, delivery.shot?.type?.confidence)
                field("Contact", contactText, delivery.contact?.timing?.confidence ?? delivery.contact?.quality?.confidence)
                field("Footwork", footworkText, delivery.movement?.initial?.confidence, accuracy: .firstMovement)
                field("Head", delivery.movement?.headStability.map { Copy.headStability($0.value) },
                      delivery.movement?.headStability?.confidence, accuracy: .headStability)
                field("Balance", delivery.movement?.balanceAtContact.map { Copy.balance($0.value) },
                      delivery.movement?.balanceAtContact?.confidence, accuracy: .balance)
                if let speed = model.speedSummary {
                    // Never a bare number: the estimate, its range and Beta, or "not measurable".
                    let r = speed.reading(for: delivery.id)
                    field("Speed", r.map(SpeedCopy.cardText), r?.confidence, accuracy: .ballSpeed,
                          spoken: r.map { "\(SpeedCopy.spoken($0.kph, $0.lowKph, $0.highKph)). Beta" })
                        .accessibilityIdentifier("deliveryCard.speed")
                }
                field("Runs", runsText, nil, measured: false, userLabelled: delivery.outcome?.runs?.source == .userLabeled)
            }

            let related = model.insights(containing: delivery)
            if !related.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    CRMicroLabel("Part of a pattern")
                    ForEach(related) { insight in
                        Label(insight.title, systemImage: insight.kind == .focusArea ? "scope" : "star.fill")
                            .font(CRFont.callout)
                            .foregroundStyle(insight.kind == .focusArea ? CRColor.warning : CRColor.Contact.middled)
                    }
                }
            }
        }
        .crCard()
    }

    /// Length alone (no line), from the length strip: its zone and metres, capped confidence.
    private var lengthMarker: LengthStrip.Marker? {
        model.hasPitchData ? nil : model.lengthStrip?.marker(for: delivery.id)
    }

    private func lengthText(_ zones: DeliveryZones?) -> String? {
        if let zones { return Copy.length(zones.length) }
        guard let m = lengthMarker else { return nil }
        return [m.zone.map { Copy.length($0) }, CalibrationCopy.metres(m.metres)].compactMap { $0 }.joined(separator: " · ")
    }

    private var contactText: String? {
        guard let c = delivery.contact else { return nil }
        if delivery.shot?.type?.value == .leave { return "Left alone" }
        return [c.timing.map { Copy.timing($0.value) }, c.quality.map { _ in ContactCategory(delivery).title }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var footworkText: String? {
        guard let m = delivery.movement?.initial else { return nil }
        if m.value == .forward, let stride = delivery.movement?.frontFootStrideM {
            return "Forward · \(String(format: "%.1f", stride.value)) m"
        }
        return Copy.movement(m.value)
    }

    private var runsText: String? {
        guard let runs = delivery.outcome?.runs else { return nil }
        if let dismissal = delivery.outcome?.dismissal, dismissal.value != .none { return "Out" }
        return runs.value == 0 ? "Dot" : "\(runs.value)"
    }

    private var simulated: Bool { model.result.engine.isSimulated }

    /// A measured field shows its value and badge, or only a "Not measurable" badge (no guess).
    /// Runs aren't measured: the user labels them.
    private func field(_ label: String, _ value: String?, _ confidence: Double?, measured: Bool = true,
                       userLabelled: Bool = false, accuracy: AccuracyMetricID? = nil, spoken: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            CRMicroLabel(label)
            if let value {
                Text(value)
                    .font(CRFont.headline)
                    .foregroundStyle(CRColor.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.8)
                    .accessibilityLabel(spoken ?? value)
            } else if !measured {
                Text("Not labelled").font(CRFont.headline).foregroundStyle(CRColor.textSecondary)
            }
            if userLabelled {
                Label("You labelled", systemImage: "hand.tap").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            } else if measured {
                ConfidenceBadge(measurement: value == nil ? nil : (confidence ?? 0), simulated: simulated)
                    .accuracy(accuracy, in: model.result)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension ContactCategory {
    var symbol: String {
        switch self {
        case .middled: "circle.fill"
        case .edged: "diamond.fill"
        case .beaten: "xmark"
        case .pads: "square.fill"
        case .left: "circle"
        }
    }
}
