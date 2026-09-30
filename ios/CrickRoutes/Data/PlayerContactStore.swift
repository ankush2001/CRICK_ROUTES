import Foundation
import Observation
import CRScoring

/// Mobile numbers for roster players, kept **on this phone only** (docs/SOCIAL.md, Privacy).
///
/// Deliberately separate from `ScoringStore`: players are copied into every match's JSON and
/// into team QR codes, and a number must never travel with them. Numbers are shown only to the
/// account that added them, and are removed when the player is deleted.
@Observable
final class PlayerContactStore {
    struct Entry: Codable, Hashable {
        var phone: String
        /// Who added it (nil = no account / signed out).
        var addedByAccountID: String?
    }

    private(set) var entries: [String: Entry] = [:]
    private(set) var saveError: String?

    @ObservationIgnored private let url: URL

    init(root: URL? = nil) {
        let dir = root ?? DataLocation.folder.appendingPathComponent("Private", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("player-contacts.json")
        if let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) {
            entries = decoded
        }
    }

    /// The player's number, if the current account added it.
    func phone(for player: PlayerID, accountID: String?) -> String? {
        guard let e = entries[player.rawValue], e.addedByAccountID == accountID else { return nil }
        return e.phone
    }

    func setPhone(_ phone: String?, for player: PlayerID, accountID: String?) {
        let trimmed = PhoneNumber.clean(phone ?? "")
        if trimmed.isEmpty { entries.removeValue(forKey: player.rawValue) }
        else { entries[player.rawValue] = Entry(phone: trimmed, addedByAccountID: accountID) }
        persist()
    }

    /// Call when a player is deleted.
    func remove(_ player: PlayerID) {
        guard entries.removeValue(forKey: player.rawValue) != nil else { return }
        persist()
    }

    /// Removes every number `accountID` added, when that account is deleted. Only that account
    /// could see them, so otherwise they'd stay on the phone with nobody able to see or remove them.
    func removeAll(addedBy accountID: String) {
        let kept = entries.filter { $0.value.addedByAccountID != accountID }
        guard kept.count != entries.count else { return }
        entries = kept
        persist()
    }

    /// Removes every number on this phone (every player is being deleted).
    func removeAll() {
        guard !entries.isEmpty else { return }
        entries = [:]
        persist()
    }

    private func persist() {
        do {
            let data = try JSONEncoder().encode(entries)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            saveError = nil
        } catch {
            saveError = "The number couldn't be saved (\(error.localizedDescription))."
        }
    }
}

enum PhoneNumber {
    /// Keeps digits and a leading +, drops spaces, dashes and brackets.
    static func clean(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var out = t.hasPrefix("+") ? "+" : ""
        out += t.filter(\.isNumber)
        return out == "+" ? "" : out
    }

    /// Plausible enough to text: 6 to 15 digits (E.164 allows up to 15).
    static func isPlausible(_ raw: String) -> Bool {
        let digits = clean(raw).filter(\.isNumber).count
        return (6...15).contains(digits)
    }
}
