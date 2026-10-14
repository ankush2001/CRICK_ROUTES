import SwiftUI
import CRContract
import CRDomain
import CRScoring
import CRDesign

/// Welcome pages → sign in → your profile → optional "This is me". Shown when nobody is signed in
/// and always skippable: a guest can use everything. The two welcome pages in front of the
/// sign-in page show on the first launch only (`WelcomePager`, `WelcomeGate`). Also used from
/// Me › Account to add another person.
///
/// Sign-in page: "Continue with Google" (and phone) when this build has cloud sign-in, then
/// "Create a profile on this phone" and "Continue as a guest". A cloud sign-in that creates a new
/// account goes on to the profile step to check its name and batting hand ("completing"); one
/// that signs into an account already on this phone goes straight into the app.
struct OnboardingFlow: View {
    enum Mode { case firstLaunch, newAccount }
    enum Step: String { case welcome, profile, link }

    let mode: Mode
    var onFinish: () -> Void

    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step
    @State private var draft = MeProfile()
    @State private var fromExisting = false
    @State private var created: Account?
    /// The account came from a cloud sign-in: the profile step edits it instead of creating one.
    @State private var completing = false
    /// Whether the last step change went forward (for the slide's direction).
    @State private var forward = true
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
            // A ZStack so the leaving and arriving steps overlap while they slide.
            ZStack {
                Group {
                    switch step {
                    case .welcome: welcome
                    case .profile: profileForm
                    case .link: linkStep
                    }
                }
                .transition(CRMotion.pageTransition(forward: forward, reduceMotion: reduceMotion))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CRColor.background)
            .navigationBarTitleDisplayMode(.inline)
            // The welcome pages keep every control in the bottom half (thumb reach).
            .toolbar(step == .welcome ? .hidden : .automatic, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // After a cloud sign-in the account exists, so there's no going back to sign in.
                    if step == .profile && mode == .firstLaunch && !completing {
                        Button { welcomeStart = .handoff; go(to: .welcome, forward: false) } label: {
                            Label("Back", systemImage: "chevron.left")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    switch (step, mode) {
                    case (.link, _): Button("Skip") { onFinish() }
                    // Signed in already: skipping keeps the account as it is (never signs out to guest).
                    case (_, .firstLaunch) where completing: Button("Skip") { onFinish() }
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
                     onCreateProfile: { go(to: .profile) },
                     onGuest: { skipAsGuest() },
                     onSignIn: { signIn($0) },
                     onCloudSignIn: { cloudSignedIn($0) })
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
                Text(completing ? "Check your profile" : mode == .newAccount ? "Add someone to this phone" : "Create your profile")
            } footer: {
                if completing {
                    Text("You're signed in. Check your name and batting hand; you can change them any time in Me.")
                } else if fromExisting {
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
                if !completing {
                    Text("No email or phone number needed. Your profile is stored only on this phone, and you can change it any time in Me.")
                }
            }
            if let errorText {
                Section { Label(errorText, systemImage: "exclamationmark.triangle").foregroundStyle(CRColor.warning) }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(mode == .newAccount ? "New account" : "Your profile")
        .safeAreaInset(edge: .bottom) {
            Group {
                if completing {
                    Button("Save profile") { saveCompleted() }
                        .accessibilityIdentifier("onboarding.save")
                } else {
                    Button("Create profile") { create() }
                        .accessibilityIdentifier("onboarding.create")
                }
            }
            .buttonStyle(CRPrimaryButtonStyle())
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
                go(to: .link)
            }
        } catch {
            errorText = "The profile couldn't be created. Check the name and try again."
        }
    }

    /// A cloud sign-in finished (`CloudSignInRow` already joined it to this phone's accounts).
    /// A new account goes on to check its profile; an account already here goes into the app.
    private func cloudSignedIn(_ plan: CloudLinkPlan) {
        guard OnboardingRoute.afterCloudSignIn(plan) == .completeProfile, let account = env.auth.currentAccount else {
            onFinish()
            return
        }
        created = account
        completing = true
        if let profile = MeProfileStore(accountID: account.id.rawValue).profile { draft = profile }
        if draft.name.isEmpty { draft.name = account.displayName }
        linked = draft.linkedPlayerID
        errorText = nil
        go(to: .profile)
    }

    /// "Save profile" after a cloud sign-in: the account exists, so this saves its profile (and
    /// its name on the account), then offers "This is me" like a new profile does.
    private func saveCompleted() {
        guard let created, !trimmedName.isEmpty else { return }
        var profile = draft
        profile.name = trimmedName
        profile.linkedPlayerID = linked
        MeProfileStore(accountID: created.id.rawValue).save(profile)
        AccountActions.syncName(env: env, profileName: profile.name)
        // As a first profile would: new analyses start with this batting hand unless one was picked.
        let defaults = DataLocation.defaults
        if defaults.string(forKey: SessionSetup.defaultBattingHandKey) == nil, profile.battingHand != .unknown {
            defaults.set(profile.battingHand.rawValue, forKey: SessionSetup.defaultBattingHandKey)
        }
        errorText = nil
        if players.isEmpty { onFinish() } else { go(to: .link) }
    }

    private func go(to target: Step, forward: Bool = true) {
        self.forward = forward
        withAnimation(CRMotion.sheet) { step = target }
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

/// Where onboarding goes after a cloud sign-in on its sign-in page.
enum OnboardingRoute: Equatable {
    /// A new account was made for the cloud user: check its name and batting hand.
    case completeProfile
    /// The cloud user's account was already on this phone (or the signed-in one got linked).
    case enterApp

    static func afterCloudSignIn(_ plan: CloudLinkPlan) -> OnboardingRoute {
        if case .createAccount = plan { return .completeProfile }
        return .enterApp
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
