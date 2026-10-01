import SwiftUI
import UIKit
import CRScoring
import CRDesign

/// The scorecard's Export menu (Cycle 1 #5): makes the PDF or CSV file on tap and opens the
/// share sheet with it. Nothing is sent anywhere unless the user picks a destination.
/// "Share card" (Cycle 1 #14) opens the image card preview instead.
struct MatchExportMenu: View {
    let match: Match
    @State private var shared: SharedFile?
    @State private var failure: String?
    @State private var showCard = false

    struct SharedFile: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    var body: some View {
        Menu {
            ForEach(MatchExport.Format.allCases) { format in
                Button { export(format) } label: { Label(format.title, systemImage: format.icon) }
                    .accessibilityIdentifier("scorecard.export.\(format.rawValue)")
            }
            Button { showCard = true } label: { Label("Share card (image)", systemImage: "photo.on.rectangle") }
                .accessibilityIdentifier("scorecard.export.card")
        } label: {
            Label("Export", systemImage: "doc.badge.arrow.up")
        }
        .tint(CRColor.textPrimary)
        .accessibilityIdentifier("scorecard.export")
        .sheet(item: $shared) { file in
            ActivitySheet(items: [file.url]).ignoresSafeArea()
        }
        .sheet(isPresented: $showCard) { ShareCardSheet(match: match) }
        .alert("Couldn't export", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func export(_ format: MatchExport.Format) {
        do {
            shared = SharedFile(url: try MatchExport.file(format, for: match))
        } catch {
            failure = "The file couldn't be made (\(error.localizedDescription)). Free up some space on your phone and try again."
        }
    }
}


/// `UIActivityViewController` for files.
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
