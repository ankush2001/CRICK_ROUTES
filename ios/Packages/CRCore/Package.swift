// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CRCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CRContract", targets: ["CRContract"]),
        .library(name: "CRDomain", targets: ["CRDomain"]),
    ],
    targets: [
        // Codable mirror of contract/schema. No logic beyond decoding.
        .target(name: "CRContract"),
        // Pure, platform-free cricket logic: zones, handedness, job states, engine protocol, patterns.
        .target(name: "CRDomain", dependencies: ["CRContract"]),
        .testTarget(name: "CRContractTests", dependencies: ["CRContract"]),
        .testTarget(name: "CRDomainTests", dependencies: ["CRDomain", "CRContract"]),
    ],
    swiftLanguageModes: [.v6]
)
