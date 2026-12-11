import Foundation
import KeptCore
import Testing
@testable import KeptData

/// Port of `RestoreGateTest`, turned round as the gate is: Android leaves a note when a restore
/// finishes; an iPhone leaves a mark on every install that no backup carries, and a store that
/// says it was marked on an install without one is what a restore looks like (#319).
struct RestoreGateTests {
    private let prefs: KeptPreferences
    private let root: URL

    init() throws {
        prefs = KeptGraph(database: try .inMemory()).prefs
        root = FileManager.default.temporaryDirectory.appendingPathComponent("restore-gate-\(UUID().uuidString)", isDirectory: true)
    }

    /// A new install of KEPT: its own container, nothing in it yet.
    private func install(_ name: String) -> RestoreGate {
        RestoreGate(directory: root.appendingPathComponent(name, isDirectory: true), prefs: prefs)
    }

    @Test func aNewInstallIsNotPending() async throws {
        let gate = install("phone")
        #expect(await !gate.isPending())
        await gate.adoptIfUnmarked()
        #expect(await !gate.isPending())
        #expect(try await prefs.installMarked(), "and the store now says it was marked")
    }

    /// What a restore looks like: the store came along, the mark stayed behind.
    @Test func aStoreThatArrivesWithoutItsMarkIsPendingUntilCleared() async throws {
        await install("old phone").adoptIfUnmarked()

        let gate = install("new phone")
        #expect(await gate.isPending())
        // Launching again changes nothing: only a choice settles it.
        await gate.adoptIfUnmarked()
        #expect(await gate.isPending())
        #expect(await install("new phone").isPending(), "and it is asked again by the next launch")

        await gate.clear()
        #expect(await !gate.isPending())
        #expect(await !install("new phone").isPending())
    }

    /// An update from a build that left no mark is not a restore: the data is this install's.
    @Test func dataFromBeforeTheMarkIsAdoptedNotAskedAbout() async throws {
        try await prefs.updateSettings { var s = $0; s.onboardingDone = true; return s }
        let gate = install("phone")
        #expect(await !gate.isPending())
        await gate.adoptIfUnmarked()
        #expect(await !gate.isPending())
        // The same data restored onto another phone later is asked about.
        #expect(await install("next phone").isPending())
    }

    /// "Start fresh" wipes the preferences, the store's side of the mark with them, before the
    /// gate is cleared. A crash between the two leaves an unmarked store: not pending.
    @Test func aWipedStoreIsNotPending() async throws {
        await install("old phone").adoptIfUnmarked()
        let gate = install("new phone")
        #expect(await gate.isPending())
        try await prefs.clearAll()
        #expect(await !gate.isPending())
        await gate.clear()
        #expect(await !gate.isPending())
        #expect(try await prefs.installMarked())
    }

    /// The whole mechanism rests on this: the mark is a file the system leaves out of backups.
    @Test func theMarkIsKeptOutOfBackups() async throws {
        await install("phone").adoptIfUnmarked()
        let mark = root.appendingPathComponent("phone").appendingPathComponent(RestoreGate.file)
        #expect(FileManager.default.fileExists(atPath: mark.path))
        #expect(try mark.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    /// A preview, a test or a build without the App Group: there is nowhere to leave a mark.
    @Test func withoutAContainerNothingIsEverPending() async throws {
        await install("old phone").adoptIfUnmarked()
        let gate = RestoreGate(directory: nil, prefs: prefs)
        #expect(await !gate.isPending())
        await gate.clear()
        #expect(await !gate.isPending())
    }
}
