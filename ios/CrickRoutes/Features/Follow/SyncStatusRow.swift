import SwiftUI
import CRDesign

/// Me › Account: what sync is doing ("Synced 2 min ago", "Waiting for connection", "Sign in
/// with Google to back up to the cloud"), and any match two phones wrote to at once.
struct SyncStatusRow: View {
    @Environment(AppEnvironment.self) private var env
    @State private var working = false
    @State private var errorText: String?

    var body: some View {
        let sync = env.sync
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                HStack(alignment: .top, spacing: CRSpacing.s) {
                    Image(systemName: icon(sync.status)).font(.title3)
                        .foregroundStyle(tint(sync.status))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sync.status.title).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
                        Text(sync.status.detail(now: context.date)).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync.status")
            }
            if sync.isAvailable, sync.status != .signedOut {
                Button(working ? "Syncing…" : "Sync now") {
                    Task {
                        working = true
                        await sync.syncNow()
                        working = false
                    }
                }
                .disabled(working)
                .accessibilityIdentifier("sync.now")
            }
            ForEach(sync.conflicts) { conflict in
                conflictView(conflict)
            }
            if let errorText {
                Label(errorText, systemImage: "exclamationmark.triangle")
                    .font(CRFont.caption).foregroundStyle(CRColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }

    private func conflictView(_ conflict: SyncConflict) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            Label(conflict.message, systemImage: "exclamationmark.2")
                .font(CRFont.caption).foregroundStyle(CRColor.warning)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Use the cloud's copy") { resolve(conflict, .useCloud) }
                Spacer()
                Button("Keep this phone's") { resolve(conflict, .keepPhone) }
            }
            .buttonStyle(.borderless)
            .font(CRFont.caption.weight(.semibold))
            .disabled(working)
        }
        .accessibilityIdentifier("sync.conflict")
    }

    private func resolve(_ conflict: SyncConflict, _ choice: SyncConflict.Choice) {
        Task {
            working = true
            defer { working = false }
            do {
                try await env.sync.resolve(conflict, keeping: choice)
                errorText = nil
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? "That didn't work. Try again."
            }
        }
    }

    private func icon(_ status: SyncStatus) -> String {
        switch status {
        case .unavailable: "icloud.slash"
        case .signedOut: "icloud"
        case .waitingForConnection: "wifi.slash"
        case .syncing: "arrow.triangle.2.circlepath.icloud"
        case .synced: "checkmark.icloud"
        case .problem: "exclamationmark.icloud"
        }
    }

    private func tint(_ status: SyncStatus) -> Color {
        switch status {
        case .synced: CRColor.accent
        case .problem: CRColor.warning
        default: CRColor.textTertiary
        }
    }
}
