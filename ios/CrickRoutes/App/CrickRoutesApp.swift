import SwiftUI
import CRDesign

@main
struct CrickRoutesApp: App {
    @State private var environment: Result<AppEnvironment, Error> = Result { try AppEnvironment.live() }

    var body: some Scene {
        WindowGroup {
            switch environment {
            case .success(let env):
                RootTabView().accountOnboarding().environment(env)
                    // `@AppStorage` reads the app's settings (a separate suite in the test sandbox).
                    .defaultAppStorage(DataLocation.defaults)
                    // Google sign-in and reCAPTCHA redirects (no-op while cloud sign-in is off).
                    .onOpenURL { CloudSetup.handleOpenURL($0) }
            case .failure(let error):
                ContentUnavailableView {
                    Label("Crick Routes couldn't start", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Its built-in analysis settings couldn't be loaded. Close the app and open it again; if it keeps happening, install the latest version. Your saved sessions and matches aren't touched.\n\n\(String(describing: error))")
                }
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
                MeScreen()
            }
        }
        .tint(CRColor.accent)
    }
}
