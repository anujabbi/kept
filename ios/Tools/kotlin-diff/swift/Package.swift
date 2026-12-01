// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DiffHarness",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../../Packages/KeptCore")],
    targets: [
        .executableTarget(name: "DiffHarness", dependencies: ["KeptCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
