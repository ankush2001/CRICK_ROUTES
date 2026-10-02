import Foundation
import CRDomain

/// Account operations that touch more than the auth service: profiles, sessions and matches.
enum AccountActions {
    /// The profile a new account starts with. When the existing Me profile is about to move into
    /// this account (the first account after the update), it's the starting point, so nothing
    /// the user already entered is lost; otherwise it's blank.
    static func startingProfile(env: AppEnvironment) -> (profile: MeProfile, fromExisting: Bool) {
        if willMoveLegacyProfile(env: env), let existing = MeProfileStore(accountID: nil).profile {
            return (existing, true)
        }
        return (MeProfile(), false)
    }

    static func willMoveLegacyProfile(env: AppEnvironment) -> Bool {
        AccountBook.shouldMoveLegacyProfile(legacyProfileExists: MeProfileStore(accountID: nil).profile != nil,
                                            alreadyMovedTo: env.auth.legacyProfileOwner)
    }

    /// Creates an account from the onboarding profile, signs into it and saves the profile under
    /// it. The first time, the existing Me profile moves in (it's removed from the guest spot).
    @discardableResult
    static func createAccount(env: AppEnvironment, profile draft: MeProfile) throws -> Account {
        let legacy = MeProfileStore(accountID: nil)
        let account = Account(displayName: draft.name)
        let creation = try env.auth.createAccount(account, legacyProfileExists: legacy.profile != nil)
        var profile = draft
        profile.name = creation.account.displayName
        MeProfileStore(accountID: creation.account.id.rawValue).save(profile)
        if creation.movesLegacyProfile { legacy.reset() }
        return creation.account
    }

    /// Keeps the account's display name and its Me profile name the same.
    static func syncName(env: AppEnvironment, profileName: String) {
        guard var account = env.auth.currentAccount else { return }
        let name = Account.cleanName(profileName)
        guard !name.isEmpty, name != account.displayName else { return }
        account.displayName = name
        try? env.auth.update(account)
    }

    /// Saves edited account details, and the new name into the account's Me profile too.
    static func update(env: AppEnvironment, account: Account) throws {
        try env.auth.update(account)
        let store = MeProfileStore(accountID: account.id.rawValue)
        if var profile = store.profile, profile.name != account.displayName {
            profile.name = account.displayName
            store.save(profile)
        }
    }

    static func deletionPlan(env: AppEnvironment, id: AccountID) -> AccountDeletionPlan {
        let book = AccountBook(accounts: env.auth.accounts, currentID: env.auth.currentAccount?.id, onboardingCompleted: true)
        return AccountDeletionPlan.make(deleting: id, in: book,
                                        sessions: env.store.all().map { (id: $0.id, accountID: $0.accountID) })
    }

    /// "Delete account and data". With nobody else on this phone that's everything: sessions,
    /// videos, teams, players (and their phone numbers), matches and profiles. Otherwise this
    /// account's sessions and the phone numbers it added go, because teams and matches are shared
    /// with the others (and only the account that added a number can see it).
    static func deleteAccountAndData(env: AppEnvironment, id: AccountID) throws {
        let plan = deletionPlan(env: env, id: id)
        if plan.deletesEverything {
            env.store.deleteAll()
            for match in env.scoring.matches.map(\.id) { env.scoring.deleteMatch(match) }
            for team in env.scoring.teams.map(\.id) { env.scoring.deleteTeam(team) }
            for player in env.scoring.players.map(\.id) { env.scoring.deletePlayer(player) }
            env.scoring.deleteAllBackups()
            env.contacts.removeAll()
            DismissalLinkStore.shared.removeAll()
            MeProfileStore(accountID: nil).reset()
        } else {
            plan.sessionIDs.forEach(env.store.delete)
            env.contacts.removeAll(addedBy: id.rawValue)
        }
        try env.auth.deleteAccount(id)
        env.sessionsDidChange()
    }

    // MARK: Cloud sign-in (stream M)

    /// Links a cloud sign-in to the accounts on this phone (see `CloudLinkPlan`): the signed-in
    /// local account keeps everything and gets linked; a guest gets a new account, which takes
    /// over the existing Me profile the first time, like any first account.
    @discardableResult
    static func connectCloud(env: AppEnvironment, cloud: FirebaseAuthService, user: CloudUser) throws -> CloudLinkPlan {
        try cloud.connect(user) { name in
            var profile = startingProfile(env: env).profile
            profile.name = name
            return try createAccount(env: env, profile: profile)
        }
    }

    /// What "Delete account and data" removes in the cloud, in words for the confirmation.
    /// `nil` when cloud sign-in is off in this build.
    static func cloudDeletionSummary(env: AppEnvironment, id: AccountID) -> String? {
        guard let cloud = env.auth as? FirebaseAuthService else { return nil }
        guard let link = cloud.link(for: id) else {
            return "In the cloud: nothing. This account isn't signed in with Google."
        }
        let who = link.label.map { " (\($0))" } ?? ""
        return "In the cloud: your \(link.provider.label) sign-in\(who), your Crick Routes cloud profile, and the teams, players and matches you synced (live links stop working). Ball-by-ball records can't be erased from the app: they become unreadable, and are erased by an admin clean-up."
    }

    /// "Delete account and data" everywhere: the cloud side first (so a failure there, like
    /// Firebase asking for a fresh sign-in, leaves everything as it was), then this phone.
    static func deleteAccountEverywhere(env: AppEnvironment, id: AccountID) async throws {
        if let cloud = env.auth as? FirebaseAuthService {
            // Sync pauses meanwhile, so nothing is uploaded again behind the deletion.
            try await env.sync.whileDeletingAccount { try await cloud.deleteCloudAccount(for: id) }
        }
        try deleteAccountAndData(env: env, id: id)
    }
}
