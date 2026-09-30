import Foundation
import Testing
import CRContract
import CRDomain
import CRScoring
@testable import CrickRoutes

/// The test sandbox (`-uiTesting`, and the app hosting these tests) and the one place every
/// store's default location comes from.
@Suite("Data location and test sandbox")
struct DataLocationTests {
    @Test func normalLaunchesUseTheRealPlacesUnchanged() {
        let real = DataLocation.Place.real
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        // Compare paths: the URL only gains a trailing "/" once the folder exists.
        #expect(real.folder.standardizedFileURL.path == appSupport.appendingPathComponent("CrickRoutes").standardizedFileURL.path)
        #expect(real.defaultsSuite == nil)
        #expect(real.keychainService == "app.crickroutes.ios.auth")
    }

    @Test func aSandboxNeverSharesAPlaceWithTheRealOne() {
        let real = DataLocation.Place.real
        let a = DataLocation.Place.sandbox(launchID: "a"), b = DataLocation.Place.sandbox(launchID: "b")
        #expect(a.folder != b.folder)
        #expect(a.folder.path.hasPrefix(FileManager.default.temporaryDirectory.path))
        #expect(!a.folder.path.hasPrefix(real.folder.path))
        #expect(a.defaultsSuite != nil && a.defaultsSuite != Bundle.main.bundleIdentifier)
        #expect(a.keychainService != real.keychainService)
    }

    /// The app hosting these tests must not be using the user's data on the simulator.
    @Test func theHostAppRunsInTheSandbox() {
        #expect(DataLocation.isHostingUnitTests)
        #expect(DataLocation.isSandboxed)
        #expect(DataLocation.current.folder.path.hasPrefix(DataLocation.Place.sandboxParent.path))
        #expect(DataLocation.folder == DataLocation.current.folder)
        #expect(DataLocation.defaults !== UserDefaults.standard)
        #expect(DataLocation.keychainService != DataLocation.Place.real.keychainService)
        #expect(KeychainIdentityVault().service == DataLocation.keychainService)
        #expect(AccountStorage.appSupportBase == DataLocation.folder)
    }

    /// Every store built without a `root:` lands under `DataLocation.folder`, in the same
    /// subfolders as before.
    @Test func storeDefaultsDeriveFromTheDataLocation() throws {
        try withSandbox { sb in
            try sb.withGlobals {
                let scoring = ScoringStore()
                scoring.save(ScoringPlayer(id: "p1", name: "Asha"))
                #expect(sb.exists("Scoring/roster.json"))
                #expect(sb.exists("Scoring/Matches"))

                let sessions = LocalSessionStore()
                try sessions.save(SessionRecord(id: "ses_x", createdAt: Date(), setup: SessionSetup(), video: .sample,
                                                videoFileName: "ses_x.mov", stage: .failed))
                #expect(sb.exists("Sessions/ses_x.json"))
                #expect(sb.exists("Videos"))

                MatchAccessStore().set(.snapshot, for: "m1")
                #expect(sb.exists("Sharing/match-access.json"))

                PlayerContactStore().setPhone("+44 7700 900123", for: "p1", accountID: nil)
                #expect(sb.exists("Private/player-contacts.json"))

                MeProfileStore(accountID: nil).save(MeProfile(name: "Asha"))
                #expect(sb.exists("Me/profile.json"))

                let auth = LocalAuthService(vault: sb.vault)
                try auth.createAccount(Account(id: "acc_1", displayName: "Asha"), legacyProfileExists: false)
                #expect(sb.exists("Accounts/directory.json"))
                #expect(sb.exists("Accounts/acc_1"))
                #expect(MeProfileStore(accountID: "acc_1").accountID == "acc_1")
            }
        }
    }

    @Test func newAnalysesStartWithTheSavedBattingHand() throws {
        try withSandbox { sb in
            #expect(SessionSetup.savedDefaultBattingHand(in: sb.defaults) == .right)
            sb.defaults.set(BattingHand.left.rawValue, forKey: SessionSetup.defaultBattingHandKey)
            #expect(SessionSetup.savedDefaultBattingHand(in: sb.defaults) == .left)
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env) }
            #expect(flow.setup.battingHand == .left)
        }
    }
}

extension VideoMetadata {
    static let sample = VideoMetadata(durationSeconds: 60, width: 1920, height: 1080, fps: 60, fileSizeBytes: 1_000)
}
