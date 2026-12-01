// swift-tools-version: 6.0
import PackageDescription

// Storage shared by the app and the lock extensions through the App Group container.
let package = Package(
    name: "KeptData",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeptData", targets: ["KeptData"])],
    dependencies: [.package(path: "../KeptCore")],
    targets: [
        .target(name: "KeptData", dependencies: ["KeptCore"]),
        .testTarget(name: "KeptDataTests", dependencies: ["KeptData"]),
    ]
)
