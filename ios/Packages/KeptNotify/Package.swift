// swift-tools-version: 6.0
import PackageDescription

// Local notifications, ported from the Android app's core/notify and the reminder alarms of
// core/work: the reminder ladder and its "Mark done" buttons, the recap, day complete, must-do,
// protection lost, and the routes a tap opens. Everything goes through a thin protocol over
// UNUserNotificationCenter, so every decision runs under `swift test` on a Mac.
let package = Package(
    name: "KeptNotify",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeptNotify", targets: ["KeptNotify"])],
    dependencies: [
        .package(path: "../KeptCore"),
        .package(path: "../KeptData"),
        .package(path: "../KeptAnalytics"),
    ],
    targets: [
        .target(
            name: "KeptNotify",
            dependencies: ["KeptCore", "KeptData", .product(name: "KeptAnalytics", package: "KeptAnalytics")]
        ),
        .testTarget(
            name: "KeptNotifyTests",
            dependencies: ["KeptNotify", "KeptCore", "KeptData", .product(name: "KeptAnalytics", package: "KeptAnalytics")]
        ),
    ]
)
