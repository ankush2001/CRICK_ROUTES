import SwiftUI
import CRDesign

/// Matches tab root. Placeholder owned by stream C (match scoring UI), which replaces it.
struct MatchesHomeScreen: View {
    var body: some View {
        NavigationStack {
            ComingSoonScreen(title: "Matches", systemImage: "cricket.ball",
                             message: "Score a match ball by ball. Being built now.")
                .navigationTitle("Matches")
        }
    }
}
