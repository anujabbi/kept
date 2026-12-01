// swift-tools-version: 6.0
import PackageDescription

// Screen Time glue (FamilyControls, ManagedSettings, DeviceActivity) shared by the app and the
// lock extensions. iOS only, so it builds through Xcode, not `swift test`.
let package = Package(
    name: "KeptLock",
    platforms: [.iOS(.v17)],
    products: [.library(name: "KeptLock", targets: ["KeptLock"])],
    dependencies: [.package(path: "../KeptCore"), .package(path: "../KeptData")],
    targets: [
        .target(name: "KeptLock", dependencies: ["KeptCore", "KeptData"]),
    ]
)
