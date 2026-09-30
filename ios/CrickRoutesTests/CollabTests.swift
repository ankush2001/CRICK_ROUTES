import Foundation
import Testing
import CRContract
import CRDomain
import CRScoring
@testable import CrickRoutes

@Suite("Sharing: importing scanned codes")
struct ShareImportTests {
    /// A team shared from another phone: Riverside with Asha, Ben and Chen.
    func sharedTeam(id: TeamID = "t_river", playerPrefix: String = "their") -> TeamShare {
        let players = ["Asha", "Ben", "Chen"].map { ScoringPlayer(id: PlayerID("\(playerPrefix)_\($0.lowercased())"), name: $0) }
        return TeamShare(team: ScoringTeam(id: id, name: "Riverside", shortName: "RIV", colorHex: "#F97316", playerIDs: players.map(\.id)),
                         players: players)
    }

    @Test func aTeamImportsAsANewTeamWithItsPlayers() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let importer = ShareImporter(env: env)
            let outcome = importer.importTeam(sharedTeam(), mode: .newTeam)
            #expect(outcome == .team("t_river"))
            #expect(env.scoring.team("t_river")?.playerIDs == ["their_asha", "their_ben", "their_chen"])
            #expect(env.scoring.players.map(\.name) == ["Asha", "Ben", "Chen"])

            // Scanning the same code again as a new team: a second team, no duplicate players.
            guard case let .team(second) = importer.importTeam(sharedTeam(), mode: .newTeam) else { Issue.record("no team"); return }
            #expect(second != "t_river")
            #expect(env.scoring.teams.count == 2)
            #expect(env.scoring.players.count == 3)
            #expect(env.scoring.team(second)?.playerIDs == ["their_asha", "their_ben", "their_chen"])
            #expect(sb.scoringStore().teams.count == 2, "saved to disk")
        }
    }

    @Test func mergingMatchesPlayersByNameAndAddsTheRest() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let mine = [ScoringPlayer(id: "p_asha", name: "asha"), ScoringPlayer(id: "p_dev", name: "Dev")]
            mine.forEach(env.scoring.save)
            env.scoring.save(ScoringTeam(id: "t_mine", name: "Riverside CC", shortName: "RCC", colorHex: "#EF4444", playerIDs: mine.map(\.id)))

            let outcome = ShareImporter(env: env).importTeam(sharedTeam(), mode: .merge(into: "t_mine"))
            #expect(outcome == .team("t_mine"))
            let team = try #require(env.scoring.team("t_mine"))
            // Asha is the same person (name, ignoring case); Ben and Chen are added.
            #expect(team.playerIDs == ["p_asha", "p_dev", "their_ben", "their_chen"])
            #expect(team.name == "Riverside CC", "merging keeps the team's own name")
            #expect(env.scoring.players.count == 4)
            #expect(env.scoring.player("their_asha") == nil)
        }
    }

    /// Phone numbers stay on this phone: they are never part of a team or match code.
    @Test func phoneNumbersNeverTravelInShareCodes() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let asha = ScoringPlayer(id: "p_asha", name: "Asha", role: .batter, battingHand: .right)
            env.scoring.save(asha)
            env.scoring.save(ScoringTeam(id: "t_1", name: "Riverside", shortName: "RIV", colorHex: "#F97316", playerIDs: [asha.id]))
            env.contacts.setPhone("+44 7700 900123", for: asha.id, accountID: nil)
            #expect(env.contacts.phone(for: asha.id, accountID: nil) == "+447700900123")

            let team = try #require(env.scoring.team("t_1"))
            let share = TeamShare(team: team, players: env.scoring.players(in: team))
            let teamJSON = String(decoding: try JSONEncoder().encode(share), as: UTF8.self)
            #expect(teamJSON.contains("Asha"))
            #expect(!teamJSON.contains("7700") && !teamJSON.lowercased().contains("phone"))

            let code = try ShareCode.encode(.team(share))
            guard case let .team(decoded) = try ShareCode.decode(code) else { Issue.record("not a team"); return }
            #expect(decoded.players == [asha])

            // Matches embed the roster players too.
            var match = try TestMatch.started()
            match.players.append(asha)
            let matchJSON = String(decoding: match.storedJSON, as: UTF8.self)
            #expect(!matchJSON.contains("7700"))
            guard case let .match(snapshot) = try ShareCode.decode(try ShareCode.encode(.match(match))) else { Issue.record("not a match"); return }
            #expect(!String(decoding: snapshot.storedJSON, as: UTF8.self).contains("7700"))
        }
    }

    @Test func aSnapshotOpensViewOnly() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let match = try TestMatch.started(id: "m_shared")
            let outcome = ShareImporter(env: env).importSnapshot(match)
            #expect(outcome == .snapshot("m_shared"))
            #expect(env.scoring.match("m_shared") != nil)
            #expect(env.matchAccess.access("m_shared") == .snapshot)
            #expect(!env.canScore(match))

            // A newer snapshot of the same match replaces the view-only copy.
            var newer = match
            try newer.record(.ball(.four))
            #expect(ShareImporter(env: env).importSnapshot(newer) == .snapshot("m_shared"))
            #expect(env.scoring.state(of: env.scoring.match("m_shared")!)?.currentInnings?.runs == 4)
        }
    }

    @Test func aSnapshotCantReplaceAMatchThisPhoneIsScoring() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            var mine = try TestMatch.started(id: "m_mine")
            try mine.record(.ball(.six))
            env.scoring.save(mine)
            let stale = try TestMatch.started(id: "m_mine")
            let importer = ShareImporter(env: env)
            #expect(importer.snapshotConflict(stale)?.hasPrefix("You're scoring this match on this phone.") == true)
            #expect(importer.importSnapshot(stale) == nil)
            #expect(env.scoring.match("m_mine")?.events.count == mine.events.count)
            #expect(env.matchAccess.access("m_mine") == nil)
        }
    }

    @Test func aHandoverMakesThisAccountTheScorer() throws {
        try withSandbox { sb in
            let auth = sb.auth()
            let env = try sb.environment(auth: auth)
            try auth.createAccount(Account(id: "acc_me", displayName: "Me"), legacyProfileExists: false)
            let match = try TestMatch.started(id: "m_handed", scorers: ["acc_them"])
            #expect(!env.canScore(match))

            let outcome = ShareImporter(env: env).importHandover(match, info: HandoverInfo(fromAccountID: "acc_them"))
            #expect(outcome == .scoring("m_handed"))
            let saved = try #require(env.scoring.match("m_handed"))
            #expect(saved.config.scorerAccountIDs == ["acc_me"])
            #expect(saved.config.ownerAccountID == "acc_them", "the owner stays the owner")
            #expect(env.matchAccess.access("m_handed") == .receivedHandover)
            #expect(env.canScore(saved))
        }
    }

    @Test func aGuestReceivingAHandoverKeepsTheMatchRoles() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let match = try TestMatch.started(id: "m_handed", scorers: ["acc_them"])
            _ = ShareImporter(env: env).importHandover(match, info: HandoverInfo(fromAccountID: "acc_them"))
            #expect(env.scoring.match("m_handed")?.config.scorerAccountIDs == ["acc_them"])
            #expect(env.canScore(env.scoring.match("m_handed")!), "a guest isn't restricted")
        }
    }

    @Test func unreadableCodesGetPlainMessages() {
        #expect(ShareImporter.describe(ShareCodeError.notACrickRoutesCode).hasPrefix("That isn't a Crick Routes code."))
        #expect(ShareImporter.describe(ShareCodeError.checksumMismatch).hasPrefix("The code didn't read cleanly."))
        #expect(ShareImporter.describe(ShareCodeError.unsupportedVersion(9)).contains("newer Crick Routes"))
        #expect(ShareImporter.describe(ShareCodeError.tooLarge(length: 5_000, limit: 2_953)).contains("5000 characters"))
        #expect(ShareImporter.describe(CocoaError(.fileNoSuchFile)) == "The code is damaged or incomplete. Ask for a new one.")
    }
}

@Suite("Player phone numbers (this phone only)")
struct PlayerContactStoreTests {
    @Test func numbersAreCleanedAndShownOnlyToWhoeverAddedThem() {
        withSandbox { sb in
            let contacts = sb.contacts()
            contacts.setPhone(" +44 (7700) 900-123 ", for: "p_1", accountID: "acc_a")
            #expect(contacts.phone(for: "p_1", accountID: "acc_a") == "+447700900123")
            #expect(contacts.phone(for: "p_1", accountID: "acc_b") == nil)
            #expect(contacts.phone(for: "p_1", accountID: nil) == nil)

            contacts.setPhone("0161 496 0000", for: "p_2", accountID: nil)
            #expect(contacts.phone(for: "p_2", accountID: nil) == "01614960000")
            #expect(contacts.saveError == nil)
        }
    }

    @Test func numbersPersistLocallyAndGoWithThePlayer() {
        withSandbox { sb in
            let contacts = sb.contacts()
            contacts.setPhone("+447700900123", for: "p_1", accountID: nil)
            contacts.setPhone("+447700900456", for: "p_2", accountID: nil)
            #expect(sb.exists("Private/player-contacts.json"))
            #expect(sb.contacts().phone(for: "p_1", accountID: nil) == "+447700900123")

            contacts.remove("p_1")
            #expect(contacts.phone(for: "p_1", accountID: nil) == nil)
            #expect(sb.contacts().entries.keys.sorted() == ["p_2"])
            // Clearing the field removes the number too.
            contacts.setPhone("  ", for: "p_2", accountID: nil)
            #expect(sb.contacts().entries.isEmpty)
        }
    }

    @Test func anAccountsNumbersCanBeRemovedTogether() {
        withSandbox { sb in
            let contacts = sb.contacts()
            contacts.setPhone("+447700900001", for: "p_1", accountID: "acc_a")
            contacts.setPhone("+447700900002", for: "p_2", accountID: "acc_b")
            contacts.setPhone("+447700900003", for: "p_3", accountID: nil)
            contacts.removeAll(addedBy: "acc_a")
            #expect(sb.contacts().entries.keys.sorted() == ["p_2", "p_3"])
            contacts.removeAll()
            #expect(sb.contacts().entries.isEmpty)
        }
    }

    @Test(arguments: [
        ("+44 7700 900123", "+447700900123", true),
        ("(0161) 496-0000", "01614960000", true),
        ("+", "", false),
        ("12345", "12345", false),
        ("1234567890123456", "1234567890123456", false),
        ("call me", "", false),
    ])
    func phoneNumberCleaning(raw: String, clean: String, plausible: Bool) {
        #expect(PhoneNumber.clean(raw) == clean)
        #expect(PhoneNumber.isPlausible(raw) == plausible)
    }

    @Test func invitesNameThePlayerAndTheTeam() {
        let text = InviteText.message(to: "Asha Rao", team: "Riverside")
        #expect(text.hasPrefix("Hi Asha, I've added you to Riverside on Crick Routes"))
        #expect(text.hasSuffix(InviteText.appLink))
        #expect(!InviteText.message(to: "Ben", team: nil).contains(" to "))
    }
}

@Suite("Where did it go? prompt")
struct ShotPromptTests {
    @Test func askingFollowsTheSetting() {
        #expect(ShotPromptMode.always.asks(runs: 1, boundary: false))
        #expect(!ShotPromptMode.always.asks(runs: 0, boundary: false), "dots are never asked")
        #expect(ShotPromptMode.boundaries.asks(runs: 4, boundary: true))
        #expect(!ShotPromptMode.boundaries.asks(runs: 4, boundary: false), "four run, not a boundary")
        #expect(!ShotPromptMode.never.asks(runs: 6, boundary: true))
    }

    @Test func aTapOnTheFieldBecomesABatterFramePlacement() {
        let g = FieldGeometry(size: CGSize(width: 300, height: 326))
        // Straight up the ground from the batter, at the rope.
        let straight = g.placement(at: CGPoint(x: g.origin.x, y: 4), hand: .right)
        #expect(straight.region == .straight)
        #expect(straight.distance == .boundary)
        // The same tap is off side for a right-hander, leg side for a left-hander.
        let tap = CGPoint(x: g.origin.x + 40, y: g.origin.y - 7)
        #expect(g.placement(at: tap, hand: .right).isOffSide)
        #expect(!g.placement(at: tap, hand: .left).isOffSide)
        #expect(g.placement(at: tap, hand: .right).distance == .inner)
    }
}
