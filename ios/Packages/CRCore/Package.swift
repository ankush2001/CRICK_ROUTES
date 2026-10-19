// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CRCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CRContract", targets: ["CRContract"]),
        .library(name: "CRDomain", targets: ["CRDomain"]),
        .library(name: "CREngines", targets: ["CREngines"]),
        .library(name: "CRScoring", targets: ["CRScoring"]),
        .library(name: "CRPoseVision", targets: ["CRPoseVision"]),
        .library(name: "CRBallVision", targets: ["CRBallVision"]),
        .library(name: "CRCamera", targets: ["CRCamera"]),
    ],
    targets: [
        // Codable mirror of contract/schema. No logic beyond decoding.
        .target(name: "CRContract"),
        // Pure, platform-free cricket logic: zones, handedness, job states, engine protocol, patterns.
        .target(name: "CRDomain", dependencies: ["CRContract"]),
        // AnalyticsEngine implementations. V1: MockAnalyticsEngine (replays contract fixtures).
        .target(name: "CREngines", dependencies: ["CRDomain", "CRContract"]),
        // Event-sourced match scoring, scorecards and career stats (docs/SCORING.md).
        .target(name: "CRScoring", dependencies: ["CRContract"]),
        // Stream N: Apple Vision body pose + AVFoundation frame reading behind CREngines' `PoseSource`.
        // The only Apple-framework target here; its code is `#if canImport(Vision)`, so the rest stays portable.
        .target(name: "CRPoseVision", dependencies: ["CREngines"]),
        // Ball tracking: AVFoundation frame reading behind CREngines' `BallFrameSource` (Apple-only, `#if canImport`).
        .target(name: "CRBallVision", dependencies: ["CREngines"]),
        // `make eval` (docs/ML.md §5): the on-device engine over labelled clips, on the Mac only. Not linked by the app.
        .executableTarget(name: "cr-eval", dependencies: ["CRPoseVision", "CRBallVision", "CREngines", "CRDomain", "CRContract"],
                          path: "Sources/CREval"),
        // `cr-pose-ab` (analysis rescue, step A): full-frame vs striker-crop pose on one local video, on the Mac only.
        .executableTarget(name: "cr-pose-ab", dependencies: ["CRPoseVision", "CREngines", "CRDomain", "CRContract"],
                          path: "Sources/CRPoseAB"),
        // Camera Link (docs/CAMERA_LINK.md): camera recognition, capture rate, lens profiles, import card
        // and delivery-cut planning. Foundation only, so Android can mirror it.
        .target(name: "CRCamera", dependencies: ["CRContract"]),
        .testTarget(name: "CRContractTests", dependencies: ["CRContract"]),
        .testTarget(name: "CRCameraTests", dependencies: ["CRCamera", "CRContract"]),
        .testTarget(name: "CRDomainTests", dependencies: ["CRDomain", "CRContract"]),
        .testTarget(name: "CREnginesTests", dependencies: ["CREngines", "CRDomain", "CRContract"]),
        .testTarget(name: "CRScoringTests", dependencies: ["CRScoring", "CRContract"]),
        .testTarget(name: "CRPoseVisionTests", dependencies: ["CRPoseVision", "CREngines", "CRDomain", "CRContract"]),
        .testTarget(name: "CRBallVisionTests", dependencies: ["CRBallVision", "CREngines", "CRDomain", "CRContract"]),
    ],
    swiftLanguageModes: [.v6]
)
