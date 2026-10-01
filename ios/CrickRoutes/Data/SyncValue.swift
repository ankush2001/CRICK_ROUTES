import Foundation

// Cloud sync (stream M, Leo; docs/FIREBASE.md "Sync"). Firestore data as plain Swift values, so
// the sync engine, the documents it writes and the live-follow replay are unit-tested with an
// in-memory remote instead of the Firebase SDK. Only `SyncFirestoreRemote.swift` converts these
// to and from Firestore's types.

/// One value in a cloud document.
enum CloudValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case date(Date)
    /// Firestore's `serverTimestamp()`: the server fills in its own time (the rules require it
    /// for an event's `createdAt`). Reads back as `.date`.
    case serverTime
    case array([CloudValue])
    case map([String: CloudValue])

    var string: String? { if case .string(let s) = self { s } else { nil } }
    var int: Int? {
        switch self {
        case .int(let i): i
        case .double(let d) where d == d.rounded(): Int(d)
        default: nil
        }
    }
    var bool: Bool? { if case .bool(let b) = self { b } else { nil } }
    var date: Date? { if case .date(let d) = self { d } else { nil } }
    var array: [CloudValue]? { if case .array(let a) = self { a } else { nil } }
    var map: [String: CloudValue]? { if case .map(let m) = self { m } else { nil } }

    subscript(key: String) -> CloudValue? { map?[key] }
}

typealias CloudFields = [String: CloudValue]

// MARK: - JSON bridge

/// Turns the app's Codable values (match events, `MatchConfig`) into cloud values and back,
/// through JSON, so the cloud holds exactly the contract's JSON shapes.
enum CloudJSON {
    static func value<T: Encodable>(_ value: T) throws -> CloudValue {
        let data = try encoder.encode(value)
        return from(any: try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: CloudValue) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: any(value), options: [.fragmentsAllowed])
        return try decoder.decode(type, from: data)
    }

    /// A JSON object (from `JSONSerialization`) as a cloud value.
    static func from(any: Any) -> CloudValue {
        switch any {
        case is NSNull: return .null
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
            if CFNumberIsFloatType(n) {
                let d = n.doubleValue
                return d == d.rounded() && abs(d) < 9e15 ? .int(Int(d)) : .double(d)
            }
            return .int(n.intValue)
        case let s as String: return .string(s)
        case let a as [Any]: return .array(a.map(from(any:)))
        case let m as [String: Any]: return .map(m.mapValues(from(any:)))
        default: return .null
        }
    }

    /// A cloud value as a JSON object. Dates become ISO 8601 strings; `serverTime` can't be
    /// read back as JSON, so it's null.
    static func any(_ value: CloudValue) -> Any {
        switch value {
        case .null, .serverTime: NSNull()
        case .bool(let b): b
        case .int(let i): i
        case .double(let d): d
        case .string(let s): s
        case .date(let d): d.formatted(Date.ISO8601FormatStyle())
        case .array(let a): a.map(any)
        case .map(let m): m.mapValues(any)
        }
    }

    /// Stable text for a value (sorted keys), for change detection.
    static func fingerprint(_ fields: CloudFields) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: any(.map(fields)), options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
