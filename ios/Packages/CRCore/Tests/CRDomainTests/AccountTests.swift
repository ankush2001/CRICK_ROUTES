import Testing
import Foundation
@testable import CRDomain

@Suite("Accounts: model")
struct AccountModelTests {
    @Test func initialsAndCleanName() {
        #expect(Account(displayName: "  Sam   Carter ").displayName == "Sam Carter")
        #expect(Account(displayName: "Sam Carter").initials == "SC")
        #expect(Account(displayName: "ravi kumar singh").initials == "RK")
        #expect(Account(displayName: "Ana").initials == "A")
        #expect(Account(displayName: "").initials == "?")
    }

    @Test func contactDetailsAreOptionalAndBlankMeansNotGiven() {
        let a = Account(displayName: "Sam", email: "  ", phone: "")
        #expect(a.email == nil)
        #expect(a.phone == nil)
        let b = Account(displayName: "Sam", email: " sam@example.com ")
        #expect(b.email == "sam@example.com")
    }

    @Test func colourIsStableAndInPalette() {
        let id = AccountID("acc_0123456789abcdef")
        #expect(Account.colorIndex(for: id) == Account.colorIndex(for: id))
        for _ in 0..<50 {
            let i = Account.colorIndex(for: .generate())
            #expect((0..<Account.paletteSize).contains(i))
        }
        #expect(Account(id: id, displayName: "A").colorIndex == Account.colorIndex(for: id))
    }

    @Test func generatedIDsAreUniqueAndPrefixed() {
        let ids = (0..<100).map { _ in AccountID.generate() }
        #expect(Set(ids).count == 100)
        #expect(ids.allSatisfy { $0.rawValue.hasPrefix("acc_") && $0.rawValue.count == 20 })
    }

    @Test func accountRoundTripsAndIDEncodesAsPlainString() throws {
        let a = Account(id: "acc_1", displayName: "Sam", email: "s@x.io", createdAt: Date(timeIntervalSince1970: 1_700_000_000))
        let data = try JSONEncoder().encode(a)
        #expect(String(decoding: data, as: UTF8.self).contains(#""id":"acc_1""#))
        #expect(try JSONDecoder().decode(Account.self, from: data) == a)
    }

    @Test func sparseAccountJSONStillDecodes() throws {
        let a = try JSONDecoder().decode(Account.self, from: Data(#"{"id":"acc_9","colorIndex":42}"#.utf8))
        #expect(a.displayName == "")
        #expect(a.provider == .local)
        #expect(a.email == nil)
        #expect(a.colorIndex == Account.colorIndex(for: "acc_9"))
    }

    @Test func directoryDecodesFromEmptyObject() throws {
        let d = try JSONDecoder().decode(AccountDirectory.self, from: Data("{}".utf8))
        #expect(d == AccountDirectory())
    }
}

@Suite("Accounts: sign-in state machine")
struct AccountStateTests {
    let sam = Account(id: "acc_sam", displayName: "Sam")
    let ria = Account(id: "acc_ria", displayName: "Ria")

    @Test func firstLaunchIsSignedOutAndNeedsOnboarding() {
        let book = AccountBook()
        #expect(book.state == .signedOut)
        #expect(book.needsOnboarding)
    }

    @Test func skippingOnboardingMakesAGuest() {
        var book = AccountBook()
        book.continueAsGuest()
        #expect(book.state == .guest)
        #expect(!book.needsOnboarding)
    }

    @Test func creatingAnAccountSignsIn() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        #expect(book.state == .signedIn(sam))
        #expect(book.current == sam)
        #expect(!book.needsOnboarding)
    }

    @Test func emptyNameIsRejected() {
        var book = AccountBook()
        #expect(throws: AuthError.emptyName) { try book.createAccount(Account(displayName: "   ")) }
        #expect(book.state == .signedOut)
    }

    @Test func signOutKeepsTheAccountForLater() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        book.signOut()
        #expect(book.state == .guest)
        #expect(book.accounts == [sam])
        #expect(book.others == [sam])
        try book.switchTo(sam.id)
        #expect(book.state == .signedIn(sam))
    }

    @Test func guestModeDoesNotSignOutAnAccount() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        book.continueAsGuest()
        #expect(book.state == .signedIn(sam))
    }

    @Test func switchBetweenTwoPeopleSharingAPhone() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        try book.createAccount(ria)
        #expect(book.current == ria)
        #expect(book.others == [sam])
        try book.switchTo(sam.id)
        #expect(book.current == sam)
        #expect(book.others == [ria])
    }

    @Test func switchingToAnUnknownAccountFails() {
        var book = AccountBook()
        #expect(throws: AuthError.unknownAccount("acc_nope")) { try book.switchTo("acc_nope") }
        #expect(book.state == .signedOut)
    }

    @Test func updateKeepsIdentityFields() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        var edited = sam
        edited.displayName = "Sam Carter"
        edited.email = "sam@example.com"
        edited.createdAt = .distantFuture
        edited.provider = .apple
        try book.update(edited)
        #expect(book.current?.displayName == "Sam Carter")
        #expect(book.current?.email == "sam@example.com")
        #expect(book.current?.createdAt == sam.createdAt)
        #expect(book.current?.provider == .local)
        #expect(throws: AuthError.unknownAccount("acc_ria")) { try book.update(ria) }
    }

    @Test func deletingTheCurrentAccountLeavesAGuest() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        try book.createAccount(ria)
        try book.remove(ria.id)
        #expect(book.state == .guest)
        #expect(book.accounts == [sam])
        try book.remove(sam.id)
        #expect(book.state == .guest)
        #expect(book.accounts.isEmpty)
    }

    @Test func deletingAnotherAccountKeepsTheCurrentOne() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        try book.createAccount(ria)
        try book.remove(sam.id)
        #expect(book.state == .signedIn(ria))
    }
}

@Suite("Accounts: persistence and restore")
struct AccountRestoreTests {
    let sam = Account(id: "acc_sam", displayName: "Sam")
    let ria = Account(id: "acc_ria", displayName: "Ria")

    @Test func sessionPersistsAcrossLaunches() throws {
        var book = AccountBook()
        try book.createAccount(sam)
        try book.createAccount(ria)
        try book.switchTo(sam.id)
        let identity = try JSONDecoder().decode(AccountIdentity.self, from: JSONEncoder().encode(book.identity))
        let directory = try JSONDecoder().decode(AccountDirectory.self, from: JSONEncoder().encode(book.directory))
        let restored = AccountBook.restore(identity: identity, directory: directory)
        #expect(restored == book)
        #expect(restored.state == .signedIn(sam))
    }

    @Test func freshInstallIgnoresKeychainLeftOverFromAnOldInstall() {
        let stale = AccountIdentity(currentID: sam.id, entries: [.init(id: sam.id, provider: .local)])
        let book = AccountBook.restore(identity: stale, directory: nil)
        #expect(book.state == .signedOut)
        #expect(book.accounts.isEmpty)
    }

    @Test func profilesWithoutKeychainAreKeptButNotSignedIn() {
        let dir = AccountDirectory(accounts: [sam], onboardingCompleted: true)
        let book = AccountBook.restore(identity: nil, directory: dir)
        #expect(book.state == .guest)
        #expect(book.others == [sam])
    }

    @Test func signedInAccountWithoutAProfileFallsBackToGuest() {
        let identity = AccountIdentity(currentID: ria.id, entries: [.init(id: ria.id, provider: .local), .init(id: sam.id, provider: .local)])
        let book = AccountBook.restore(identity: identity, directory: AccountDirectory(accounts: [sam], onboardingCompleted: true))
        #expect(book.state == .guest)
        #expect(book.accounts == [sam])
    }

    @Test func currentMustAlsoBeAKeychainEntry() {
        let identity = AccountIdentity(currentID: sam.id, entries: [])
        let book = AccountBook.restore(identity: identity, directory: AccountDirectory(accounts: [sam], onboardingCompleted: true))
        #expect(book.state == .guest)
    }

    @Test func guestChoiceSurvivesRelaunch() {
        var book = AccountBook()
        book.continueAsGuest()
        let restored = AccountBook.restore(identity: book.identity, directory: book.directory)
        #expect(restored.state == .guest)
    }
}

@Suite("Accounts: Me profile migration")
struct AccountMigrationTests {
    @Test func existingProfileMovesIntoTheFirstAccount() throws {
        var book = AccountBook()
        let creation = try book.createAccount(Account(id: "acc_a", displayName: "A"), legacyProfileExists: true)
        #expect(creation.movesLegacyProfile)
        #expect(book.legacyProfileOwner == "acc_a")
    }

    @Test func itMovesOnlyOnce() throws {
        var book = AccountBook()
        try book.createAccount(Account(id: "acc_a", displayName: "A"), legacyProfileExists: true)
        // A guest profile made after that, then a second account: it starts blank.
        let second = try book.createAccount(Account(id: "acc_b", displayName: "B"), legacyProfileExists: true)
        #expect(!second.movesLegacyProfile)
        #expect(book.legacyProfileOwner == "acc_a")
    }

    @Test func nothingToMoveWithoutAProfile() throws {
        var book = AccountBook()
        let creation = try book.createAccount(Account(id: "acc_a", displayName: "A"), legacyProfileExists: false)
        #expect(!creation.movesLegacyProfile)
        #expect(book.legacyProfileOwner == nil)
        // A profile set up later as a guest still moves into the next new account.
        book.signOut()
        let next = try book.createAccount(Account(id: "acc_b", displayName: "B"), legacyProfileExists: true)
        #expect(next.movesLegacyProfile)
    }

    @Test func ruleTable() {
        #expect(AccountBook.shouldMoveLegacyProfile(legacyProfileExists: true, alreadyMovedTo: nil))
        #expect(!AccountBook.shouldMoveLegacyProfile(legacyProfileExists: false, alreadyMovedTo: nil))
        #expect(!AccountBook.shouldMoveLegacyProfile(legacyProfileExists: true, alreadyMovedTo: "acc_a"))
    }

    @Test func ownerSurvivesRelaunch() throws {
        var book = AccountBook()
        try book.createAccount(Account(id: "acc_a", displayName: "A"), legacyProfileExists: true)
        let restored = AccountBook.restore(identity: book.identity, directory: book.directory)
        #expect(restored.legacyProfileOwner == "acc_a")
    }
}

@Suite("Accounts: delete account and data")
struct AccountDeletionTests {
    let sessions: [(id: String, accountID: String?)] = [
        ("ses_1", "acc_a"), ("ses_2", "acc_b"), ("ses_3", nil), ("ses_4", "acc_a"),
    ]

    @Test func onlyAccountDeletesEverything() throws {
        var book = AccountBook()
        try book.createAccount(Account(id: "acc_a", displayName: "A"))
        let plan = AccountDeletionPlan.make(deleting: "acc_a", in: book, sessions: sessions)
        #expect(plan.deletesEverything)
        #expect(plan.sessionIDs == ["ses_1", "ses_2", "ses_3", "ses_4"])
    }

    @Test func sharedPhoneDeletesOnlyThatAccountsSessions() throws {
        var book = AccountBook()
        try book.createAccount(Account(id: "acc_a", displayName: "A"))
        try book.createAccount(Account(id: "acc_b", displayName: "B"))
        let plan = AccountDeletionPlan.make(deleting: "acc_a", in: book, sessions: sessions)
        #expect(!plan.deletesEverything)
        #expect(plan.sessionIDs == ["ses_1", "ses_4"])
    }
}
