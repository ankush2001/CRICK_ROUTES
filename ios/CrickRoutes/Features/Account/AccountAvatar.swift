import SwiftUI
import CRDomain
import CRDesign

/// An account's initials on its colour. Six mid-tone colours that keep white initials legible
/// in light and dark mode; none is the volt accent, which stays for the ball and primary actions.
struct AccountAvatar: View {
    let initials: String
    let colorIndex: Int
    var size: CGFloat = 44

    init(_ account: Account, size: CGFloat = 44) {
        initials = account.initials
        colorIndex = account.colorIndex
        self.size = size
    }

    /// The guest placeholder.
    init(guestSize size: CGFloat = 44) {
        initials = ""
        colorIndex = -1
        self.size = size
    }

    static let palette: [Color] = [
        Color(red: 0.12, green: 0.49, blue: 0.50),  // teal
        Color(red: 0.36, green: 0.35, blue: 0.80),  // indigo
        Color(red: 0.72, green: 0.38, blue: 0.10),  // amber
        Color(red: 0.70, green: 0.24, blue: 0.46),  // raspberry
        Color(red: 0.18, green: 0.46, blue: 0.72),  // blue
        Color(red: 0.50, green: 0.40, blue: 0.24),  // leather
    ]

    var body: some View {
        ZStack {
            if colorIndex < 0 {
                Circle().fill(CRColor.surface).overlay(Circle().stroke(CRColor.surfaceStroke, lineWidth: 1))
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(CRColor.textSecondary)
            } else {
                Circle().fill(Self.palette[colorIndex % Self.palette.count])
                Text(initials)
                    .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
            }
        }
        .frame(width: size, height: size)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }
}

/// The account strip at the top of the Me tab: who's signed in, or that this is a guest.
struct AccountStrip: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        NavigationLink(value: MeRoute.account) {
            HStack(spacing: CRSpacing.s) {
                if let account = env.auth.currentAccount {
                    AccountAvatar(account, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Signed in as \(account.displayName)")
                            .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        Text(env.auth.accounts.count > 1 ? "Switch account, sign out or delete" : "Account on this phone")
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                } else {
                    AccountAvatar(guestSize: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("You're using Crick Routes as a guest")
                            .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        Text(env.auth.accounts.isEmpty ? "Create an account to keep your profile separate" : "Sign in or create an account")
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(CRColor.textTertiary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .crCard(padding: CRSpacing.s)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens your account")
    }
}
