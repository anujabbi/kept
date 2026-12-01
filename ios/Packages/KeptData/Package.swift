// swift-tools-version: 6.0
import PackageDescription

// Storage shared by the app and the lock extensions through the App Group container: one SQLite
// file (GRDB) for the tables Android keeps in Room and the preferences it keeps in DataStore, and
// the repositories over it, ported from the Android app's core/data.
let package = Package(
    name: "KeptData",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeptData", targets: ["KeptData"])],
    dependencies: [
        .package(path: "../KeptCore"),
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.12.1"),
    ],
    targets: [
        .target(name: "KeptData", dependencies: ["KeptCore", .product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(
            name: "KeptDataTests",
            dependencies: ["KeptData", "KeptCore", .product(name: "GRDB", package: "GRDB.swift")]
        ),
    ]
)
