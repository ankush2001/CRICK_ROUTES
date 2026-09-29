import Foundation
import Observation
import CRContract
import CRDomain
import CRScoring

/// Who the user is. Stored only on this phone.
struct MeProfile: Codable, Equatable {
    enum Level: String, Codable, CaseIterable, Identifiable {
        case club, academy, school, other
        var id: String { rawValue }
        var title: String {
            switch self {
            case .club: "Club"
            case .academy: "Academy"
            case .school: "School"
            case .other: "Other"
            }
        }
    }

    enum Format: String, Codable, CaseIterable, Identifiable {
        case t20, oneDay, multiDay, indoor, any
        var id: String { rawValue }
        var title: String {
            switch self {
            case .t20: "T20"
            case .oneDay: "One-day"
            case .multiDay: "Multi-day"
            case .indoor: "Indoor"
            case .any: "Any format"
            }
        }
    }

    var name: String = ""
    var battingHand: BattingHand = .right
    var level: Level = .club
    var format: Format = .t20
    var role: PlayerRole = .batter
    /// The roster player who is "me", so match stats appear on the Me tab.
    var linkedPlayerID: PlayerID?

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Me" : trimmed
    }

    var initials: String {
        let parts = displayName.split(separator: " ").prefix(2)
        return parts.compactMap(\.first).map(String.init).joined().uppercased()
    }

    var summary: String {
        [battingHand.handTitle, level.title, format.title, role.title].joined(separator: " · ")
    }
}

extension BattingHand {
    var handTitle: String {
        switch self {
        case .left: "Left-hand bat"
        case .right: "Right-hand bat"
        case .unknown: "Batting hand not set"
        }
    }
}

/// Reads and writes the profile as a small JSON file in Application Support.
@Observable
final class MeProfileStore {
    private(set) var profile: MeProfile?
    @ObservationIgnored private let url: URL

    init(root: URL? = nil) {
        let fm = FileManager.default
        let base = root ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("CrickRoutes")
        let dir = base.appendingPathComponent("Me", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("profile.json")
        profile = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(MeProfile.self, from: $0) }
    }

    func save(_ profile: MeProfile) {
        let isFirst = self.profile == nil
        self.profile = profile
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(profile).write(to: url, options: .atomic)
        // The first profile also sets the batting hand new analyses start with, unless one was picked already.
        if isFirst, UserDefaults.standard.string(forKey: SessionSetup.defaultBattingHandKey) == nil, profile.battingHand != .unknown {
            UserDefaults.standard.set(profile.battingHand.rawValue, forKey: SessionSetup.defaultBattingHandKey)
        }
    }

    func reset() {
        profile = nil
        try? FileManager.default.removeItem(at: url)
    }
}
