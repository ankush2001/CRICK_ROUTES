import Foundation
import Testing
import CRContract
import CRDomain
import CRScoring
@testable import CrickRoutes

@Suite("Local accounts")
struct LocalAuthServiceTests {
    // Whole seconds: account files store dates to the second, so a reloaded account compares equal.
    let sam = Account(id: "acc_sam", displayName: "Sam Carter", createdAt: Date(timeIntervalSince1970: 1_790_000_000))
    let ria = Account(id: "acc_ria", displayName: "Ria Patel", createdAt: Date(timeIntervalSince1970: 1_790_000_100))

    @Test func aFreshPhoneIsSignedOutUntilSomeoneChooses() {
        withSandbox { sb in
            let auth = sb.auth()
            #expect(auth.state == .signedOut)
            #expect(auth.accounts.isEmpty && auth.currentAccount == nil)
            #expect(auth.isAvailable && auth.provider == .local)

            auth.continueAsGuest()
            #expect(auth.state == .guest)
            // Onboarding doesn't come back after a relaunch.
            #expect(sb.auth().state == .guest)
        }
    }

    @Test func creatingAnAccountSignsInAndSavesBothHalves() throws {
        try withSandbox { sb in
            let auth = sb.auth()
            let creation = try auth.createAccount(sam, legacyProfileExists: false)
            #expect(creation.account == sam)
            #expect(!creation.movesLegacyProfile)
            #expect(auth.state == .signedIn(sam))
            #expect(auth.currentAccount == sam)
            #expect(AccountStorage.currentAccountID == "acc_sam")
            // Identity in the Keychain, profile on disk, plus the account's own folder.
            #expect(sb.vault.identity == AccountIdentity(currentID: sam.id, entries: [.init(id: sam.id, provider: .local)]))
            #expect(sb.exists("Accounts/directory.json"))
            #expect(auth.profileDirectory(for: sam.id) == sb.file("Accounts/acc_sam"))
            #expect(sb.exists("Accounts/acc_sam"))
            #expect(auth.storageIssue == nil)

            #expect(throws: AuthError.emptyName) { try auth.createAccount(Account(displayName: "   "), legacyProfileExists: false) }
        }
    }

    @Test func accountsPersistAcrossANewServiceInstance() throws {
        try withSandbox { sb in
            let auth = sb.auth()
            try auth.createAccount(ria, legacyProfileExists: false)
            try auth.createAccount(sam, legacyProfileExists: false)
            var edited = sam
            edited.email = "sam@example.com"
            try auth.update(edited)

            let relaunched = sb.auth()
            #expect(relaunched.accounts.map(\.id) == [ria.id, sam.id])
            #expect(relaunched.currentAccount?.id == sam.id)
            #expect(relaunched.currentAccount?.email == "sam@example.com")
            #expect(AccountStorage.currentAccountID == "acc_sam")
        }
    }

    @Test func signingOutKeepsTheAccountAndTheData() throws {
        try withSandbox { sb in
            let auth = sb.auth()
            let env = try sb.environment(auth: auth)
            try auth.createAccount(sam, legacyProfileExists: false)
            try env.store.save(SessionRecord(id: "ses_1", createdAt: Date(), setup: SessionSetup(), video: .sample,
                                             videoFileName: "ses_1.mov", stage: .failed, accountID: sam.id.rawValue))
            env.scoring.save(try TestMatch.started())

            auth.signOut()
            #expect(auth.state == .guest)
            #expect(auth.accounts == [sam])
            #expect(AccountStorage.currentAccountID == nil)
            #expect(env.store.all().map(\.id) == ["ses_1"])
            #expect(env.scoring.matches.count == 1)
            #expect(sb.auth().state == .guest, "still signed out after a relaunch")
        }
    }

    @Test func switchingBetweenPeopleOnOnePhone() throws {
        try withSandbox { sb in
            let auth = sb.auth()
            try auth.createAccount(ria, legacyProfileExists: false)
            try auth.createAccount(sam, legacyProfileExists: false)
            #expect(auth.currentAccount == sam)
            try auth.signIn(ria.id)
            #expect(auth.currentAccount == ria)
            #expect(AccountStorage.currentAccountID == "acc_ria")
            #expect(sb.auth().currentAccount == ria)
            #expect(throws: AuthError.unknownAccount("acc_nobody")) { try auth.signIn("acc_nobody") }
            #expect(auth.currentAccount == ria)
        }
    }

    @Test func stateChangesAreStreamed() async throws {
        try await withSandbox { sb in
            let auth = sb.auth()
            let stream = auth.stateChanges()
            auth.continueAsGuest()
            try auth.createAccount(sam, legacyProfileExists: false)
            auth.signOut()
            var seen: [AuthState] = []
            for await state in stream {
                seen.append(state)
                if seen.count == 4 { break }
            }
            #expect(seen == [.signedOut, .guest, .signedIn(sam), .guest])
        }
    }

    /// The Keychain is kept apart from the app's files; if it refuses a write, the identity
    /// goes to a file so sign-in still works.
    @Test func aKeychainThatRefusesWritesFallsBackToAFile() throws {
        try withSandbox { sb in
            let broken = MemoryVault()
            broken.failSaves = true
            let auth = sb.auth(vault: broken)
            try auth.createAccount(sam, legacyProfileExists: false)
            #expect(auth.storageIssue == nil)
            #expect(sb.exists("Accounts/identity-fallback.json"))
            #expect(sb.auth(vault: broken).currentAccount == sam)

            // Once the Keychain works again the file is removed.
            broken.failSaves = false
            auth.signOut()
            #expect(!sb.exists("Accounts/identity-fallback.json"))
            #expect(broken.identity?.currentID == nil)
        }
    }

    /// A reinstall keeps the Keychain but not the files: stale identities are dropped.
    @Test func aKeychainEntryWithoutProfilesStartsFresh() throws {
        try withSandbox { sb in
            try sb.auth().createAccount(sam, legacyProfileExists: false)
            try FileManager.default.removeItem(at: sb.file("Accounts"))
            let reinstalled = sb.auth()
            #expect(reinstalled.state == .signedOut)
            #expect(reinstalled.accounts.isEmpty)
        }
    }

    /// Unit tests never use the real Keychain item: the vault under test has its own service.
    @Test func theKeychainVaultRoundTripsUnderATestService() throws {
        let vault = KeychainIdentityVault(service: "app.crickroutes.ios.auth.unittests.\(UUID().uuidString)")
        #expect(vault.service != DataLocation.Place.real.keychainService)
        defer { try? vault.clear() }
        #expect(try vault.load() == nil)
        let identity = AccountIdentity(currentID: "acc_1", entries: [.init(id: "acc_1", provider: .local)])
        try vault.save(identity)
        #expect(try vault.load() == identity)
        let updated = AccountIdentity(currentID: nil, entries: identity.entries)
        try vault.save(updated)
        #expect(try vault.load() == updated)
        try vault.clear()
        #expect(try vault.load() == nil)
        try vault.clear()
    }

    @Test func signInWithAppleIsPlainlyUnavailable() throws {
        let apple = AppleAuthService()
        #expect(!apple.isAvailable)
        #expect(apple.unavailableReason?.contains("paid Apple Developer account") == true)
        #expect(throws: AuthError.self) { try apple.createAccount(sam, legacyProfileExists: false) }
    }
}

// MARK: - Account actions (profiles, sessions, matches)

@Suite("Account actions")
struct AccountActionsTests {
    let draft = MeProfile(name: "Sam Carter", battingHand: .left, level: .academy, format: .oneDay, role: .allRounder)

    @Test func theExistingMeProfileMovesIntoTheFirstAccountOnlyOnce() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            try sb.withGlobals {
                // A profile made before accounts existed.
                let legacy = MeProfile(name: "Old Me", battingHand: .left, level: .club, linkedPlayerID: "p_me")
                sb.profiles(accountID: nil).save(legacy)
                #expect(AccountActions.willMoveLegacyProfile(env: env))
                let start = AccountActions.startingProfile(env: env)
                #expect(start.fromExisting && start.profile == legacy)

                var edited = start.profile
                edited.name = "  Sam   Carter "
                let sam = try AccountActions.createAccount(env: env, profile: edited)
                #expect(sam.displayName == "Sam Carter")
                #expect(env.auth.legacyProfileOwner == sam.id)
                #expect(sb.profiles(accountID: nil).profile == nil, "moved out of the guest spot")
                let moved = try #require(sb.profiles(accountID: sam.id.rawValue).profile)
                #expect(moved.name == "Sam Carter" && moved.linkedPlayerID == "p_me" && moved.battingHand == .left)

                // A later guest profile never moves again.
                sb.profiles(accountID: nil).save(MeProfile(name: "Guest again"))
                #expect(!AccountActions.willMoveLegacyProfile(env: env))
                #expect(!AccountActions.startingProfile(env: env).fromExisting)
                let ria = try AccountActions.createAccount(env: env, profile: MeProfile(name: "Ria"))
                #expect(env.auth.legacyProfileOwner == sam.id)
                #expect(sb.profiles(accountID: nil).profile?.name == "Guest again")
                #expect(sb.profiles(accountID: ria.id.rawValue).profile?.name == "Ria")
                #expect(env.auth.currentAccount?.id == ria.id)
            }
        }
    }

    @Test func withoutAnOldProfileANewAccountStartsBlank() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            try sb.withGlobals {
                #expect(!AccountActions.willMoveLegacyProfile(env: env))
                #expect(AccountActions.startingProfile(env: env).profile == MeProfile())
                let sam = try AccountActions.createAccount(env: env, profile: draft)
                #expect(env.auth.legacyProfileOwner == nil)
                #expect(sb.profiles(accountID: sam.id.rawValue).profile == draft)
                // The first profile also sets the batting hand new analyses start with.
                #expect(SessionSetup.savedDefaultBattingHand(in: sb.defaults) == .left)
            }
        }
    }

    @Test func renamingKeepsAccountAndProfileInStep() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            try sb.withGlobals {
                var sam = try AccountActions.createAccount(env: env, profile: draft)
                sam.displayName = "Samuel Carter"
                try AccountActions.update(env: env, account: sam)
                #expect(sb.profiles(accountID: sam.id.rawValue).profile?.name == "Samuel Carter")

                AccountActions.syncName(env: env, profileName: "  Sam  C ")
                #expect(env.auth.currentAccount?.displayName == "Sam C")
                AccountActions.syncName(env: env, profileName: "   ")
                #expect(env.auth.currentAccount?.displayName == "Sam C", "a blank name is ignored")
            }
        }
    }

    /// Two sessions each for Sam and Ria, one guest session, a team, players and a match.
    func populatedPhone(_ sb: TestSandbox) throws -> (AppEnvironment, sam: Account, ria: Account) {
        let env = try sb.environment()
        let (sam, ria) = try sb.withGlobals {
            (try AccountActions.createAccount(env: env, profile: MeProfile(name: "Sam")),
             try AccountActions.createAccount(env: env, profile: MeProfile(name: "Ria")))
        }
        for (id, owner) in [("ses_s1", sam.id.rawValue), ("ses_s2", sam.id.rawValue), ("ses_r1", ria.id.rawValue),
                            ("ses_r2", ria.id.rawValue), ("ses_guest", nil)] as [(String, String?)] {
            try env.store.save(SessionRecord(id: id, createdAt: Date(), setup: SessionSetup(), video: .sample,
                                             videoFileName: "\(id).mov", stage: .failed, accountID: owner))
        }
        env.scoring.save(ScoringPlayer(id: "p_1", name: "Asha"))
        env.scoring.save(ScoringTeam(id: "t_1", name: "Riverside", shortName: "RIV", colorHex: "#F97316", playerIDs: ["p_1"]))
        env.scoring.save(try TestMatch.started())
        env.contacts.setPhone("+44 7700 900123", for: "p_1", accountID: sam.id.rawValue)
        env.contacts.setPhone("+44 7700 900456", for: "h1", accountID: ria.id.rawValue)
        sb.profiles(accountID: nil).save(MeProfile(name: "Guest"))
        return (env, sam, ria)
    }

    @Test func onASharedPhoneDeletingAnAccountRemovesOnlyItsOwnSessions() throws {
        try withSandbox { sb in
            let (env, sam, ria) = try populatedPhone(sb)
            let plan = AccountActions.deletionPlan(env: env, id: sam.id)
            #expect(!plan.deletesEverything)
            #expect(Set(plan.sessionIDs) == ["ses_s1", "ses_s2"])

            let version = env.sessionsVersion
            try sb.withGlobals { try AccountActions.deleteAccountAndData(env: env, id: sam.id) }
            #expect(env.auth.accounts.map(\.id) == [ria.id])
            #expect(Set(env.store.all().map(\.id)) == ["ses_r1", "ses_r2", "ses_guest"])
            // Shared with the others on this phone: kept.
            #expect(env.scoring.teams.count == 1 && env.scoring.players.count == 1 && env.scoring.matches.count == 1)
            #expect(sb.profiles(accountID: nil).profile?.name == "Guest")
            #expect(!sb.exists("Accounts/\(sam.id.rawValue)"))
            #expect(sb.exists("Accounts/\(ria.id.rawValue)/profile.json"))
            #expect(env.sessionsVersion == version + 1)
            // Ria's numbers are hers; Sam's leave with his account.
            #expect(env.contacts.phone(for: "h1", accountID: ria.id.rawValue) == "+447700900456")
            #expect(env.contacts.entries["p_1"] == nil)
        }
    }

    @Test func asTheOnlyAccountDeletingRemovesEverythingOnThePhone() throws {
        try withSandbox { sb in
            let (env, sam, ria) = try populatedPhone(sb)
            try sb.withGlobals { try AccountActions.deleteAccountAndData(env: env, id: ria.id) }
            let plan = AccountActions.deletionPlan(env: env, id: sam.id)
            #expect(plan.deletesEverything)

            try sb.withGlobals { try AccountActions.deleteAccountAndData(env: env, id: sam.id) }
            #expect(env.auth.accounts.isEmpty)
            #expect(env.auth.state == .guest)
            #expect(env.store.all().isEmpty)
            #expect(env.scoring.players.isEmpty && env.scoring.teams.isEmpty && env.scoring.matches.isEmpty)
            #expect(sb.profiles(accountID: nil).profile == nil)
            // Phone numbers go with the players they belong to.
            #expect(env.contacts.entries.isEmpty)
            #expect(sb.contacts().entries.isEmpty)
            // Nothing comes back after a relaunch.
            #expect(sb.scoringStore().matches.isEmpty)
            #expect(sb.auth().accounts.isEmpty)
        }
    }
}

// MARK: - Me profile store

@Suite("Me profile store")
struct MeProfileStoreTests {
    @Test func guestAndAccountProfilesLiveApart() {
        withSandbox { sb in
            sb.profiles(accountID: nil).save(MeProfile(name: "Guest"))
            sb.profiles(accountID: "acc_1").save(MeProfile(name: "One"))
            #expect(sb.exists("Me/profile.json"))
            #expect(sb.exists("Accounts/acc_1/profile.json"))
            #expect(sb.profiles(accountID: nil).profile?.name == "Guest")
            #expect(sb.profiles(accountID: "acc_1").profile?.name == "One")
            #expect(sb.profiles(accountID: "acc_2").profile == nil)

            let store = sb.profiles(accountID: "acc_1")
            store.reset()
            #expect(store.profile == nil)
            #expect(!sb.exists("Accounts/acc_1/profile.json"))
            #expect(sb.profiles(accountID: nil).profile?.name == "Guest")
        }
    }

    @Test func theFirstProfileSetsTheDefaultBattingHandUnlessOneWasPicked() {
        withSandbox { sb in
            let key = SessionSetup.defaultBattingHandKey
            let store = sb.profiles(accountID: nil)
            store.save(MeProfile(name: "Lefty", battingHand: .left))
            #expect(sb.defaults.string(forKey: key) == "LEFT")
            // Later edits don't touch the setting.
            store.save(MeProfile(name: "Lefty", battingHand: .right))
            #expect(sb.defaults.string(forKey: key) == "LEFT")

            // Someone who already picked a default keeps it.
            sb.defaults.set("RIGHT", forKey: key)
            sb.profiles(accountID: "acc_2").save(MeProfile(name: "Two", battingHand: .left))
            #expect(sb.defaults.string(forKey: key) == "RIGHT")

            // An unknown hand never becomes the default.
            sb.defaults.removeObject(forKey: key)
            sb.profiles(accountID: "acc_3").save(MeProfile(name: "Three", battingHand: .unknown))
            #expect(sb.defaults.string(forKey: key) == nil)
        }
    }

    @Test func profileText() {
        let p = MeProfile(name: "  Priya Nair ", battingHand: .left, level: .academy, format: .indoor, role: .wicketKeeper)
        #expect(p.displayName == "Priya Nair")
        #expect(p.initials == "PN")
        #expect(p.summary == "Left-hand bat · Academy · Indoor · Wicketkeeper")
        #expect(MeProfile().displayName == "Me")
    }
}
