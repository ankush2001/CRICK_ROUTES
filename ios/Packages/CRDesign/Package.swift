// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CRDesign",
    platforms: [.iOS(.v18)],
    products: [.library(name: "CRDesign", targets: ["CRDesign"])],
    targets: [
        // Design tokens (design/tokens.json) + reusable SwiftUI components. No domain knowledge.
        .target(name: "CRDesign"),
    ],
    swiftLanguageModes: [.v6]
)
