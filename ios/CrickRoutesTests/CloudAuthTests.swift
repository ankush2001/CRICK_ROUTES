import Foundation
import Testing
import CRDomain
@testable import CrickRoutes

// Stream M: optional Firebase and cloud sign-in. Nothing here starts Firebase or needs
// GoogleService-Info.plist; the SDK is replaced by `FakeCloudBackend`.

@Suite("Cloud setup (optional Firebase)")
struct CloudSetupTests {
    @Test func testLaunchesAreNeverCloudConfigured() {
        // The unit-test host is a test launch, so even a Mac with the plist stays local-only.
        #expect(CloudSetup.current == .notConfigured(.testLaunch))
        #expect(CloudSetup.status(bundle: .main, isTestLaunch: true) == .notConfigured(.testLaunch))
    }

    @Test func withoutTheConfigFileTheAppIsLocalOnly() {
        // The test bundle has no GoogleService-Info.plist, like CI and fresh clones.
        #expect(CloudSetup.status(bundle: Bundle(for: FakeCloudBackend.self), isTestLaunch: false) == .notConfigured(.noConfigFile))
        withSandbox { sb in
            let auth = sb.withGlobals { CloudSetup.makeAuthService(status: .notConfigured(.noConfigFile)) }
            #expect(auth is LocalAuthService)
            #expect(!(auth is FirebaseAuthService))
            #expect(CloudSetup.makeAuthService() is LocalAuthService, "the unit-test host's own setup")
        }
    }

    @Test func aCompleteConfigFileSwitchesCloudSignInOn() throws {
        try withSandbox { sb in
            let file = sb.file("GoogleService-Info.plist")
            try Self.plist(Self.completeConfig).write(to: file)
            #expect(CloudSetup.status(configFile: file) == .configured(configFile: file))
        }
    }

    @Test func anIncompleteOrDamagedConfigFileStaysLocalOnly() throws {
        try withSandbox { sb in
            let file = sb.file("GoogleService-Info.plist")
            var config = Self.completeConfig
            config["CLIENT_ID"] = nil  // Google sign-in wasn't enabled before downloading
            try Self.plist(config).write(to: file)
            #expect(CloudSetup.status(configFile: file) == .notConfigured(.incompleteConfigFile(missing: ["CLIENT_ID"])))

            try Data("not a plist".utf8).write(to: file)
            guard case .notConfigured(.incompleteConfigFile) = CloudSetup.status(configFile: file) else {
                Issue.record("a damaged file must not switch the cloud on")
                return
            }
        }
    }

    @Test func phoneSignInIsOffByDefault() {
        // SMS may need the paid Blaze plan; it stays off until the founder says yes.
        #expect(!CloudSetup.phoneSignInApproved)
        #expect(!CloudSetup.phoneSignInEnabled)
    }

    @Test func theNotSetUpRowIsHonest() {
        let text = CloudSetup.Reason.noConfigFile.explanation
        #expect(text.contains("stay on this phone"))
        #expect(!text.localizedCaseInsensitiveContains("error"))
    }

    static let completeConfig: [String: Any] = [
        "GOOGLE_APP_ID": "1:1234567890:ios:abcdef", "API_KEY": "test-key", "PROJECT_ID": "demo-crick-routes",
        "GCM_SENDER_ID": "1234567890", "BUNDLE_ID": "app.crickroutes.ios",
        "CLIENT_ID": "1234567890-abc.apps.googleusercontent.com",
        "REVERSED_CLIENT_ID": "com.googleusercontent.apps.1234567890-abc",
    ]

    static func plist(_ dict: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
    }
}

@Suite("Cloud sign-in errors")
struct CloudAuthErrorTests {
    func auth(_ code: Int, _ message: String = "") -> NSError {
        NSError(domain: "FIRAuthErrorDomain", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }

    @Test func firebaseErrorsBecomeFriendlyMessages() {
        #expect(CloudAuthError.map(auth(17020)) == .offline)
        #expect(CloudAuthError.map(auth(17010)) == .tooManyAttempts)
        #expect(CloudAuthError.map(auth(17014)) == .needsRecentSignIn)
        #expect(CloudAuthError.map(auth(17042)) == .invalidPhoneNumber)
        #expect(CloudAuthError.map(auth(17044)) == .wrongCode)
        #expect(CloudAuthError.map(auth(17051)) == .codeExpired)
        #expect(CloudAuthError.map(auth(17052)) == .smsUnavailable)
        #expect(CloudAuthError.map(auth(17005)) == .accountDisabled)
        #expect(CloudAuthError.map(auth(17025)) == .alreadyLinkedElsewhere)
        #expect(CloudAuthError.map(auth(17006)) == .providerDisabled)
        #expect(CloudAuthError.map(auth(17028)) == .appNotAuthorized)
        #expect(CloudAuthError.map(auth(17058)) == .cancelled)
    }

    @Test func smsOnTheFreePlanSaysSoInsteadOfAGenericError() {
        #expect(CloudAuthError.map(auth(17999, "BILLING_NOT_ENABLED")) == .smsUnavailable)
    }

    @Test func googleCancelAndNetworkErrors() {
        #expect(CloudAuthError.map(NSError(domain: "com.google.GIDSignIn", code: -5)) == .cancelled)
        #expect(CloudAuthError.map(NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)) == .offline)
    }

    @Test func unknownErrorsStillReassureAndNeverShowCodes() {
        let error = CloudAuthError.map(auth(12345))
        #expect(error == .unknown("auth 12345"))
        let text = error.errorDescription ?? ""
        #expect(text.contains("Everything on this phone still works"))
        #expect(!text.contains("12345"))
        // Every message is written for people.
        for e: CloudAuthError in [.notConfigured, .cancelled, .offline, .tooManyAttempts, .needsRecentSignIn,
                                  .invalidPhoneNumber, .wrongCode, .codeExpired, .smsUnavailable, .accountDisabled,
                                  .alreadyLinkedElsewhere, .providerDisabled, .appNotAuthorized] {
            #expect(!(e.errorDescription ?? "").isEmpty)
            #expect(!(e.errorDescription ?? "").contains("FIR"))
        }
    }

    @Test func deletingTooLongAfterSignInSaysNothingWasDeleted() {
        #expect(CloudAuthError.needsRecentSignIn.errorDescription?.contains("Nothing has been deleted") == true)
    }
}

@Suite("Linking local accounts to the cloud (migration)")
struct CloudLinkPlanTests {
    let google = CloudUser(uid: "uid_1", provider: .google, displayName: "Sam Carter", email: "sam@example.com")

    @Test func theSignedInLocalAccountIsLinkedOnFirstCloudSignIn() {
        #expect(CloudLinkPlan.make(user: google, currentAccount: "acc_sam", links: []) == .linkCurrent("acc_sam"))
    }

    @Test func aGuestGetsANewAccountNamedFromTheCloudProfile() {
        #expect(CloudLinkPlan.make(user: google, currentAccount: nil, links: []) == .createAccount(displayName: "Sam Carter"))
        let noName = CloudUser(uid: "u", provider: .google, email: "ria.p@example.com")
        #expect(CloudLinkPlan.displayName(for: noName) == "ria.p")
        #expect(CloudLinkPlan.displayName(for: CloudUser(uid: "u", provider: .phone, phoneNumber: "+91")) == "Player")
    }

    @Test func signingInAgainReturnsToTheLinkedAccount() {
        let links = [CloudLink(accountID: "acc_sam", uid: "uid_1", provider: .google, label: nil, linkedAt: Date())]
        #expect(CloudLinkPlan.make(user: google, currentAccount: "acc_ria", links: links) == .signInExisting("acc_sam"))
    }

    @Test func anAccountLinkedToSomeoneElseIsNeverRelinked() {
        let links = [CloudLink(accountID: "acc_sam", uid: "uid_other", provider: .google, label: nil, linkedAt: Date())]
        #expect(CloudLinkPlan.make(user: google, currentAccount: "acc_sam", links: links) == .createAccount(displayName: "Sam Carter"))
    }
}

@Suite("Firebase auth service (with a fake cloud)")
struct FirebaseAuthServiceTests {
    let googleUser = CloudUser(uid: "uid_sam", provider: .google, displayName: "Sam Carter", email: "sam@example.com")

    func service(_ sb: TestSandbox, backend: FakeCloudBackend) -> FirebaseAuthService {
        FirebaseAuthService(local: sb.auth(), backend: backend, linkStore: CloudLinkStore(base: sb.root))
    }

    @Test func aLocalAccountKeepsItsIdAndDataWhenLinked() throws {
        try withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            let cloud = service(sb, backend: backend)
            let env = try sb.environment(auth: cloud)
            let sam = try sb.withGlobals { try AccountActions.createAccount(env: env, profile: MeProfile(name: "Sam")) }
            try env.store.save(SessionRecord(id: "ses_1", createdAt: Date(), setup: SessionSetup(), video: .sample,
                                             videoFileName: "ses_1.mov", stage: .failed, accountID: sam.id.rawValue))

            let plan = try sb.withGlobals { try AccountActions.connectCloud(env: env, cloud: cloud, user: googleUser) }
            #expect(plan == .linkCurrent(sam.id))
            #expect(cloud.currentAccount?.id == sam.id)
            #expect(cloud.accounts.count == 1)
            #expect(cloud.isCloudConnected)
            #expect(cloud.currentLink?.uid == "uid_sam")
            #expect(cloud.currentAccount?.email == "sam@example.com", "filled in, since the account had none")
            #expect(cloud.currentAccount?.displayName == "Sam", "the local name wins")
            #expect(env.store.all().map(\.id) == ["ses_1"])
            #expect(env.store.all().first?.accountID == sam.id.rawValue)
        }
    }

    @Test func aGuestSigningInGetsAnAccountThatTakesOverTheMeProfile() throws {
        try withSandbox { sb in
            let cloud = service(sb, backend: FakeCloudBackend(user: googleUser))
            let env = try sb.environment(auth: cloud)
            try sb.withGlobals {
                cloud.continueAsGuest()
                sb.profiles(accountID: nil).save(MeProfile(name: "Old Me", battingHand: .left))
                let plan = try AccountActions.connectCloud(env: env, cloud: cloud, user: googleUser)
                #expect(plan == .createAccount(displayName: "Sam Carter"))
                let account = try #require(cloud.currentAccount)
                #expect(account.displayName == "Sam Carter")
                #expect(cloud.isCloudConnected, "creating the account must not sign the new cloud user out")
                let profile = try #require(sb.profiles(accountID: account.id.rawValue).profile)
                #expect(profile.name == "Sam Carter" && profile.battingHand == .left)
                #expect(sb.profiles(accountID: nil).profile == nil)
            }
        }
    }

    @Test func linksSurviveARelaunchAndSigningInAgainFindsTheAccount() throws {
        try withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            let cloud = service(sb, backend: backend)
            let env = try sb.environment(auth: cloud)
            let sam = try sb.withGlobals { () throws -> Account in
                let sam = try AccountActions.createAccount(env: env, profile: MeProfile(name: "Sam"))
                try AccountActions.connectCloud(env: env, cloud: cloud, user: googleUser)
                _ = try AccountActions.createAccount(env: env, profile: MeProfile(name: "Ria"))
                return sam
            }
            #expect(backend.signOuts == 1, "adding Ria signed Sam's cloud session out")

            let relaunched = service(sb, backend: backend)
            #expect(relaunched.link(for: sam.id)?.uid == "uid_sam")
            let plan = try relaunched.connect(googleUser) { _ in Issue.record("no new account"); return sam }
            #expect(plan == .signInExisting(sam.id))
            #expect(relaunched.currentAccount?.id == sam.id)
        }
    }

    @Test func signOutClearsTheCloudSessionAndKeepsLocalData() throws {
        try withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            let cloud = service(sb, backend: backend)
            try cloud.local.createAccount(Account(id: "acc_sam", displayName: "Sam"), legacyProfileExists: false)
            try cloud.connect(googleUser) { _ in throw AuthError.emptyName }

            cloud.signOut()
            #expect(backend.signOuts == 1)
            #expect(cloud.cloudUser == nil && !cloud.isCloudConnected)
            #expect(cloud.state == .guest)
            #expect(cloud.accounts.map(\.id) == ["acc_sam"])
            #expect(cloud.link(for: "acc_sam") != nil, "the link stays so signing in again finds the account")
        }
    }

    @Test func switchingToSomeoneElseSignsTheCloudOut() throws {
        try withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            let cloud = service(sb, backend: backend)
            try cloud.local.createAccount(Account(id: "acc_ria", displayName: "Ria"), legacyProfileExists: false)
            try cloud.local.createAccount(Account(id: "acc_sam", displayName: "Sam"), legacyProfileExists: false)
            try cloud.connect(googleUser) { _ in throw AuthError.emptyName }

            try cloud.signIn("acc_sam")
            #expect(backend.signOuts == 0, "same person: stays connected")
            try cloud.signIn("acc_ria")
            #expect(backend.signOuts == 1)
            #expect(!cloud.isCloudConnected)
        }
    }

    @Test func deletingALinkedAccountDeletesTheCloudSideFirst() async throws {
        try await withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            let cloud = service(sb, backend: backend)
            let env = try sb.environment(auth: cloud)
            try cloud.local.createAccount(Account(id: "acc_ria", displayName: "Ria"), legacyProfileExists: false)
            try cloud.local.createAccount(Account(id: "acc_sam", displayName: "Sam"), legacyProfileExists: false)
            try cloud.connect(googleUser) { _ in throw AuthError.emptyName }

            let summary = try #require(AccountActions.cloudDeletionSummary(env: env, id: "acc_sam"))
            #expect(summary.contains("Google sign-in (sam@example.com)") && summary.contains("cloud profile"))
            #expect(AccountActions.cloudDeletionSummary(env: env, id: "acc_ria")?.contains("nothing") == true)
            #expect(AccountScreen.deletionSummary(AccountActions.deletionPlan(env: env, id: "acc_sam"), cloud: summary)
                .hasPrefix("On this phone: "))

            try await AccountActions.deleteAccountEverywhere(env: env, id: "acc_sam")
            #expect(backend.deletes == 1)
            #expect(cloud.accounts.map(\.id) == ["acc_ria"])
            #expect(cloud.links.isEmpty && cloud.cloudUser == nil)
        }
    }

    @Test func ifTheCloudRefusesNothingIsDeletedOnThePhone() async throws {
        try await withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            backend.deleteError = NSError(domain: "FIRAuthErrorDomain", code: 17014)  // requiresRecentLogin
            let cloud = service(sb, backend: backend)
            let env = try sb.environment(auth: cloud)
            try cloud.local.createAccount(Account(id: "acc_ria", displayName: "Ria"), legacyProfileExists: false)
            try cloud.local.createAccount(Account(id: "acc_sam", displayName: "Sam"), legacyProfileExists: false)
            try cloud.connect(googleUser) { _ in throw AuthError.emptyName }

            await #expect(throws: CloudAuthError.needsRecentSignIn) {
                try await AccountActions.deleteAccountEverywhere(env: env, id: "acc_sam")
            }
            #expect(cloud.accounts.count == 2)
            #expect(cloud.link(for: "acc_sam") != nil)

            // Signed out of the cloud: it asks for a sign-in first, again without deleting anything.
            cloud.signOut()
            await #expect(throws: CloudAuthError.needsRecentSignIn) {
                try await AccountActions.deleteAccountEverywhere(env: env, id: "acc_sam")
            }
            #expect(cloud.accounts.count == 2)
        }
    }

    @Test func sdkErrorsReachTheUIAsFriendlyErrors() async {
        await withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            backend.signInError = NSError(domain: "FIRAuthErrorDomain", code: 17020)
            let cloud = service(sb, backend: backend)
            await #expect(throws: CloudAuthError.offline) { _ = try await cloud.signInWithGoogle() }
        }
    }

    @Test func phoneSignInIsBlockedWhileTheFlagIsOff() async {
        await withSandbox { sb in
            let backend = FakeCloudBackend(user: googleUser)
            let cloud = service(sb, backend: backend)
            await #expect(throws: CloudAuthError.providerDisabled) { _ = try await cloud.sendPhoneCode(to: "+919800000000") }
            #expect(backend.phoneCodesSent == 0, "no SMS is ever sent")
        }
    }
}

/// Stands in for Firebase. Counts calls; errors can be injected.
final class FakeCloudBackend: CloudAuthBackend {
    let user: CloudUser
    private(set) var currentUser: CloudUser?
    var signInError: Error?
    var deleteError: Error?
    private(set) var signOuts = 0
    private(set) var deletes = 0
    private(set) var phoneCodesSent = 0

    init(user: CloudUser, signedIn: Bool = false) {
        self.user = user
        currentUser = signedIn ? user : nil
    }

    func signInWithGoogle() async throws -> CloudUser {
        if let signInError { throw signInError }
        currentUser = user
        return user
    }

    func sendPhoneCode(to phoneNumber: String) async throws -> String {
        phoneCodesSent += 1
        return "verification-1"
    }

    func verifyPhoneCode(verificationID: String, code: String) async throws -> CloudUser { user }

    func signOut() throws {
        signOuts += 1
        currentUser = nil
    }

    func deleteCurrentUser() async throws {
        if let deleteError { throw deleteError }
        deletes += 1
        currentUser = nil
    }
}
