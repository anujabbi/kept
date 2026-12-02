// swift-tools-version: 6.0
import PackageDescription

// Every screen and its view model. A package, not the app target, so each screen renders and tests
// on a Mac with no Simulator. It knows the lock, the notifications and the account only through
// protocols; the app target supplies the real ones.
let package = Package(
    name: "KeptFeatures",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeptFeatures", targets: ["KeptFeatures"])],
    dependencies: [
        .package(path: "../KeptCore"),
        .package(path: "../KeptData"),
        .package(path: "../KeptUI"),
        .package(path: "../KeptAnalytics"),
        .package(path: "../KeptAccount"),
    ],
    targets: [
        .target(
            name: "KeptFeatures",
            dependencies: [
                "KeptCore", "KeptData", "KeptUI",
                .product(name: "KeptAnalytics", package: "KeptAnalytics"),
                .product(name: "KeptAccount", package: "KeptAccount"),
            ]
        ),
        .testTarget(
            name: "KeptFeaturesTests",
            dependencies: [
                "KeptFeatures", "KeptCore", "KeptData", "KeptUI",
                .product(name: "KeptAnalytics", package: "KeptAnalytics"),
                .product(name: "KeptAccount", package: "KeptAccount"),
            ]
        ),
    ]
)
