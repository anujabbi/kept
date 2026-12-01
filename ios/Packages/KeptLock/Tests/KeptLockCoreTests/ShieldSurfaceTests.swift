import Foundation
import KeptCore
import KeptLockCore
import Testing

/// The files in the App Group that the shield extensions read and write.
struct ShieldSurfaceTests {
    private let surface = ShieldSurface(directory: temporaryDirectory().appendingPathComponent("Shield", isDirectory: true))

    @Test func aFaceComesBackAsItWasWritten() throws {
        #expect(surface.readFace() == nil, "nothing written yet")
        let night = ShieldFace(headline: "It's shutdown time.", line: "Apps open at 7:00 am.", icon: .sleep)
        try surface.writeFace(night)
        #expect(surface.readFace() == night)
        try surface.writeFace(.habits)
        #expect(surface.readFace() == .habits)
        #expect(surface.readFace()?.headline == nil)
    }

    @Test func theFolderIsMadeOnFirstWrite() throws {
        #expect(!FileManager.default.fileExists(atPath: surface.directory.path))
        try surface.writeFace(.habits)
        #expect(FileManager.default.fileExists(atPath: surface.faceURL.path))
    }

    @Test func aFaceThatCannotBeReadIsNoFace() throws {
        try FileManager.default.createDirectory(at: surface.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: surface.faceURL)
        #expect(surface.readFace() == nil)
    }

    @Test func theIconsHaveOneFileEach() throws {
        #expect(ShieldIcon.allCases.map(\.fileName) == ["shield-sprig-guard.png", "shield-sprig-sleep.png"])
        #expect(ShieldIcon.guard.pose == .guard)
        #expect(ShieldIcon.sleep.pose == .sleep)
        try surface.writeIcon(Data([1, 2, 3]), .sleep)
        #expect(try Data(contentsOf: surface.iconURL(.sleep)) == Data([1, 2, 3]))
        #expect(surface.readIconState() == nil)
        try surface.writeIconState("bloom")
        #expect(surface.readIconState() == "bloom")
    }

    @Test func pressesOfOpenKeptAreCountedAndTakenOnce() {
        #expect(surface.takeLockShown().isEmpty, "none yet, and no file")
        surface.bumpLockShown(at: Instant.ofEpochMilli(1_000))
        surface.bumpLockShown(at: Instant.ofEpochMilli(2_000))
        surface.bumpLockShown(at: Instant.ofEpochMilli(3_000))
        #expect(surface.takeLockShown() == [1_000, 2_000, 3_000].map(Instant.ofEpochMilli))
        #expect(surface.takeLockShown().isEmpty, "taken once")
        surface.bumpLockShown(at: Instant.ofEpochMilli(4_000))
        #expect(surface.takeLockShown() == [Instant.ofEpochMilli(4_000)])
        let left = try? FileManager.default.contentsOfDirectory(atPath: surface.directory.path)
        #expect(left == [], "nothing is left behind")
    }

    @Test func theNotificationLeadsToTheLockedScreen() {
        #expect(OpenKeptNotice.title == "Tap to open KEPT")
        #expect(OpenKeptNotice.body == "Tick off today's habits to unlock your apps.")
        #expect(OpenKeptNotice.userInfo == ["route": "kept://locked"])
        #expect(LockRoutes.userInfoKey == "route")
        #expect(LockRoutes.locked == "kept://locked")
    }
}
