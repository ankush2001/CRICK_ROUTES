import SwiftUI
import CRContract
import CRDomain
import CRScoring
import CRDesign

/// Welcome pages → create your profile → optional "This is me". Shown when nobody is signed in
/// and always skippable: a guest can use everything. The two welcome pages in front of the
/// hand-off show on the first launch only (`WelcomePager`, `WelcomeGate`). Also used from
/// Me › Account to add another person.
struct OnboardingFlow: View {
    enum Mode { case firstLaunch, newAccount }
    enum Step: String { case welcome, profile, link }

    let mode: Mode
    var onFinish: () -> Void

    @Environment(AppEnvironment.self) private var env
    @State private var step: Step
    @State private var draft = MeProfile()
    @State private var fromExisting = false
    @State private var created: Account?
    @State private var linked: PlayerID?
    @State private var errorText: String?
    @State private var prepared = false
    /// The welcome page to open on when `step` becomes `.welcome` (the hand-off after "Back").
    @State private var welcomeStart: WelcomePage?
    private let showsWelcomePages: Bool
    @FocusState private var nameFocused: Bool

    init(mode: Mode, startAt: Step? = nil, onFinish: @escaping () -> Void) {
        self.mode = mode
        self.onFinish = onFinish
        _step = State(initialValue: startAt ?? (mode == .firstLaunch ? .welcome : .profile))
        showsWelcomePages = WelcomeGate.shouldShowPages(mode: mode)
        #if DEBUG
        _welcomeStart = State(initialValue: AccountDebug.welcomePage)
        #endif
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .welcome: welcome
                case .profile: profileForm
                case .link: linkStep
                }
            }
            .background(CRColor.background)
            .navigationBarTitleDisplayMode(.inline)
            // The welcome pages keep every control in the bottom half (thumb reach).
            .toolbar(step == .welcome ? .hidden : .automatic, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step == .profile && mode == .firstLaunch {
                        Button { welcomeStart = .handoff; withAnimation(CRMotion.select) { step = .welcome } } label: {
                            Label("Back", systemImage: "chevron.left")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    switch (step, mode) {
                    case (.link, _): Button("Skip") { onFinish() }
                    case (_, .firstLaunch): Button("Skip") { skipAsGuest() }
                    case (_, .newAccount): Button("Cancel") { onFinish() }
                    }
                }
            }
        }
        .tint(CRColor.accent)
        .interactiveDismissDisabled(mode == .firstLaunch || created != nil)
        .task {
            guard !prepared else { return }
            prepared = true
            let start = AccountActions.startingProfile(env: env)
            draft = start.profile
            fromExisting = start.fromExisting
            linked = start.profile.linkedPlayerID
            #if DEBUG
            if let name = AccountDebug.onboardingName { draft.name = name }
            #endif
        }
    }

    // MARK: Welcome

    private var welcome: some View {
        WelcomePager(showsIntro: showsWelcomePages, startAt: welcomeStart,
                     onCreateProfile: { withAnimation(CRMotion.select) { step = .profile } },
                     onGuest: { skipAsGuest() },
                     onSignIn: { signIn($0) },
                     onCloudSignIn: { onFinish() })
    }

    // MARK: Create your profile

    private var trimmedName: String { Account.cleanName(draft.name) }

    private var profileForm: some View {
        Form {
            Section {
                TextField("Your name", text: $draft.name)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .accessibilityIdentifier("onboarding.name")
            } header: {
                Text(mode == .newAccount ? "Add someone to this phone" : "Create your profile")
            } footer: {
                if fromExisting {
                    Text("Filled in from the profile already on this phone. It moves into your new account.")
                }
            }
            Section("Batting hand") {
                Picker("Batting hand", selection: $draft.battingHand) {
                    Text("Right").tag(BattingHand.right)
                    Text("Left").tag(BattingHand.left)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            Section {
                Picker("Role", selection: $draft.role) {
                    ForEach(PlayerRole.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Playing level", selection: $draft.level) {
                    ForEach(MeProfile.Level.allCases) { Text($0.title).tag($0) }
                }
            } header: {
                Text("Cricket")
            } footer: {
                Text("No email or phone number needed. Your profile is stored only on this phone, and you can change it any time in Me.")
            }
            if let errorText {
                Section { Label(errorText, systemImage: "exclamationmark.triangle").foregroundStyle(CRColor.warning) }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(mode == .newAccount ? "New account" : "Your profile")
        .safeAreaInset(edge: .bottom) {
            Button("Create profile") { create() }
                .buttonStyle(CRPrimaryButtonStyle())
                .accessibilityIdentifier("onboarding.create")
                .disabled(trimmedName.isEmpty)
                .padding(CRSpacing.m)
                .background(CRColor.background)
        }
    }

    // MARK: This is me

    private var players: [ScoringPlayer] {
        env.scoring.players.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var linkStep: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    Text("Which player is you?").font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                    Text("Link yourself to a player in Teams and your runs and wickets from scored matches show on Me, next to your batting progress. Optional.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(Color.clear)
            }
            Section {
                ForEach(players) { p in
                    Button { linked = linked == p.id ? nil : p.id } label: {
                        HStack {
                            Text(ExampleData.isExample(p.id) ? "\(p.name) (example)" : p.name)
                                .foregroundStyle(CRColor.textPrimary)
                            Spacer()
                            if linked == p.id {
                                Image(systemName: "checkmark").foregroundStyle(CRColor.accent).fontWeight(.semibold)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(linked == p.id ? .isSelected : [])
                }
            } header: {
                Text("This is me")
            } footer: {
                Text("Not in the list? Add yourself in Teams later, then choose \"This is me\" in your profile.")
            }
            // Optional, last thing before the app (idea #13). Also in Me › Settings › Help.
            Section {
                NavigationLink { OurPromiseScreen() } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Our promise").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                            Text("No ads, and your own stats free forever.")
                                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        }
                    } icon: {
                        Image(systemName: "hand.raised").foregroundStyle(CRColor.accent)
                    }
                }
                .accessibilityIdentifier("onboarding.ourPromise")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("This is me")
        .safeAreaInset(edge: .bottom) {
            Button(linked == nil ? "Finish without linking" : "Finish") { finishLink() }
                .buttonStyle(CRPrimaryButtonStyle())
                .padding(CRSpacing.m)
                .background(CRColor.background)
        }
    }

    // MARK: Actions

    private func skipAsGuest() {
        env.auth.continueAsGuest()
        onFinish()
    }

    private func signIn(_ account: Account) {
        try? env.auth.signIn(account.id)
        onFinish()
    }

    private func create() {
        guard !trimmedName.isEmpty else { return }
        do {
            var profile = draft
            profile.linkedPlayerID = linked
            created = try AccountActions.createAccount(env: env, profile: profile)
            errorText = nil
            if players.isEmpty {
                onFinish()
            } else {
                withAnimation(CRMotion.select) { step = .link }
            }
        } catch {
            errorText = "The profile couldn't be created. Check the name and try again."
        }
    }

    private func finishLink() {
        if let created {
            let store = MeProfileStore(accountID: created.id.rawValue)
            if var profile = store.profile, profile.linkedPlayerID != linked {
                profile.linkedPlayerID = linked
                store.save(profile)
            }
        }
        onFinish()
    }
}

/// "Sign in with Apple — needs a paid Apple Developer account", disabled.
struct AppleSignInUnavailableRow: View {
    /// As a plain list row (no outline of its own).
    var inList = false

    var body: some View {
        HStack(spacing: CRSpacing.s) {
            Image(systemName: "apple.logo").font(.title3)
            Text(AppleAuthService.unavailableMessage)
                .font(CRFont.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(CRColor.textTertiary)
        .padding(inList ? 0 : CRSpacing.s)
        .frame(minHeight: 44)
        .overlay {
            if !inList {
                RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sign in with Apple, not available. Needs a paid Apple Developer account.")
    }
}

// MARK: First-launch host

extension View {
    /// Presents onboarding on first launch (or under `-showOnboarding` in debug builds).
    func accountOnboarding() -> some View { modifier(AccountOnboardingHost()) }
}

/// Shows onboarding *instead of* the app, not over it. A root-level `fullScreenCover` could get
/// stuck "presented" when the app launched straight into a pushed screen, and then UIKit refused
/// every other sheet in the app (the scoring pad's extras, wicket and field-map sheets).
private struct AccountOnboardingHost: ViewModifier {
    @Environment(AppEnvironment.self) private var env
    @State private var phase: Phase = .deciding

    private enum Phase { case deciding, onboarding, app }

    func body(content: Content) -> some View {
        // A plain branch (no ZStack / transitions): wrapping the tab view in an animated container
        // left UIKit unable to present sheets from pushed screens.
        Group {
            switch phase {
            case .deciding:
                CRColor.background.ignoresSafeArea()
            case .onboarding:
                OnboardingFlow(mode: .firstLaunch, startAt: Self.debugStep) { phase = .app }
            case .app:
                content
            }
        }
        .onAppear {
            guard phase == .deciding else { return }
            #if DEBUG
            if AccountDebug.forceOnboarding { phase = .onboarding; return }
            #endif
            phase = env.auth.state == .signedOut ? .onboarding : .app
        }
    }

    private static var debugStep: OnboardingFlow.Step? {
        #if DEBUG
        AccountDebug.onboardingStep
        #else
        nil
        #endif
    }
}
