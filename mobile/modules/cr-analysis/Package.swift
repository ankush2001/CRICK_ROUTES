// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "CrAnalysisPipeline", platforms: [.iOS(.v18), .macOS(.v15)], products: [.library(name: "CrAnalysisPipeline", targets: ["CrAnalysisPipeline"])], dependencies: [.package(path: "../../../ios/Packages/CRCore")], targets: [
 .target(name: "CrAnalysisPipeline", dependencies: [.product(name:"CRContract",package:"CRCore"),.product(name:"CRDomain",package:"CRCore"),.product(name:"CREngines",package:"CRCore"),.product(name:"CRPoseVision",package:"CRCore"),.product(name:"CRBallVision",package:"CRCore")], path:"ios", exclude:["CrAnalysisModule.swift","CrAnalysis.podspec"]),
 .testTarget(name:"CrAnalysisPipelineTests",dependencies:["CrAnalysisPipeline"],path:"tests")
])
