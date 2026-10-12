// swift-tools-version: 6.0
// Camera Lab spike (docs/CAMERA_LINK.md §13): parse action-camera file names so an import
// screen or the Photos "import watcher" can recognise, group and order camera clips.
// Standalone on purpose: it is not part of the app target or CRCore.
import PackageDescription

let package = Package(
    name: "CameraFileNames",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "CameraFileNames", targets: ["CameraFileNames"])],
    targets: [
        .target(name: "CameraFileNames"),
        .testTarget(name: "CameraFileNamesTests", dependencies: ["CameraFileNames"]),
    ],
    swiftLanguageModes: [.v6]
)
