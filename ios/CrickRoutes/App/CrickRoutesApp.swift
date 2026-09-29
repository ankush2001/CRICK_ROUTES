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
    @State private var homePath: [SessionRoute] = LaunchOptions.openSession.map { [SessionRoute(id: $0)] } ?? []

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                NavigationStack(path: $homePath) { HomeScreen() }
            }
            Tab("Sessions", systemImage: "rectangle.stack.fill") {
                NavigationStack { SessionsScreen() }
            }
            Tab("Analyse", systemImage: "plus.viewfinder") {
                ComingSoonScreen(title: "New analysis", systemImage: "video.badge.plus",
                                 message: "Record or pick a batting video. Arrives in the video phase.")
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis") {
                ComingSoonScreen(title: "Progress", systemImage: "chart.line.uptrend.xyaxis",
                                 message: "Compare sessions over time. Arrives in the progress phase.")
            }
            Tab("Profile", systemImage: "person.crop.circle.fill") {
                ComingSoonScreen(title: "Profile", systemImage: "person.crop.circle",
                                 message: "Batting hand, level and settings.")
            }
        }
        .tint(CRColor.accent)
    }
}
