import SwiftUI
import CRDesign

/// Teams tab root. Placeholder owned by stream D (teams, players & stats UI), which replaces it.
struct TeamsHomeScreen: View {
    var body: some View {
        NavigationStack {
            ComingSoonScreen(title: "Teams", systemImage: "person.3",
                             message: "Your teams, players and career stats. Being built now.")
                .navigationTitle("Teams")
        }
    }
}
