import SwiftUI
import CRDomain
import CRDesign

/// Me › Account: who's signed in, switching between people on this phone, sign out, and
/// delete account and data.
struct AccountScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var addingAccount = false
    @State private var editing: Account?
    @State private var confirmSignOut = false
    @State private var deleteStep: DeleteStep?
    @State private var errorText: String?

    private enum DeleteStep: Identifiable {
        case first(Account, AccountDeletionPlan), second(Account, AccountDeletionPlan)
        var id: String {
            switch self {
            case .first(let a, _): "1-\(a.id)"
            case .second(let a, _): "2-\(a.id)"
            }
        }
    }

    var body: some View {
        List {
            header
            peopleSection
            Section {
                CloudSignInRow(inList: true)
                AppleSignInUnavailableRow(inList: true)
                SyncStatusRow()
            } header: {
                Text("Cloud sign-in")
            } footer: {
                Text(env.auth is FirebaseAuthService
                     ? "Accounts live on this phone. Signing in with Google links yours to the cloud and backs up your teams, players and matches (videos stay on this phone)."
                     : "Accounts in this build are local to this phone: nothing is sent to a server, and there's no password. Signing in across devices needs a server, which comes later.")
            }
            if let account = env.auth.currentAccount {
                signOutSection(account)
                deleteSection(account)
            }
            if let issue = env.auth.storageIssue ?? errorText {
                Section { Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(CRColor.warning) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(CRColor.background)
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $addingAccount) {
            OnboardingFlow(mode: .newAccount) { addingAccount = false }
        }
        .sheet(item: $editing) { AccountEditor(account: $0) }
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out") { env.auth.signOut() }
        } message: {
            Text(signOutText)
        }
        .confirmationDialog(firstDeleteTitle, isPresented: Binding(
            get: { if case .first = deleteStep { true } else { false } },
            set: { if !$0, case .first = deleteStep { deleteStep = nil } }), titleVisibility: .visible) {
            if case .first(let account, let plan) = deleteStep {
                Button("Continue", role: .destructive) {
                    // Let the first dialog close before the second one opens.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        deleteStep = .second(account, plan)
                    }
                }
            }
        } message: {
            if case .first(let account, let plan) = deleteStep {
                Text(Self.deletionSummary(plan, cloud: AccountActions.cloudDeletionSummary(env: env, id: account.id)))
            }
        }
        .alert("Delete for good?", isPresented: Binding(
            get: { if case .second = deleteStep { true } else { false } },
            set: { if !$0, case .second = deleteStep { deleteStep = nil } })) {
            if case .second(let account, _) = deleteStep {
                Button("Delete account and data", role: .destructive) { delete(account) }
                Button("Cancel", role: .cancel) { deleteStep = nil }
            }
        } message: {
            if case .second(let account, _) = deleteStep {
                Text("\(account.displayName)'s account and the data listed before will be removed from this phone\(AccountActions.cloudDeletionSummary(env: env, id: account.id) == nil ? "" : " and the cloud"). This can't be undone.")
            }
        }
        #if DEBUG
        .task {
            if ProcessInfo.processInfo.arguments.contains("-confirmDeleteAccount"), let a = env.auth.currentAccount {
                deleteStep = .first(a, AccountActions.deletionPlan(env: env, id: a.id))
            }
        }
        #endif
    }

    // MARK: Sections

    @ViewBuilder private var header: some View {
        Section {
            if let account = env.auth.currentAccount {
                HStack(spacing: CRSpacing.m) {
                    AccountAvatar(account, size: 60)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.displayName).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                        if let contact = [account.email, account.phone].compactMap({ $0 }).first {
                            Text(contact).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        }
                        Text("Signed in · on this phone since \(account.createdAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                Button("Edit account details") { editing = account }
            } else {
                HStack(spacing: CRSpacing.m) {
                    AccountAvatar(guestSize: 60)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Guest").font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                        Text("Everything works without an account. An account keeps your profile separate from others who use this phone, and gets you ready for sync later.")
                            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var peopleSection: some View {
        Section {
            ForEach(env.auth.accounts) { account in
                let isCurrent = account.id == env.auth.currentAccount?.id
                Button {
                    guard !isCurrent else { return }
                    do { try env.auth.signIn(account.id) } catch { errorText = "Couldn't switch to \(account.displayName)." }
                } label: {
                    HStack(spacing: CRSpacing.s) {
                        AccountAvatar(account, size: 32)
                        Text(account.displayName).foregroundStyle(CRColor.textPrimary)
                        Spacer()
                        if isCurrent {
                            Text("Signed in").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            Image(systemName: "checkmark").foregroundStyle(CRColor.accent).fontWeight(.semibold)
                        } else {
                            Text("Switch").font(CRFont.caption.weight(.semibold)).foregroundStyle(CRColor.accent)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(isCurrent ? "\(account.displayName), signed in" : "Switch to \(account.displayName)")
            }
            Button {
                addingAccount = true
            } label: {
                Label(env.auth.accounts.isEmpty ? "Create an account" : "Add someone else", systemImage: "person.badge.plus")
            }
        } header: {
            Text(env.auth.accounts.isEmpty ? "Account" : "People on this phone")
        } footer: {
            Text(env.auth.accounts.count > 1
                 ? "Sharing a phone at nets? Switch to whoever is batting. Each person has their own profile, and new videos are saved under whoever is signed in. Local accounts have no password, so they keep things tidy rather than private."
                 : "Sharing a phone at nets? Add the other person and switch between you here.")
        }
    }

    private func signOutSection(_ account: Account) -> some View {
        Section {
            Button("Sign out") { confirmSignOut = true }
        } footer: {
            Text(signOutText)
        }
    }

    private var signOutText: String {
        guard let cloud = env.auth as? FirebaseAuthService, cloud.isCloudConnected else { return Self.signOutExplanation }
        return Self.signOutExplanation + " You'll also be signed out of Google in Crick Routes."
    }

    private func deleteSection(_ account: Account) -> some View {
        Section {
            Button(role: .destructive) {
                deleteStep = .first(account, AccountActions.deletionPlan(env: env, id: account.id))
            } label: {
                Text("Delete account and data…").foregroundStyle(CRColor.Contact.beaten)
            }
        } footer: {
            Text(env.auth.accounts.count > 1
                 ? "Removes this account, its profile and the videos it saved. Teams, players and matches are shared with the others on this phone, so they stay."
                 : "Removes this account and everything saved in Crick Routes on this phone: videos, analyses, teams, players and matches. You'll be asked twice.")
        }
    }

    // MARK: Copy and actions

    static let signOutExplanation = "Your videos, matches, teams and players stay on this phone: they belong to the phone, not the account. You'll use the app as a guest until you sign back in from this screen."

    private var firstDeleteTitle: String {
        if case .first(let account, _) = deleteStep { return "Delete \(account.displayName)'s account and data?" }
        return ""
    }

    /// "On this phone: …", then, when cloud sign-in is on, what goes from the cloud.
    static func deletionSummary(_ plan: AccountDeletionPlan, cloud: String?) -> String {
        let phone = deletionSummary(plan)
        guard let cloud else { return phone }
        return "On this phone: \(phone)\n\n\(cloud)"
    }

    static func deletionSummary(_ plan: AccountDeletionPlan) -> String {
        let videos = plan.sessionIDs.count
        let videoText = "\(videos) saved \(videos == 1 ? "video and its analysis" : "videos and their analyses")"
        if plan.deletesEverything {
            let what = videos == 0 ? "" : ", \(videoText)"
            return "This removes the account, its profile\(what), and every team, player and match on this phone. Bundled examples stay."
        }
        let what = videos == 0 ? "the account and its profile (it saved no videos)" : "the account, its profile and the \(videoText) it created"
        return "This removes \(what). Teams, players, matches and other people's videos stay."
    }

    private func delete(_ account: Account) {
        deleteStep = nil
        Task {
            do {
                try await AccountActions.deleteAccountEverywhere(env: env, id: account.id)
            } catch let error as CloudAuthError {
                errorText = error.errorDescription
            } catch {
                errorText = "The account couldn't be deleted. Try again."
            }
        }
    }
}

/// Edit name and the optional contact details.
struct AccountEditor: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Account
    @State private var email: String
    @State private var phone: String
    @State private var errorText: String?

    init(account: Account) {
        _draft = State(initialValue: account)
        _email = State(initialValue: account.email ?? "")
        _phone = State(initialValue: account.phone ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Your name", text: $draft.displayName)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    TextField("Email (optional)", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Mobile number (optional)", text: $phone)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                } header: {
                    Text("Contact details")
                } footer: {
                    Text(env.sync.isAvailable
                         ? "Optional, and not needed for anything yet. They aren't shared in QR codes or with other people. When you're signed in with Google, your mobile number is backed up to a private part of your cloud account that only you can read."
                         : "Optional, and not needed for anything yet. They stay on this phone and aren't shared in QR codes or with other people.")
                }
                if let errorText {
                    Section { Label(errorText, systemImage: "exclamationmark.triangle").foregroundStyle(CRColor.warning) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .navigationTitle("Account details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(Account.cleanName(draft.displayName).isEmpty)
                }
            }
        }
        .tint(CRColor.accent)
    }

    private func save() {
        var account = draft
        account.displayName = Account.cleanName(account.displayName)
        account.email = Account.cleanContact(email)
        account.phone = Account.cleanContact(phone)
        do {
            try AccountActions.update(env: env, account: account)
            dismiss()
        } catch {
            errorText = "Couldn't save. Check the name isn't empty."
        }
    }
}
