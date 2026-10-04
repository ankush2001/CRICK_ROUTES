import SwiftUI
import CRDomain
import CRDesign

enum WelcomePage: String, CaseIterable, Identifiable {
    /// Welcome 1: what the app does.
    case what
    /// Welcome 2: the promise, as three big "0" lines.
    case promise
    /// Into onboarding: create a profile or continue as a guest.
    case handoff

    var id: String { rawValue }
}

/// The opening screens (concept C, "Thumb-first"; docs/DESIGN.md › Brand mark and opening).
/// Made for one hand at the nets: art on top, and everything you touch in a bottom sheet in
/// thumb reach. Skip, the strip page indicator and Next sit on one row; the hand-off has two
/// full-width buttons. The art is decorative (hidden from VoiceOver, every fact is in the sheet's
/// text) and steps aside at accessibility text sizes, where the sheet scrolls instead.
struct WelcomePager: View {
    let pages: [WelcomePage]
    var onCreateProfile: () -> Void
    var onGuest: () -> Void
    var onSignIn: (Account) -> Void
    var onCloudSignIn: () -> Void
    /// Replay from Me › Settings › Help: only the two intro pages; "Close" and "Done" call this.
    var onDone: (() -> Void)?

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: WelcomePage
    @State private var forward = true
    @AccessibilityFocusState private var titleFocused: Bool

    /// `showsIntro`: the two welcome pages come first (first launch only, see `WelcomeGate`).
    init(showsIntro: Bool, startAt: WelcomePage? = nil,
         onCreateProfile: @escaping () -> Void, onGuest: @escaping () -> Void,
         onSignIn: @escaping (Account) -> Void, onCloudSignIn: @escaping () -> Void) {
        self.init(pages: showsIntro ? WelcomePage.allCases : [.handoff], startAt: startAt,
                  onCreateProfile: onCreateProfile, onGuest: onGuest, onSignIn: onSignIn,
                  onCloudSignIn: onCloudSignIn, onDone: nil)
    }

    /// Shows the two intro pages again for someone already set up; no hand-off, nothing changes.
    static func replay(onDone: @escaping () -> Void) -> WelcomePager {
        WelcomePager(pages: [.what, .promise], startAt: nil, onCreateProfile: onDone, onGuest: onDone,
                     onSignIn: { _ in onDone() }, onCloudSignIn: onDone, onDone: onDone)
    }

    private init(pages: [WelcomePage], startAt: WelcomePage?,
                 onCreateProfile: @escaping () -> Void, onGuest: @escaping () -> Void,
                 onSignIn: @escaping (Account) -> Void, onCloudSignIn: @escaping () -> Void,
                 onDone: (() -> Void)?) {
        self.pages = pages
        self.onCreateProfile = onCreateProfile
        self.onGuest = onGuest
        self.onSignIn = onSignIn
        self.onCloudSignIn = onCloudSignIn
        self.onDone = onDone
        _page = State(initialValue: startAt.flatMap { pages.contains($0) ? $0 : nil } ?? pages[0])
    }

    private var index: Int { pages.firstIndex(of: page) ?? 0 }
    private var showsArt: Bool { !typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                pageView(page)
                    .id(page)
                    .transition(transition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(swipe)
            controls
        }
        .background(CRColor.background)
        .onAppear { if page == .handoff { WelcomeGate.markSeen() } }
        .onChange(of: page) { _, new in
            if new == .handoff { WelcomeGate.markSeen() }
            titleFocused = true
        }
    }

    // MARK: Page

    private func pageView(_ p: WelcomePage) -> some View {
        VStack(spacing: 0) {
            if showsArt {
                art(p)
                    .padding(.horizontal, CRSpacing.l)
                    .padding(.vertical, CRSpacing.m)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
            ViewThatFits(in: .vertical) {
                text(p)
                ScrollView { text(p) }.scrollBounceBehavior(.basedOnSize)
            }
            .frame(maxWidth: .infinity, maxHeight: showsArt ? nil : .infinity, alignment: .top)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: CRRadius.sheet, topTrailingRadius: CRRadius.sheet, style: .continuous)
                    .fill(CRColor.backgroundRaised)
            )
            .layoutPriority(1)
        }
    }

    @ViewBuilder private func art(_ p: WelcomePage) -> some View {
        switch p {
        case .what:
            CRStripMark()
                .clipShape(RoundedRectangle(cornerRadius: CRRadius.sheet, style: .continuous))
                .frame(maxWidth: 300, maxHeight: 300)
        case .promise:
            ViewThatFits(in: .vertical) {
                zeros(numeral: 76, spacing: CRSpacing.m)
                zeros(numeral: 48, spacing: CRSpacing.xs)
                Color.clear
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .handoff:
            Image(systemName: "person.fill")
                .font(.system(size: 64, weight: .medium))
                .foregroundStyle(CRColor.textTertiary)
                .frame(maxWidth: 220, maxHeight: 220)
                .aspectRatio(1, contentMode: .fit)
                .background(Circle().fill(CRColor.turf))
                .overlay(Circle().stroke(CRColor.surfaceStroke, lineWidth: 2))
        }
    }

    private func zeros(numeral: CGFloat, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(WelcomeText.zeros) { zero in
                HStack(alignment: .firstTextBaseline, spacing: CRSpacing.s) {
                    Text("0").font(CRFont.number(numeral, weight: .bold)).foregroundStyle(CRColor.textPrimary)
                    Text(zero.text).font(CRFont.headline).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Sheet text

    @ViewBuilder private func text(_ p: WelcomePage) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            switch p {
            case .what:
                title(WelcomeText.whatTitle)
                ForEach(WelcomeText.features) { feature($0) }
            case .promise:
                title(WelcomeText.promiseTitle)
                Text(WelcomeText.promiseSummary)
                    .font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(WelcomeText.promiseFooter)
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                NavigationLink { OurPromiseScreen() } label: {
                    HStack(spacing: CRSpacing.xxs) {
                        Text(WelcomeText.readPromise)
                        Image(systemName: "chevron.right").imageScale(.small).accessibilityHidden(true)
                    }
                    .font(CRFont.callout.weight(.semibold))
                    .foregroundStyle(CRColor.textPrimary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("welcome.readPromise")
            case .handoff:
                title(WelcomeText.handoffTitle)
                Text(WelcomeText.handoffBody)
                    .font(CRFont.body).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                accountsOnThisPhone
                CloudSignInRow { onCloudSignIn() }
                AppleSignInUnavailableRow()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CRSpacing.l)
        .padding(.top, CRSpacing.l)
        .padding(.bottom, CRSpacing.s)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(CRFont.title).foregroundStyle(CRColor.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleFocused)
    }

    private func feature(_ f: WelcomeText.Feature) -> some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            if !typeSize.isAccessibilitySize {   // at the largest sizes the words need the width
                Image(systemName: f.symbol)
                    .font(.title3).foregroundStyle(CRColor.textSecondary)
                    .frame(width: 30)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: CRSpacing.xs) {
                    Text(f.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    if f.beta {
                        Text(WelcomeText.betaChip)
                            .font(CRFont.micro).tracking(0.4).textCase(.uppercase)
                            .foregroundStyle(CRColor.warning)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .overlay(Capsule().stroke(CRColor.warning, lineWidth: 1))
                            .fixedSize()
                    }
                }
                Text(f.body).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var accountsOnThisPhone: some View {
        if !env.auth.accounts.isEmpty {
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                CRSectionHeader("Already on this phone")
                ForEach(env.auth.accounts) { account in
                    Button { onSignIn(account) } label: {
                        HStack(spacing: CRSpacing.s) {
                            AccountAvatar(account, size: 32)
                            Text("Continue as \(account.displayName)").font(CRFont.headline)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(CRColor.textPrimary)
                        .crCard(padding: CRSpacing.s)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Controls (bottom, in thumb reach)

    private var controls: some View {
        VStack(spacing: CRSpacing.s) {
            if page == .handoff {
                if pages.count > 1 { progress }
                Button(WelcomeText.createProfile) { onCreateProfile() }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .accessibilityIdentifier("onboarding.createProfile")
                Button(WelcomeText.guest) { onGuest() }
                    .buttonStyle(OutlineButtonStyle())
                    .accessibilityIdentifier("onboarding.guest")
                Text(WelcomeText.guestNote)
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else if typeSize.isAccessibilitySize {
                progress
                nextButton
                skipButton
            } else {
                HStack(spacing: CRSpacing.s) {
                    skipButton
                    Spacer(minLength: 0)
                    progress
                    Spacer(minLength: 0)
                    nextButton.frame(width: 132)
                }
            }
        }
        .padding(.horizontal, CRSpacing.l)
        .padding(.top, CRSpacing.xs)
        .padding(.bottom, CRSpacing.s)
        .frame(maxWidth: .infinity)
        .background(CRColor.backgroundRaised.ignoresSafeArea(edges: .bottom))
    }

    private var progress: some View { CRStripProgress(page: index, count: pages.count) }

    private var isLastReplayPage: Bool { onDone != nil && page == pages.last }

    private var skipButton: some View {
        Button(onDone == nil ? WelcomeText.skip : WelcomeText.close) {
            if let onDone { onDone() } else { go(to: .handoff) }
        }
            .font(CRFont.headline)
            .foregroundStyle(CRColor.textSecondary)
            .frame(minWidth: 54, minHeight: 54)
            .contentShape(Rectangle())
            .accessibilityHint(onDone == nil ? "Goes to creating your profile or continuing as a guest" : "Closes the welcome pages")
            .accessibilityIdentifier("welcome.skip")
    }

    private var nextButton: some View {
        Button(isLastReplayPage ? WelcomeText.done : WelcomeText.next) {
            if isLastReplayPage { onDone?() } else { go(by: 1) }
        }
            .buttonStyle(CRPrimaryButtonStyle())
            .accessibilityIdentifier("welcome.next")
    }

    // MARK: Paging

    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
            if value.translation.width < -60 { go(by: 1) } else if value.translation.width > 60 { go(by: -1) }
        }
    }

    private func go(by step: Int) {
        let target = index + step
        guard pages.indices.contains(target) else { return }
        go(to: pages[target])
    }

    private func go(to target: WelcomePage) {
        guard target != page, let to = pages.firstIndex(of: target) else { return }
        forward = to > index
        withAnimation(CRMotion.animation(CRMotion.sheet, reduceMotion: reduceMotion)) { page = target }
    }
}

/// Full-width, outlined: the quieter of two stacked choices ("Continue as a guest").
private struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(CRFont.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(CRColor.textPrimary)
            .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
