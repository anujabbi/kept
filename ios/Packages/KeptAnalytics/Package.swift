// swift-tools-version: 6.0
import PackageDescription

// Anonymous usage data behind the "Send anonymous usage data" switch, ported from the Android
// app's core/analytics. Two products: KeptAnalytics is the protocol, the opt-out gate and every
// name the app reports, with no third-party code, so it runs under `swift test` on a Mac;
// KeptAnalyticsPostHog is the only place the PostHog SDK is touched.
let package = Package(
    name: "KeptAnalytics",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KeptAnalytics", targets: ["KeptAnalytics"]),
        .library(name: "KeptAnalyticsPostHog", targets: ["KeptAnalyticsPostHog"]),
    ],
    dependencies: [.package(url: "https://github.com/PostHog/posthog-ios", exact: "4.2.2")],
    targets: [
        .target(name: "KeptAnalytics"),
        .target(
            name: "KeptAnalyticsPostHog",
            dependencies: ["KeptAnalytics", .product(name: "PostHog", package: "posthog-ios")]
        ),
        .testTarget(name: "KeptAnalyticsTests", dependencies: ["KeptAnalytics"]),
        // Builds the SDK configuration and reads it back. It never sets the SDK up, so nothing
        // is sent from a test.
        .testTarget(
            name: "KeptAnalyticsPostHogTests",
            dependencies: ["KeptAnalyticsPostHog", .product(name: "PostHog", package: "posthog-ios")]
        ),
    ]
)
