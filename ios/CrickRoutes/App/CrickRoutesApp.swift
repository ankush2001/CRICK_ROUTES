import SwiftUI
import CRDesign

@main
struct CrickRoutesApp: App {
    @State private var environment: Result<AppEnvironment, Error> = Result { try AppEnvironment.live() }

    var body: some Scene {
        WindowGroup {
            switch environment {
            case .success(let env):
                RootTabView().environment(env)
            case .failure(let error):
                ContentUnavailableView("Couldn't start", systemImage: "exclamationmark.triangle",
                                       description: Text(String(describing: error)))
            }
        }
    }
}

struct RootTabView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var homePath: [SessionRoute] = LaunchOptions.openSession.map { [SessionRoute(id: $0)] } ?? []

    var body: some View {
        @Bindable var env = env
        TabView(selection: $env.selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                NavigationStack(path: $homePath) { HomeScreen() }
            }
            Tab("Sessions", systemImage: "rectangle.stack.fill", value: AppTab.sessions) {
                NavigationStack { SessionsScreen() }
            }
            Tab("Analyse", systemImage: "plus.viewfinder", value: AppTab.analyse) {
                NewAnalysisScreen()
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                ComingSoonScreen(title: "Progress", systemImage: "chart.line.uptrend.xyaxis",
                                 message: "Compare sessions over time. Arrives in the progress phase.")
            }
            Tab("Profile", systemImage: "person.crop.circle.fill", value: AppTab.profile) {
                ComingSoonScreen(title: "Profile", systemImage: "person.crop.circle",
                                 message: "Batting hand, level and settings.")
            }
        }
        .tint(CRColor.accent)
    }
}
