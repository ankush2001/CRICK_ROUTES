import SwiftUI
import CRScoring
import CRDesign

/// A share code ready to show: the QR string, or why there isn't one.
struct PreparedShareCode {
    /// Fits in one QR code.
    var qr: String?
    /// Always set when encoding worked: the same code for a link / paste (any length).
    var link: String?
    /// A note when something had to give (e.g. placements left out to fit).
    var note: String?
    var error: String?

    static func make(_ payload: SharePayload, fallback: SharePayload? = nil, fallbackNote: String? = nil) -> PreparedShareCode {
        do {
            let code = try ShareCode.encode(payload)
            return PreparedShareCode(qr: code, link: code)
        } catch ShareCodeError.tooLarge {
            let link = try? ShareCode.encode(payload, maxLength: nil)
            if let fallback, let code = try? ShareCode.encode(fallback) {
                return PreparedShareCode(qr: code, link: link ?? code, note: fallbackNote)
            }
            return PreparedShareCode(qr: nil, link: link,
                                     note: "Too much for one QR code. Share it as a link instead: the other phone pastes it in Scan QR › Paste.")
        } catch {
            return PreparedShareCode(error: "This couldn't be turned into a code (\(error)).")
        }
    }
}

/// Shows a code: the QR, what the other phone should do, a link fallback, and extra actions.
private struct ShareCodeLayout<Actions: View>: View {
    let title: String
    let prepared: PreparedShareCode
    let instructions: String
    let privacy: String
    @ViewBuilder var actions: Actions
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CRSpacing.m) {
                    if let qr = prepared.qr {
                        QRCodeCard(code: qr, caption: instructions)
                    }
                    if let error = prepared.error {
                        Text(error).font(CRFont.callout).foregroundStyle(CRColor.Contact.beaten)
                    }
                    if let note = prepared.note {
                        Label(note, systemImage: "info.circle").font(CRFont.callout).foregroundStyle(CRColor.warning)
                    }
                    Text(instructions).font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                    Label(privacy, systemImage: "lock.fill").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    actions
                    if let link = prepared.link {
                        ShareLink(item: link, subject: Text(title), message: Text("Open Crick Routes › Scan QR › Paste to add this.")) {
                            Label("Share as a link instead", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(CRSpacing.m)
            }
            .background(CRColor.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.tint(CRColor.textPrimary) }
            }
        }
        .tint(CRColor.accent)
    }
}

/// Team › Share: the roster as a QR code (names and roles, no phone numbers).
struct TeamShareSheet: View {
    let team: ScoringTeam
    let players: [ScoringPlayer]
    @State private var prepared: PreparedShareCode

    init(team: ScoringTeam, players: [ScoringPlayer]) {
        self.team = team
        self.players = players
        _prepared = State(initialValue: .make(.team(TeamShare(team: team, players: players))))
    }

    var body: some View {
        ShareCodeLayout(
            title: "Share \(team.name)",
            prepared: prepared,
            instructions: "On the other phone, open Crick Routes › Teams › Scan QR and point the camera here. They'll see the \(team.playerIDs.count) players first, then add the team or merge them into one of theirs.",
            privacy: "Shares names, roles and batting order only. Phone numbers never leave this phone.") { EmptyView() }
    }
}

/// Scoring › Share match (view only) or Hand over scoring.
struct MatchShareSheet: View {
    let match: Match
    let kind: ShareKind
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var prepared: PreparedShareCode?
    @State private var confirmHandover = false

    var body: some View {
        Group {
            if let prepared {
                if kind == .handover { handover(prepared) } else { snapshot(prepared) }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(CRColor.background)
            }
        }
        .task {
            // Prepared once, so the code (and its handover time) doesn't change on re-render.
            guard prepared == nil else { return }
            let unplaced = match.withoutShots()
            prepared = kind == .handover
                ? .make(.handover(match, HandoverInfo(fromAccountID: env.currentAccountID)))
                : .make(.match(match), fallback: .match(unplaced),
                        fallbackNote: "Shot placements were left out so the scorecard fits in one QR code.")
        }
    }

    private func snapshot(_ prepared: PreparedShareCode) -> some View {
        ShareCodeLayout(
            title: "Share match",
            prepared: prepared,
            instructions: "Anyone who scans this in Crick Routes (Matches › Scan QR) sees the scorecard as it is now, view only. It doesn't update live: show a new code for the latest score.",
            privacy: "Shares the teams, names and ball-by-ball record. No phone numbers.") { EmptyView() }
    }

    private func handover(_ prepared: PreparedShareCode) -> some View {
        ShareCodeLayout(
            title: "Hand over scoring",
            prepared: prepared,
            instructions: "The new scorer opens Crick Routes › Matches › Scan QR and scans this. Their phone gets the match so far and carries on scoring.",
            privacy: "Honest note: without a server, the app can't stop two phones scoring the same match. After the handover, stop scoring here.") {
            Button { confirmHandover = true } label: {
                Label("Done: this phone stops scoring", systemImage: "hand.raised.fill")
            }
            .buttonStyle(CRPrimaryButtonStyle())
            .confirmationDialog("Has the new scorer scanned the code?", isPresented: $confirmHandover, titleVisibility: .visible) {
                Button("Yes, make this phone view only") {
                    env.matchAccess.set(.handedOver, for: match.id)
                    dismiss()
                }
            } message: {
                Text("This phone will show the score but not record balls. You can take scoring back later if needed.")
            }
        }
    }
}

extension Match {
    /// A copy with every shot placement removed (to fit a snapshot in one QR code).
    func withoutShots() -> Match {
        var copy = self
        for i in copy.events.indices { copy.setShot(nil, forEventAt: i) }
        return copy
    }
}
