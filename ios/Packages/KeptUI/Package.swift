// swift-tools-version: 6.0
import PackageDescription

// Design tokens, fonts, shared components and the Sprig renderer.
let package = Package(
    name: "KeptUI",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeptUI", targets: ["KeptUI"])],
    dependencies: [.package(path: "../KeptCore")],
    targets: [
        .target(name: "KeptUI", dependencies: ["KeptCore"], resources: [.process("Resources")]),
        .testTarget(name: "KeptUITests", dependencies: ["KeptUI"]),
    ]
)
