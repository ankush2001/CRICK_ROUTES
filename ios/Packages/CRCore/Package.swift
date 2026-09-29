// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CRCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CRContract", targets: ["CRContract"]),
        .library(name: "CRDomain", targets: ["CRDomain"]),
        .library(name: "CREngines", targets: ["CREngines"]),
    ],
    targets: [
        // Codable mirror of contract/schema. No logic beyond decoding.
        .target(name: "CRContract"),
        // Pure, platform-free cricket logic: zones, handedness, job states, engine protocol, patterns.
        .target(name: "CRDomain", dependencies: ["CRContract"]),
        // AnalyticsEngine implementations. V1: MockAnalyticsEngine (replays contract fixtures).
        .target(name: "CREngines", dependencies: ["CRDomain", "CRContract"]),
        .testTarget(name: "CRContractTests", dependencies: ["CRContract"]),
        .testTarget(name: "CRDomainTests", dependencies: ["CRDomain", "CRContract"]),
        .testTarget(name: "CREnginesTests", dependencies: ["CREngines", "CRDomain", "CRContract"]),
    ],
    swiftLanguageModes: [.v6]
)
