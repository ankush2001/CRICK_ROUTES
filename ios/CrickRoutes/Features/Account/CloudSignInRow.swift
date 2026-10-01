import SwiftUI
import CRDomain
import CRDesign

/// Where cloud sign-in shows up (onboarding's welcome and Me › Account). Honest about the
/// build: without the cloud config it says cloud sign-in isn't set up yet; with it, it offers
/// "Continue with Google" (and phone, when that's switched on).
struct CloudSignInRow: View {
    /// As a plain list row (no outline of its own).
    var inList = false
    /// Called after a successful sign-in (onboarding closes).
    var onSignedIn: () -> Void = {}

    @Environment(AppEnvironment.self) private var env
    @State private var working = false
    @State private var errorText: String?
    @State private var phoneSheet = false

    var body: some View {
        if let cloud = env.auth as? FirebaseAuthService {
            available(cloud)
        } else {
            notSetUp
        }
    }

    // MARK: Not set up

    private var notSetUp: some View {
        let reason: CloudSetup.Reason = if case .notConfigured(let r) = CloudSetup.current { r } else { .noConfigFile }
        return HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: "icloud.slash").font(.title3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Cloud sign-in isn't set up yet").font(CRFont.callout.weight(.semibold))
                Text(reason.explanation).font(CRFont.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(CRColor.textTertiary)
        .padding(inList ? 0 : CRSpacing.s)
        .frame(minHeight: 44)
        .overlay { outline }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cloud.notSetUp")
    }

    // MARK: Available

    @ViewBuilder private func available(_ cloud: FirebaseAuthService) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            if cloud.isCloudConnected, let link = cloud.currentLink {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Signed in with \(link.provider == .google ? "Google" : "your phone number")")
                            .font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
                        if let label = link.label {
                            Text(label).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        }
                        Text("Your teams, players and matches are backed up to the cloud and stay on this phone too. Videos are never uploaded.")
                            .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } icon: {
                    Image(systemName: "checkmark.icloud").foregroundStyle(CRColor.accent)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("cloud.connected")
            } else {
                if let link = cloud.currentLink {
                    Text("Linked to \(link.label ?? link.provider.label). Sign in again to reconnect.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { Task { await google(cloud) } } label: {
                    HStack {
                        Image(systemName: "g.circle.fill").accessibilityHidden(true)
                        Text(working ? "Signing in…" : "Continue with Google")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(CRSecondaryButtonStyle())
                .disabled(working)
                .accessibilityIdentifier("cloud.google")
                if cloud.phoneSignInEnabled {
                    Button("Continue with phone number") { phoneSheet = true }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .disabled(working)
                        .accessibilityIdentifier("cloud.phone")
                }
                Text(cloud.currentAccount == nil
                     ? "Signing in creates your account on this phone and links it to Google, then backs up your teams, players and matches. Videos stay on this phone."
                     : "Links \(cloud.currentAccount?.displayName ?? "this account") to Google and backs up its teams, players and matches. Nothing on this phone is moved or deleted.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let errorText {
                Label(errorText, systemImage: "exclamationmark.triangle")
                    .font(CRFont.caption).foregroundStyle(CRColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(inList ? 0 : CRSpacing.s)
        .overlay { outline }
        .sheet(isPresented: $phoneSheet) {
            PhoneSignInSheet(cloud: cloud) { user in
                phoneSheet = false
                finish(cloud, user)
            }
        }
    }

    @ViewBuilder private var outline: some View {
        if !inList {
            RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1)
        }
    }

    private func google(_ cloud: FirebaseAuthService) async {
        working = true
        errorText = nil
        defer { working = false }
        do {
            finish(cloud, try await cloud.signInWithGoogle())
        } catch CloudAuthError.cancelled {
            // The user closed Google's page: nothing to say.
        } catch {
            errorText = CloudAuthError.map(error).errorDescription
        }
    }

    private func finish(_ cloud: FirebaseAuthService, _ user: CloudUser) {
        do {
            try AccountActions.connectCloud(env: env, cloud: cloud, user: user)
            onSignedIn()
        } catch {
            errorText = "Signed in, but this phone's account couldn't be updated. Try again."
        }
    }
}

/// Phone-number sign-in: number → SMS code. Only reachable when `CloudSetup.phoneSignInEnabled`.
private struct PhoneSignInSheet: View {
    let cloud: FirebaseAuthService
    var onVerified: (CloudUser) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var number = ""
    @State private var code = ""
    @State private var verificationID: String?
    @State private var working = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("+91 98765 43210", text: $number)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                        .disabled(verificationID != nil)
                } header: {
                    Text("Mobile number")
                } footer: {
                    Text("We'll text you a code. You may be asked to confirm you're not a robot first. Your number is kept private: it's never shown to other players.")
                }
                if verificationID != nil {
                    Section("Code from the text message") {
                        TextField("6-digit code", text: $code)
                            .textContentType(.oneTimeCode)
                            .keyboardType(.numberPad)
                    }
                }
                if let errorText {
                    Section { Label(errorText, systemImage: "exclamationmark.triangle").foregroundStyle(CRColor.warning) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .navigationTitle("Sign in with phone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(verificationID == nil ? "Send code" : "Verify") { Task { await next() } }
                        .fontWeight(.semibold)
                        .disabled(working || (verificationID == nil ? number.count < 8 : code.count < 6))
                }
            }
        }
        .tint(CRColor.accent)
    }

    private func next() async {
        working = true
        errorText = nil
        defer { working = false }
        do {
            if let verificationID {
                onVerified(try await cloud.verifyPhoneCode(verificationID: verificationID, code: code))
            } else {
                let cleaned = number.filter { $0.isNumber || $0 == "+" }
                verificationID = try await cloud.sendPhoneCode(to: cleaned)
            }
        } catch {
            errorText = CloudAuthError.map(error).errorDescription
        }
    }
}
