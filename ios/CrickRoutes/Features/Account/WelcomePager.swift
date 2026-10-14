import SwiftUI
import CRDomain
import CRDesign

enum WelcomePage: String, CaseIterable, Identifiable {
    /// Welcome 1, the landing: what the app does, under the animated strip.
    case what
    /// Welcome 2: the promise, as three big "0" lines.
    case promise
    /// Sign in: Google (and phone) when cloud sign-in is on, then create a profile on this phone
    /// or continue as a guest. Without cloud sign-in it's the local hand-off, as before.
    /// (The raw value stays "handoff" for `-welcomePage handoff`.)
    case handoff

    var id: String { rawValue }
}

/// The opening screens (concept C, "Thumb-first"; docs/DESIGN.md › Brand mark and opening, and
/// › First run). Made for one hand at the nets: art on top, and everything you touch in a bottom
/// sheet in thumb reach. Skip, the strip page indicator and Next sit on one row; the sign-in page
/// stacks its choices at the bottom. The art is decorative (hidden from VoiceOver, every fact is in
/// the sheet's text) and steps aside at accessibility text sizes, where the sheet scrolls instead.
///
/// Motion: the landing's strip plays its delivery once (`CRStripHero`), each page's text and
/// buttons settle in one after another (`crEntrance`), and pages slide in the direction of travel.
/// Under Reduce Motion all of it is static and pages fade.
struct WelcomePager: View {
    let pages: [WelcomePage]
    var onCreateProfile: () -> Void
    var onGuest: () -> Void
    var onSignIn: (Account) -> Void
    var onCloudSignIn: (CloudLinkPlan) -> Void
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
         onSignIn: @escaping (Account) -> Void, onCloudSignIn: @escaping (CloudLinkPlan) -> Void) {
        self.init(pages: showsIntro ? WelcomePage.allCases : [.handoff], startAt: startAt,
                  onCreateProfile: onCreateProfile, onGuest: onGuest, onSignIn: onSignIn,
                  onCloudSignIn: onCloudSignIn, onDone: nil)
    }

    /// Shows the two intro pages again for someone already set up; no hand-off, nothing changes.
    static func replay(onDone: @escaping () -> Void) -> WelcomePager {
        WelcomePager(pages: [.what, .promise], startAt: nil, onCreateProfile: onDone, onGuest: onDone,
                     onSignIn: { _ in onDone() }, onCloudSignIn: { _ in onDone() }, onDone: onDone)
    }

    private init(pages: [WelcomePage], startAt: WelcomePage?,
                 onCreateProfile: @escaping () -> Void, onGuest: @escaping () -> Void,
                 onSignIn: @escaping (Account) -> Void, onCloudSignIn: @escaping (CloudLinkPlan) -> Void,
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
    /// Cloud sign-in is on in this build: the sign-in page leads with Google.
    private var cloud: Bool { CloudSignInRow.isAvailable(env.auth) }
    /// At accessibility text sizes the sign-in choices scroll with the sheet's text instead of
    /// being pinned to the bottom, where four wrapped buttons wouldn't fit.
    private var choicesInSheet: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                pageView(page)
                    .id(page)
                    .transition(CRMotion.pageTransition(forward: forward, reduceMotion: reduceMotion))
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
            // The landing: the ball runs down the strip once and lands as a selected marker.
            CRStripHero()
                .clipShape(RoundedRectangle(cornerRadius: CRRadius.sheet, style: .continuous))
                .frame(maxWidth: 300, maxHeight: 300)
                .crEntrance(0)
        case .promise:
            ViewThatFits(in: .vertical) {
                zeros(numeral: 76, spacing: CRSpacing.m)
                zeros(numeral: 48, spacing: CRSpacing.xs)
                Color.clear
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .handoff:
            brandLockup
        }
    }

    /// The mark and the name, for the sign-in page.
    private var brandLockup: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: CRSpacing.s) {
                CRStripMark()
                    .frame(width: 120, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
                    .crEntrance(0)
                Text(WelcomeText.brandName)
                    .font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                    .crEntrance(1)
            }
            CRStripMark()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                .crEntrance(0)
            Color.clear
        }
    }

    private func zeros(numeral: CGFloat, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(WelcomeText.zeros.enumerated()), id: \.element.id) { i, zero in
                HStack(alignment: .firstTextBaseline, spacing: CRSpacing.s) {
                    Text("0").font(CRFont.number(numeral, weight: .bold)).foregroundStyle(CRColor.textPrimary)
                    Text(zero.text).font(CRFont.headline).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .crEntrance(i)
            }
        }
    }

    // MARK: Sheet text

    @ViewBuilder private func text(_ p: WelcomePage) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            switch p {
            case .what:
                title(WelcomeText.whatTitle).crEntrance(1)
                ForEach(Array(WelcomeText.features.enumerated()), id: \.element.id) { i, f in
                    feature(f).crEntrance(2 + i)
                }
            case .promise:
                title(WelcomeText.promiseTitle).crEntrance(1)
                Text(WelcomeText.promiseSummary)
                    .font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .crEntrance(2)
                Text(WelcomeText.promiseFooter)
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .crEntrance(3)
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
                .crEntrance(4)
            case .handoff:
                title(WelcomeText.title(cloud: cloud)).crEntrance(1)
                Text(WelcomeText.body(cloud: cloud))
                    .font(CRFont.body).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .crEntrance(2)
                if cloud {
                    Text(WelcomeText.signInLocalNote)
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .crEntrance(3)
                }
                accountsOnThisPhone.crEntrance(4)
                if choicesInSheet { choices }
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
                if !choicesInSheet { choices }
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
                .crEntrance(5)
            }
        }
        .padding(.horizontal, CRSpacing.l)
        .padding(.top, CRSpacing.xs)
        .padding(.bottom, CRSpacing.s)
        .frame(maxWidth: .infinity)
        .background(CRColor.backgroundRaised.ignoresSafeArea(edges: .bottom))
    }

    /// The sign-in page's choices, most likely first: cloud sign-in when this build has it, then a
    /// profile on this phone, then guest. Without cloud sign-in it's exactly the old hand-off:
    /// "Create your profile" (primary) and "Continue as a guest".
    private var choices: some View {
        VStack(spacing: CRSpacing.s) {
            if cloud {
                CloudSignInRow(prominent: true) { plan in onCloudSignIn(plan) }
                    .crEntrance(5)
                orDivider.crEntrance(6)
            }
            createProfileButton.crEntrance(7)
            guestButton.crEntrance(8)
            Text(WelcomeText.guestNote)
                .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .crEntrance(9)
        }
    }

    @ViewBuilder private var createProfileButton: some View {
        let button = Button(WelcomeText.createProfileButton(cloud: cloud)) { onCreateProfile() }
        if cloud {
            button.buttonStyle(CROutlineButtonStyle()).accessibilityIdentifier("onboarding.createProfile")
        } else {
            button.buttonStyle(CRPrimaryButtonStyle()).accessibilityIdentifier("onboarding.createProfile")
        }
    }

    @ViewBuilder private var guestButton: some View {
        let button = Button(WelcomeText.guest) { onGuest() }
        if cloud {
            button.buttonStyle(CRQuietButtonStyle()).accessibilityIdentifier("onboarding.guest")
        } else {
            button.buttonStyle(CROutlineButtonStyle()).accessibilityIdentifier("onboarding.guest")
        }
    }

    private var orDivider: some View {
        HStack(spacing: CRSpacing.s) {
            Rectangle().fill(CRColor.surfaceStroke).frame(height: 1)
            Text(WelcomeText.orDivider).font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            Rectangle().fill(CRColor.surfaceStroke).frame(height: 1)
        }
        .accessibilityHidden(true)   // the buttons say what each choice is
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
            .accessibilityHint(onDone == nil ? "Goes to signing in, creating your profile or continuing as a guest" : "Closes the welcome pages")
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
