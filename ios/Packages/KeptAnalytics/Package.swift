// swift-tools-version: 6.0
import PackageDescription

// Anonymous usage data behind the "Send anonymous usage data" switch, ported from the Android
// app's core/analytics: the protocol, the opt-out gate and every name the app reports. No
// third-party code, so it runs under `swift test` on a Mac.
let package = Package(
    name: "KeptAnalytics",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeptAnalytics", targets: ["KeptAnalytics"])],
    targets: [
        .target(name: "KeptAnalytics"),
        .testTarget(name: "KeptAnalyticsTests", dependencies: ["KeptAnalytics"]),
    ]
)
