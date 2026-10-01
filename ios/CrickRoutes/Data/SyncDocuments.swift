import Foundation
import CRContract
import CRDomain
import CRScoring

// The cloud documents sync writes, and the match rebuilt from them. Pure, so every field that
// leaves the phone is unit-tested. The shapes match firebase/firestore.rules and
// firebase/README.md "Data model"; the privacy rules are decisions #7 and #9.

// MARK: - Names and juniors

/// What a follow link may show for a player (decisions #7, #9).
struct SyncPrivacy {
    /// Whether a player is a junior. The app doesn't record ages yet (junior-safe mode is
    /// Cycle 2, decision #9), so by default **everyone is treated as a junior**: shown by
    /// initials only, in every document a follow link can read.
    var isJunior: (PlayerID) -> Bool = { _ in true }
    /// An adult who agreed to show their full name. Off by default, and nothing in the app
    /// turns it on yet.
    var nameConsent: (PlayerID) -> Bool = { _ in false }

    static let `default` = SyncPrivacy()
}

enum SyncNames {
    /// Up to three capital letters, e.g. "Rohit Sharma" → "RS", "Ana-María López" → "AML".
    /// Always matches the rules' `^[A-Z][A-Z. ]{0,5}$`: names in other scripts are transliterated
    /// to Latin letters first, and a name with no letters at all becomes "X".
    static func initials(_ name: String) -> String {
        let latin = name.applyingTransform(.toLatin, reverse: false)?.applyingTransform(.stripDiacritics, reverse: false) ?? name
        let words = latin.split { !$0.isLetter && $0 != "'" }
        let letters = words.compactMap { word in word.first { $0.isASCII && $0.isLetter } }
        let out = String(letters.prefix(3)).uppercased()
        return out.isEmpty ? "X" : out
    }

    /// The name a follow link shows: initials for juniors, always; an adult's full name only
    /// with their consent.
    static func publicName(_ player: ScoringPlayer, privacy: SyncPrivacy) -> String {
        let name = Account.cleanName(player.name)
        if !privacy.isJunior(player.id), privacy.nameConsent(player.id), !name.isEmpty {
            return String(name.prefix(60))
        }
        return initials(name)
    }

    static func clipped(_ text: String, max: Int, fallback: String) -> String {
        let clean = Account.cleanName(text)
        return clean.isEmpty ? fallback : String(clean.prefix(max))
    }
}

// MARK: - Ids

enum SyncIDs {
    /// A new cloud match id: 20 random letters and digits (like Firestore's own ids). A live
    /// link is unlisted, so the id must be unguessable; the phone's own match ids aren't
    /// (`m_<time>_<4 hex>`), so a match gets its own cloud id the first time it syncs.
    static func newMatchID() -> String {
        var rng = SystemRandomNumberGenerator()
        return String((0..<20).map { _ in alphabet.randomElement(using: &rng)! })
    }

    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")

    /// Whether `text` looks like a cloud match id (what a follow link carries).
    static func isMatchID(_ text: String) -> Bool {
        (12...40).contains(text.count) && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    /// Teams and players are owner-only, so their ids only need to be unique: the owner's uid
    /// plus the phone's id. Retries write the same document.
    static func rosterDocID(uid: String, localID: String) -> String {
        "\(uid)_\(localID.replacingOccurrences(of: "/", with: "-"))"
    }

    /// Accounts in matches pulled from the cloud that aren't on this phone.
    static let cloudAccountPrefix = "cloud:"
}

/// Local account ids (`acc_…`) ↔ Firebase uids. Firestore holds uids (`ownerAccountID`,
/// `scorerAccountIDs`); the phone's matches hold local ids. Only accounts linked on this phone
/// map both ways; anyone else is kept as `cloud:<uid>` on the phone.
struct SyncAccountMap: Equatable {
    /// Local account id → uid, from this phone's cloud links.
    var links: [String: String]

    init(links: [String: String]) { self.links = links }
    init(_ links: [CloudLink]) { self.links = Dictionary(links.map { ($0.accountID.rawValue, $0.uid) }, uniquingKeysWith: { a, _ in a }) }

    /// The uid for a local id, if known. Local accounts that never linked have none.
    func uid(forLocal id: String) -> String? {
        if id.hasPrefix(SyncIDs.cloudAccountPrefix) { return String(id.dropFirst(SyncIDs.cloudAccountPrefix.count)) }
        return links[id]
    }

    func local(forUID uid: String) -> String {
        links.first { $0.value == uid }?.key ?? SyncIDs.cloudAccountPrefix + uid
    }
}

// MARK: - Documents

enum SyncDocuments {
    static let schemaVersion = 1

    /// `users/{uid}`: the profile, with no contact details (the phone number goes in
    /// `private/contact`).
    static func user(_ account: Account) -> CloudFields {
        ["displayName": .string(SyncNames.clipped(account.displayName, max: 60, fallback: "Player")),
         "initials": .string(SyncNames.initials(account.displayName)),
         "localAccountID": .string(account.id.rawValue),
         "createdAt": .date(account.createdAt),
         "updatedAt": .serverTime]
    }

    /// `users/{uid}/private/contact`: the only document a phone number goes in (owner only).
    static func contact(_ account: Account) -> CloudFields? {
        account.phone.map { ["phone": .string($0), "updatedAt": .serverTime] }
    }

    /// `teams/{uid_teamID}`: owner only. Player ids, never names or numbers.
    static func team(_ team: ScoringTeam, uid: String) -> CloudFields {
        ["ownerAccountID": .string(uid), "memberAccountIDs": .array([]),
         "name": .string(SyncNames.clipped(team.name, max: 80, fallback: "Team")),
         "shortName": .string(String(team.shortName.prefix(8))), "colorHex": .string(team.colorHex),
         "playerIDs": .array(team.playerIDs.map { .string($0.rawValue) }),
         "localID": .string(team.id.rawValue), "updatedAt": .serverTime]
    }

    /// `players/{uid_playerID}`: owner only, so the full name is allowed; phone numbers never
    /// leave the phone (`PlayerContactStore`).
    static func player(_ player: ScoringPlayer, uid: String, privacy: SyncPrivacy) -> CloudFields {
        var fields: CloudFields = [
            "ownerAccountID": .string(uid),
            "displayName": .string(SyncNames.clipped(player.name, max: 60, fallback: "Player")),
            "initials": .string(SyncNames.initials(player.name)),
            "isJunior": .bool(privacy.isJunior(player.id)),
            "localID": .string(player.id.rawValue), "updatedAt": .serverTime]
        if let role = player.role { fields["role"] = .string(role.rawValue) }
        if let hand = player.battingHand { fields["battingHand"] = (try? CloudJSON.value(hand)) ?? .null }
        if let style = player.bowlingStyle { fields["bowlingStyle"] = .string(style.rawValue) }
        return fields
    }

    /// `matches/{id}` details the owner writes. Readable through a follow link, so: team names
    /// and player *ids* only (names are in `lineup`), and uids instead of the phone's account ids.
    static func matchDetails(_ match: Match, state: MatchState?, ownerUID: String, accounts: SyncAccountMap) throws -> CloudFields {
        var config = match.config
        var seen = Set<String>()
        let scorers = (config.scorerAccountIDs ?? []).compactMap(accounts.uid(forLocal:)).filter { seen.insert($0).inserted }
        config.ownerAccountID = nil
        config.scorerAccountIDs = nil
        let teams = match.currentTeams
        return [
            "ownerAccountID": .string(ownerUID),
            "scorerAccountIDs": .array(scorers.prefix(20).map { .string($0) }),
            "title": .string(String(match.title.prefix(120))),
            "status": .string(status(state)),
            "config": try CloudJSON.value(config),
            "teamNames": .map(Dictionary(teams.map { ($0.id.rawValue, .string($0.name)) }, uniquingKeysWith: { a, _ in a })),
            "teams": .array(teams.map { team in
                .map(["id": .string(team.id.rawValue), "name": .string(team.name), "shortName": .string(team.shortName),
                      "colorHex": .string(team.colorHex), "playerIDs": .array(team.playerIDs.map { .string($0.rawValue) })])
            }),
            "schemaVersion": .int(schemaVersion),
            "updatedAt": .serverTime,
        ]
    }

    /// A new match: the details plus `lastSeq` 0 and no follow link (the rules' create).
    static func newMatch(_ details: CloudFields) -> CloudFields {
        var fields = details
        fields["lastSeq"] = .int(0)
        fields["createdAt"] = .serverTime
        return fields
    }

    static func status(_ state: MatchState?) -> String {
        guard let state else { return "live" }
        if state.result != nil { return "finished" }
        return state.innings.isEmpty ? "setup" : "live"
    }

    /// `matches/{id}/lineup/{playerID}` for every player in the match.
    static func lineup(_ match: Match, privacy: SyncPrivacy) -> [String: CloudFields] {
        let teams = match.currentTeams
        var out: [String: CloudFields] = [:]
        for player in match.players {
            var fields: CloudFields = [
                "publicName": .string(SyncNames.publicName(player, privacy: privacy)),
                "isJunior": .bool(privacy.isJunior(player.id)),
                "nameConsent": .bool(!privacy.isJunior(player.id) && privacy.nameConsent(player.id)),
            ]
            if let team = teams.first(where: { $0.playerIDs.contains(player.id) }) { fields["teamID"] = .string(team.id.rawValue) }
            out[player.id.rawValue] = fields
        }
        return out
    }

    /// Fingerprint of a document without its timestamps (they change on every write).
    static func fingerprint(_ fields: CloudFields) -> String {
        CloudJSON.fingerprint(fields.filter { $0.key != "updatedAt" && $0.key != "createdAt" })
    }
}

// MARK: - Live summary

/// `matches/{id}.summary`: the score the web follow page shows, worked out by `CRScoring` on
/// the scorer's phone and written with every event, so the page needs no copy of the scoring
/// rules (and can never disagree with the app). Player *ids* only; the page takes names from
/// `lineup`, where juniors are initials.
enum SyncSummary {
    static let version = 1

    static func fields(_ match: Match, seq: Int) -> CloudValue {
        guard let state = try? match.state() else {
            return .map(["v": .int(version), "seq": .int(seq), "status": .string("unreadable")])
        }
        func id(_ p: PlayerID?) -> CloudValue { p.map { .string($0.rawValue) } ?? .null }
        let innings: [CloudValue] = state.innings.map { inn in
            .map([
                "batting": .string(inn.battingTeam.rawValue), "bowling": .string(inn.bowlingTeam.rawValue),
                "runs": .int(inn.runs), "wickets": .int(inn.wickets), "balls": .int(inn.legalBalls),
                "overs": .string(inn.oversText), "target": inn.target.map { .int($0) } ?? .null,
                "complete": .bool(inn.isComplete),
                "extras": .map(["wd": .int(inn.extras.wides), "nb": .int(inn.extras.noBalls),
                                "b": .int(inn.extras.byes), "lb": .int(inn.extras.legByes)]),
                "batters": .array(inn.batting.map { line in
                    .map(["p": .string(line.player.rawValue), "r": .int(line.runs), "b": .int(line.balls),
                          "f4": .int(line.fours), "s6": .int(line.sixes), "rh": .bool(line.retiredHurt),
                          "out": line.dismissal.map { w in
                              .map(["k": .string(w.kind.rawValue), "f": id(w.fielder), "by": id(line.dismissedBy)])
                          } ?? .null])
                }),
                "bowlers": .array(inn.bowling.map { line in
                    .map(["p": .string(line.player.rawValue), "o": .string(line.oversText), "m": .int(line.maidens),
                          "r": .int(line.runsConceded), "w": .int(line.wickets)])
                }),
            ])
        }
        return .map([
            "v": .int(version), "seq": .int(seq), "status": .string(SyncDocuments.status(state)),
            "result": state.result.map { .string($0.text(teams: match.currentTeams)) } ?? .null,
            "oversPerInnings": .int(match.config.oversPerInnings), "ballsPerOver": .int(match.config.ballsPerOver),
            "innings": .array(innings),
            "striker": id(state.striker), "nonStriker": id(state.nonStriker), "bowler": id(state.bowler),
            "thisOver": .array((state.thisOver?.balls ?? []).map { .string(MatchText.chip($0)) }),
        ])
    }
}

// MARK: - Rebuilding a match from the cloud

enum SyncRebuild {
    /// The match a cloud copy describes: its details, line-up and event log. `names` (the
    /// owner's own players) replace the line-up's public names when known; `accounts` maps
    /// uids back to this phone's account ids. Throws if the events don't replay.
    static func match(doc: CloudFields, lineup: [String: CloudFields], events: [MatchEvent],
                      names: [String: String] = [:], accounts: SyncAccountMap? = nil) throws -> Match {
        guard let configValue = doc["config"] else { throw SyncDocumentError.unreadable("config") }
        var config = try CloudJSON.decode(MatchConfig.self, from: configValue)
        if let accounts {
            config.ownerAccountID = doc["ownerAccountID"]?.string.map(accounts.local(forUID:))
            let scorers = (doc["scorerAccountIDs"]?.array ?? []).compactMap(\.string).map(accounts.local(forUID:))
            config.scorerAccountIDs = scorers.isEmpty ? nil : scorers
        }
        let teams: [ScoringTeam] = (doc["teams"]?.array ?? []).compactMap { value in
            guard let id = value["id"]?.string else { return nil }
            return ScoringTeam(id: TeamID(id), name: value["name"]?.string ?? id, shortName: value["shortName"]?.string ?? "",
                               colorHex: value["colorHex"]?.string ?? "#888888",
                               playerIDs: (value["playerIDs"]?.array ?? []).compactMap(\.string).map { PlayerID($0) })
        }
        var ids: [PlayerID] = teams.flatMap(\.playerIDs)
        for key in lineup.keys.sorted() where !ids.contains(PlayerID(key)) { ids.append(PlayerID(key)) }
        let players = ids.map { id in
            ScoringPlayer(id: id, name: names[id.rawValue] ?? lineup[id.rawValue]?["publicName"]?.string ?? id.rawValue)
        }
        return try Match(config: config, teams: teams, players: players, recording: events)
    }
}
