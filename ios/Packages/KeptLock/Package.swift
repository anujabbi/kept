// swift-tools-version: 6.0
import PackageDescription

// The lock on iPhone, built on Apple's Screen Time API (FamilyControls, ManagedSettings,
// DeviceActivity). See docs/ios/IOS-PLAN.md, "Lock on iPhone".
//
// - KeptLockCore: what should be locked and scheduled, as a pure decision, and the enforcer that
//   applies it through a small protocol. No Apple Screen Time framework, so it builds and tests on
//   a Mac with `swift test`. The shield extensions link only this.
// - KeptLock: the Screen Time side of that protocol, authorization and the exceptions blob. Its
//   sources compile on iOS only. The app and the monitor extension link it.
// - KeptLockUI: the exceptions picker and rows, and the shield's Sprig icon. It draws with KeptUI,
//   so only the app links it: the extensions run in a few megabytes and must not.
let package = Package(
    name: "KeptLock",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KeptLockCore", targets: ["KeptLockCore"]),
        .library(name: "KeptLock", targets: ["KeptLock"]),
        .library(name: "KeptLockUI", targets: ["KeptLockUI"]),
    ],
    dependencies: [.package(path: "../KeptCore"), .package(path: "../KeptData"), .package(path: "../KeptUI")],
    targets: [
        .target(name: "KeptLockCore", dependencies: ["KeptCore", "KeptData"]),
        .target(name: "KeptLock", dependencies: ["KeptLockCore", "KeptCore", "KeptData"]),
        .target(name: "KeptLockUI", dependencies: ["KeptLock", "KeptLockCore", "KeptCore", "KeptData", "KeptUI"]),
        .testTarget(name: "KeptLockCoreTests", dependencies: ["KeptLockCore", "KeptCore", "KeptData"]),
        .testTarget(name: "KeptLockUITests", dependencies: ["KeptLockUI", "KeptLockCore", "KeptCore", "KeptUI"]),
    ]
)
