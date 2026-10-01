import SwiftUI
import CRDesign

/// Settings › Backups (Cycle 1 #5): the automatic local backups of teams, players and matches,
/// with "Back up now" and restore. Says plainly that they're on this phone only.
struct MeBackupsScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var backups: [ScoringBackups.Info] = []
    @State private var pendingRestore: ScoringBackups.Info?
    @State private var notice: String?

    var body: some View {
        List {
            Section {
                Label("These backups are on this phone only. They aren't uploaded or shared. If you delete the app or lose the phone, they go too. Cloud backup comes later, with sync.",
                      systemImage: "iphone")
                Label("A backup is made automatically when a match finishes, and at least twice a day while you use the app. The last 10 are kept.",
                      systemImage: "clock.arrow.circlepath")
            }
            .font(CRFont.callout)

            Section {
                Button {
                    do {
                        notice = try env.scoring.backUpNow() == nil ? "Nothing has changed since the last backup." : "Backed up."
                    } catch {
                        notice = "The backup couldn't be made (\(error.localizedDescription)). Free up some space on your phone and try again."
                    }
                    reload()
                } label: {
                    Label("Back up now", systemImage: "externaldrive.badge.plus")
                }
                .accessibilityIdentifier("backups.backUpNow")
                if let notice {
                    Text(notice).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        .accessibilityIdentifier("backups.notice")
                }
            }

            Section {
                if backups.isEmpty {
                    Text("No backups yet. One is made as soon as you add a team, a player or a match.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                }
                ForEach(backups) { backup in
                    Button { pendingRestore = backup } label: { row(backup) }
                        .accessibilityIdentifier("backups.row")
                        .accessibilityHint("Restores this backup after asking you")
                }
            } header: {
                Text("Backups on this phone")
            } footer: {
                if !backups.isEmpty {
                    Text("Tap a backup to restore it. Your teams, players and matches now are backed up first, so you can switch back.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(CRColor.background)
        .navigationTitle("Backups")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(pendingRestore.map { "Restore the backup from \($0.header.createdAt.formatted(date: .abbreviated, time: .shortened))?" } ?? "",
                            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                            titleVisibility: .visible, presenting: pendingRestore) { backup in
            Button("Restore \(summary(backup))", role: .destructive) { restore(backup) }
        } message: { backup in
            Text("Your teams, players and matches will be replaced by the ones in this backup (\(summary(backup))). What you have now is backed up first, so you can restore it again from this list.")
        }
        .onAppear(perform: reload)
    }

    private func row(_ backup: ScoringBackups.Info) -> some View {
        HStack(spacing: CRSpacing.s) {
            Image(systemName: "externaldrive").foregroundStyle(CRColor.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(backup.header.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text("\(backup.header.reason.label) · \(summary(backup))")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            Spacer()
            Text(ByteCountFormatter.string(fromByteCount: Int64(backup.bytes), countStyle: .file))
                .font(CRFont.caption.monospacedDigit()).foregroundStyle(CRColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func summary(_ backup: ScoringBackups.Info) -> String {
        let h = backup.header
        func n(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }
        return "\(n(h.matches, "match").replacingOccurrences(of: "matchs", with: "matches")), \(n(h.teams, "team")), \(n(h.players, "player"))"
    }

    private func restore(_ backup: ScoringBackups.Info) {
        do {
            try env.scoring.restore(backup)
            notice = "Restored the backup from \(backup.header.createdAt.formatted(date: .abbreviated, time: .shortened))."
        } catch {
            notice = "That backup couldn't be restored (\(error.localizedDescription)). If anything changed, what you had before is in the newest backup."
        }
        reload()
    }

    private func reload() { backups = env.scoring.listBackups() }
}
