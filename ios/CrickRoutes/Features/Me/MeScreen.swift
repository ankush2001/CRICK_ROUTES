import SwiftUI
import CRDesign

/// Me tab root. Placeholder owned by stream E (profile, progress, settings), which replaces it.
struct MeScreen: View {
    var body: some View {
        NavigationStack {
            ComingSoonScreen(title: "Me", systemImage: "person.crop.circle",
                             message: "Your profile, batting progress and settings. Being built now.")
                .navigationTitle("Me")
        }
    }
}
