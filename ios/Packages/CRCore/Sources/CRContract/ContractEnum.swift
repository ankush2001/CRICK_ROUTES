/// A contract enum that decodes unknown raw values as `.unknown` instead of failing.
///
/// Engines on a newer 1.x contract may emit values this app build has never seen
/// (e.g. a new shot type). Those balls must still load; the unknown value is simply
/// shown as "Other" and excluded from rules that depend on it.
public protocol ContractEnum: RawRepresentable, Codable, Hashable, Sendable, CaseIterable where RawValue == String {
    static var unknown: Self { get }
}

extension ContractEnum {
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .unknown
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Cases the contract actually defines (excludes `.unknown`).
    public static var knownCases: [Self] { allCases.filter { $0 != .unknown } }
}
