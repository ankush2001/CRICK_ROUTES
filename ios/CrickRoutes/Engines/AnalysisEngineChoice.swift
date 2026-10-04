import SwiftUI
import CRContract
import CRDesign
import CREngines

/// Which engine analyses new videos, picked in Me › Settings (stream N).
///
/// On a real iPhone your own videos go to the on-device engine by default (founder decision,
/// 2026-10-01): an honest "beta" measurement beats example data that ignores the video. The
/// simulator has no body-pose model, and test launches need predictable results, so both keep the
/// simulated engine unless a test chooses otherwise.
enum AnalysisEngineChoice: String, CaseIterable, Identifiable {
    case simulated
    case onDevice

    static let key = "analysis.engine"
    static var `default`: AnalysisEngineChoice {
        defaultChoice(isTestLaunch: DataLocation.isTestLaunch, isSimulator: isSimulator)
    }

    static func defaultChoice(isTestLaunch: Bool, isSimulator: Bool) -> AnalysisEngineChoice {
        isTestLaunch || isSimulator ? .simulated : .onDevice
    }

    private static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Label("On-device (beta)", systemImage: "figure.cricket")
            .font(CRFont.micro).tracking(0.4).textCase(.uppercase)
            .foregroundStyle(CRColor.accent)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            // One line normally; at accessibility sizes it wraps instead of pushing the screen wider.
            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(CRColor.accent.opacity(0.14), in: Capsule())
            .accessibilityLabel("On-device analysis, beta. Measured from your body movement; accuracy not yet checked.")
    }
}
