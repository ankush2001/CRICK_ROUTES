import Foundation
import CRContract

public enum LengthZone: String, Codable, Sendable, CaseIterable {
    case yorker = "YORKER"
    case full = "FULL"
    case good = "GOOD"
    case backOfLength = "BACK_OF_LENGTH"
    case short = "SHORT"
}

public enum LineZone: String, Codable, Sendable, CaseIterable {
    case downLeg = "DOWN_LEG"
    case legStump = "LEG_STUMP"
    case middle = "MIDDLE"
    case offStump = "OFF_STUMP"
    case outsideOff = "OUTSIDE_OFF"
    case wideOutsideOff = "WIDE_OUTSIDE_OFF"
}

/// Mirror of contract/schema/zone-config.schema.json. Bands are half-open `[minM, maxM)`;
/// `nil` bounds are unbounded.
public struct ZoneConfig: Codable, Sendable, Equatable {
    public struct Band<Zone: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
        public var zone: Zone
        public var minM: Double?
        public var maxM: Double?

        func contains(_ value: Double) -> Bool {
            (minM.map { value >= $0 } ?? true) && (maxM.map { value < $0 } ?? true)
        }
    }

    public var configVersion: String
    public var id: String
    public var appliesTo: [BowlerType]
    public var length: [Band<LengthZone>]
    public var line: [Band<LineZone>]

    public func lengthZone(for point: PitchPoint) -> LengthZone? {
        length.first { $0.contains(point.y) }?.zone
    }

    /// `point.x` is already batter-frame (off side positive), so no handedness input is needed.
    public func lineZone(for point: PitchPoint) -> LineZone? {
        line.first { $0.contains(point.x) }?.zone
    }
}

/// Picks the right `ZoneConfig` for each delivery based on who bowled it.
public struct ZoneClassifier: Sendable {
    public let pace: ZoneConfig
    public let spin: ZoneConfig

    public init(pace: ZoneConfig, spin: ZoneConfig) {
        self.pace = pace
        self.spin = spin
    }

    public func config(for bowlerType: BowlerType?) -> ZoneConfig {
        bowlerType == .spin ? spin : pace
    }

    public func zones(of delivery: Delivery, bowler: Bowler?) -> DeliveryZones? {
        guard let pitch = delivery.ball?.pitch else { return nil }
        let config = config(for: bowler?.type)
        guard let length = config.lengthZone(for: pitch.value),
              let line = config.lineZone(for: pitch.value) else { return nil }
        return DeliveryZones(length: length, line: line, confidence: pitch.confidence)
    }
}

public struct DeliveryZones: Sendable, Equatable {
    public var length: LengthZone
    public var line: LineZone
    /// Confidence of the underlying pitch location.
    public var confidence: Double
}
