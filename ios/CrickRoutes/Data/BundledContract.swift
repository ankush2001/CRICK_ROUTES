import Foundation
import CRContract
import CRDomain

/// Reads the shared `contract/` files that the "Bundle contract" build phase copies into the app.
nonisolated enum BundledContract {
    enum LoadError: Error { case missing(String) }

    static func data(_ relativePath: String) throws -> Data {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("Contract/\(relativePath)"),
              FileManager.default.fileExists(atPath: url.path) else {
            throw LoadError.missing(relativePath)
        }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }

    static func fixture(_ name: String) throws -> Data {
        try data("fixtures/\(name).json")
    }

    static func decode<T: Decodable>(_ type: T.Type, config name: String) throws -> T {
        try JSONDecoder().decode(T.self, from: data("config/\(name).json"))
    }
}
