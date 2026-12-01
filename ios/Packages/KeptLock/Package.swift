// swift-tools-version: 6.0
import PackageDescription

// The lock on iPhone, built on Apple's Screen Time API (FamilyControls, ManagedSettings,
// DeviceActivity). See docs/ios/IOS-PLAN.md, "Lock on iPhone".
//
// - KeptLockCore: what should be locked and scheduled, as a pure decision, and the enforcer that
//   applies it through a small protocol. No Apple Screen Time framework, so it builds and tests on
//   a Mac with `swift test`. The shield extensions link only this.
// - KeptLock: the Screen Time side of that protocol. Its sources compile on iOS only. The app and
//   the monitor extension link it.
let package = Package(
    name: "KeptLock",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KeptLockCore", targets: ["KeptLockCore"]),
        .library(name: "KeptLock", targets: ["KeptLock"]),
    ],
    dependencies: [.package(path: "../KeptCore"), .package(path: "../KeptData")],
    targets: [
        .target(name: "KeptLockCore", dependencies: ["KeptCore", "KeptData"]),
        .target(name: "KeptLock", dependencies: ["KeptLockCore", "KeptCore", "KeptData"]),
        .testTarget(name: "KeptLockCoreTests", dependencies: ["KeptLockCore", "KeptCore", "KeptData"]),
    ]
)
