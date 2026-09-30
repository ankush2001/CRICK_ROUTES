import SwiftUI
import CRContract
import CRDesign
import CREngines

/// Which engine analyses new videos, picked in Me › Settings (stream N).
///
/// Simulated stays the default until the Vision Lab has accuracy numbers from the evaluation set
/// (docs/ML.md). UI tests always start from a fresh sandbox, so they always use the simulated engine.
enum AnalysisEngineChoice: String, CaseIterable, Identifiable {
    case simulated
    case onDevice

    static let key = "analysis.engine"
    static let `default` = AnalysisEngineChoice.simulated

    var id: String { rawValue }

    var title: String {
        switch self {
        case .simulated: "Simulated"
        case .onDevice: "On-device (beta)"
        }
    }

    /// The choice stored in the app's settings.
    static func current(in defaults: UserDefaults = DataLocation.defaults) -> AnalysisEngineChoice {
        defaults.string(forKey: key).flatMap(AnalysisEngineChoice.init(rawValue:)) ?? .default
    }

    /// Whether a result came from the on-device pose engine.
    static func isOnDevice(_ engine: EngineInfo) -> Bool { engine.id == PoseAnalysis.engineID }
}

/// Marks results from the on-device pose engine, which is real but not yet checked against
/// labelled clips. Shown wherever the simulated engine would show `CRSimulatedTag`.
struct OnDeviceBetaTag: View {
    var body: some View {
        Label("On-device (beta)", systemImage: "figure.cricket")
            .font(CRFont.micro).tracking(0.4).textCase(.uppercase)
            .foregroundStyle(CRColor.accent)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(CRColor.accent.opacity(0.14), in: Capsule())
            .accessibilityLabel("On-device analysis, beta. Measured from your body movement; accuracy not yet checked.")
    }
}
