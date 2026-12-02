// swift-tools-version: 6.0
import PackageDescription

// The rules, layouts and copy of KEPT, ported 1:1 from the Android app's core/domain. Pure Swift:
// no UIKit, no storage, so it runs under `swift test` on a Mac.
let package = Package(
    name: "KeptCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeptCore", targets: ["KeptCore"])],
    targets: [
        .target(name: "KeptCore"),
        .testTarget(name: "KeptCoreTests", dependencies: ["KeptCore"]),
    ]
)
