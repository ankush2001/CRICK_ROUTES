import Foundation
import CRContract

/// What the user told us before analysis. Persisted with the session on the phone.
///
/// Lives in CRDomain (not the app) so its decoding rule is tested: sessions saved by older
/// versions of the app must keep opening. Every field is read with `decodeIfPresent` and falls
/// back to a default, so adding a field never breaks JSON that was written without it.
public struct SessionSetup: Codable, Equatable, Sendable {
    public var mode: SessionMode = .nets
    public var battingHand: BattingHand = .right
    public var cameraPosition: CameraPosition = .sideOnOff
    public var onTripod = true
    public var bowlers: [Bowler] = [SessionSetup.defaultBowler]
    /// The roster player batting in this video (a `PlayerID` raw string), or `nil` when not set.
    /// Added after the first release: sessions saved before it decode as `nil`.
    public var batterID: String?

    /// - Parameter battingHand: the app passes the user's default (`defaultBattingHand(stored:)`).
    public init(mode: SessionMode = .nets, battingHand: BattingHand = .right,
                cameraPosition: CameraPosition = .sideOnOff, onTripod: Bool = true,
                bowlers: [Bowler] = [SessionSetup.defaultBowler], batterID: String? = nil) {
        self.mode = mode
        self.battingHand = battingHand
        self.cameraPosition = cameraPosition
        self.onTripod = onTripod
        self.bowlers = bowlers
        self.batterID = batterID
    }

    public static let defaultBowler = Bowler(id: "bwl_1", type: .pace, arm: .right, angle: .over)

    enum CodingKeys: String, CodingKey {
        case mode, battingHand, cameraPosition, onTripod, bowlers, batterID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decodeIfPresent(SessionMode.self, forKey: .mode) ?? .nets
        // A stored session without a hand says nothing about who batted, so don't guess.
        battingHand = try c.decodeIfPresent(BattingHand.self, forKey: .battingHand) ?? .unknown
        cameraPosition = try c.decodeIfPresent(CameraPosition.self, forKey: .cameraPosition) ?? .unknown
        onTripod = try c.decodeIfPresent(Bool.self, forKey: .onTripod) ?? false
        bowlers = try c.decodeIfPresent([Bowler].self, forKey: .bowlers) ?? []
        // An empty string would be a link to nobody; treat it as "not set".
        batterID = try c.decodeIfPresent(String.self, forKey: .batterID).flatMap { $0.isEmpty ? nil : $0 }
    }

    public func context(sessionId: String, video: VideoMetadata) -> AnalysisContext {
        AnalysisContext(
            sessionId: sessionId, mode: mode, battingHand: battingHand,
            captureProfile: VideoQualityChecker.captureProfile(for: video, onTripod: onTripod),
            cameraPosition: cameraPosition, bowlers: bowlers, video: video)
    }

    /// Settings key for the batting hand new analyses start with (set in Me › Settings). The app
    /// owns its settings and passes the stored value in; this package never reads them itself.
    public static let defaultBattingHandKey = "analysis.defaultBattingHand"

    /// The batting hand new analyses start with, from the stored setting's raw value (`nil` when
    /// nothing is stored). Right-handed until the user picks a default in Me › Settings.
    public static func defaultBattingHand(stored raw: String?) -> BattingHand {
        raw.flatMap(BattingHand.init(rawValue:))
            .flatMap { $0 == .unknown ? nil : $0 } ?? .right
    }
}
