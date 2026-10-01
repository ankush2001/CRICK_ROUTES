import SwiftUI
import CRDesign

/// "Share live link" (decision #7): the owner or a scorer turns on an unlisted link that lets
/// anyone watch the score in a web browser, without the app or a sign-in, until it expires
/// (24 hours by default, 7 days at most). Players appear by initials.
struct LiveLinkSheet: View {
    let matchID: String
    let title: String
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var duration = LiveLink.defaultDuration
    @State private var working = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Anyone with the link can follow the score live in a web browser, without the app or a sign-in. It isn't listed or searchable, it stops working when it expires, and players are shown by their initials.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !env.sync.isAvailable {
                    Section {
                        Label(SyncError.unavailable.errorDescription ?? "", systemImage: "icloud.slash")
                            .font(CRFont.callout).foregroundStyle(CRColor.textTertiary)
                            .accessibilityIdentifier("liveLink.unavailable")
                    }
                } else if env.sync.status == .signedOut {
                    Section {
                        Label(SyncError.signedOut.errorDescription ?? "", systemImage: "person.crop.circle.badge.questionmark")
                            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                } else if let link = env.sync.liveLink(for: matchID) {
                    live(link)
                } else {
                    Section("How long") {
                        Picker("Link lasts", selection: $duration) {
                            ForEach(LiveLink.durations, id: \.seconds) { Text($0.label).tag($0.seconds) }
                        }
                    }
                    Section {
                        Button {
                            run { _ = try await env.sync.startLiveLink(for: matchID, duration: duration) }
                        } label: {
                            Label(working ? "Turning on…" : "Turn on live link", systemImage: "dot.radiowaves.left.and.right")
                        }
                        .disabled(working)
                        .accessibilityIdentifier("liveLink.start")
                    }
                }
                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle")
                            .font(CRFont.caption).foregroundStyle(CRColor.warning)
                    }
                }
            }
            .navigationTitle("Live link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func live(_ link: LiveLink) -> some View {
        Section {
            Label("Live until \(link.expiresAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "dot.radiowaves.left.and.right")
                .foregroundStyle(CRColor.textPrimary)
                .accessibilityIdentifier("liveLink.on")
            ShareLink(item: link.url, subject: Text(title), message: Text("Follow \(title) live")) {
                Label("Share link", systemImage: "square.and.arrow.up")
            }
            Text(link.url.absoluteString)
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .textSelection(.enabled)
            Button(role: .destructive) {
                run { try await env.sync.stopLiveLink(for: matchID) }
            } label: {
                Text("Turn off the link now")
            }
            .disabled(working)
        } header: {
            Text("Live now")
        } footer: {
            Text("Turning it off stops the page updating straight away. The match keeps saving on this phone either way.")
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            working = true
            defer { working = false }
            do {
                try await work()
                errorText = nil
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? "That didn't work. Try again."
            }
        }
    }
}
