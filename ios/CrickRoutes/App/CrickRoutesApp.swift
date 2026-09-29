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
            Tab("Matches", systemImage: "cricket.ball.fill", value: AppTab.matches) {
                MatchesHomeScreen()
            }
            Tab("Analyse", systemImage: "plus.viewfinder", value: AppTab.analyse) {
                NewAnalysisScreen()
            }
            Tab("Teams", systemImage: "person.3.fill", value: AppTab.teams) {
                TeamsHomeScreen()
            }
            Tab("Me", systemImage: "person.crop.circle.fill", value: AppTab.me) {
                ComingSoonScreen(title: "Me", systemImage: "person.crop.circle",
                                 message: "Your profile, batting progress and settings.")
            }
        }
        .tint(CRColor.accent)
    }
}
