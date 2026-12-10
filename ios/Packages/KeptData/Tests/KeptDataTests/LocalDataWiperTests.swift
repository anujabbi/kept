import Foundation
import KeptCore
import os
import Testing
@testable import KeptData

/// "Start fresh" (#319): everything a backup brought back is gone and the store is as a new
/// install's. On Android `RestoreBehaviourTest` covers this through the screen; the screen's own
/// test here does too, and this one looks at the store directly.
struct LocalDataWiperTests {
    private let store: TestStore
    private let container: URL
    private let cleared = OSAllocatedUnfairLock(initialState: false)

    init() throws {
        store = try TestStore("2026-12-07", "09:00")
        container = FileManager.default.temporaryDirectory.appendingPathComponent("wiper-\(UUID().uuidString)", isDirectory: true)
    }

    private func wiper(proof: URL?) -> LocalDataWiper {
        let cleared = cleared
        return LocalDataWiper(database: store.graph.database, prefs: store.graph.prefs, proofDirectory: proof) {
            cleared.withLock { $0 = true }
        }
    }

    @Test func everythingRestoredIsDeleted() async throws {
        let graph = store.graph
        let habit = try #require(try await graph.habits.addHabitWithinLimit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "times"))
        _ = try await graph.actions.complete(habitId: habit)
        _ = try await graph.database.galleryDao().insert(GalleryEntryEntity(formId: 1, unlockedDate: "2026-12-01", streakAtUnlock: 3))
        try await graph.prefs.updateSettings { var s = $0; s.onboardingDone = true; s.exceptionsCount = 2; return s }
        try await graph.prefs.updateSprig { var s = $0; s.streakDays = 12; return s }
        _ = try await graph.prefs.claimReviewMoment(ReviewPrompt.keptDay)
        let proof = try ProofFiles.directory(in: container)
        try Data("photo".utf8).write(to: proof.appendingPathComponent("a.jpg"))

        try await wiper(proof: proof).wipe()

        for table in KeptDatabase.tables {
            #expect(try await graph.database.rows("SELECT COUNT(*) FROM `\(table)`") == ["0"], "\(table)")
        }
        #expect(try await graph.database.rows("SELECT COUNT(*) FROM preferences") == ["0"])
        #expect(try await graph.prefs.currentSettings() == Settings())
        #expect(try await graph.prefs.currentSprig().streakDays == 0)
        #expect(try await graph.prefs.reviewMomentsAsked().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: proof.path))
        #expect(cleared.withLock { $0 }, "a restored sign-in is cleared on the phone")
    }

    /// As a new install: the first habit added afterwards is habit 1 again.
    @Test func rowIdsStartOver() async throws {
        let graph = store.graph
        for n in 1...3 { _ = try await graph.habits.addHabitWithinLimit(title: "Habit \(n)", iconKey: "write", proofType: .manual, targetValue: 1, unit: "times") }
        try await wiper(proof: nil).wipe()
        #expect(try await graph.habits.addHabitWithinLimit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "times") == 1)
    }

    /// Every table the schema creates is one the wipe empties, so a table added later cannot be
    /// left behind.
    @Test func theWipeKnowsEveryTable() async throws {
        let inStore = try await store.graph.database.rows(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' ORDER BY name"
        )
        #expect(inStore == (KeptDatabase.tables + ["preferences"]).sorted())
    }

    @Test func noProofFolderIsNothingToDelete() async throws {
        try await wiper(proof: container.appendingPathComponent("proof")).wipe()
        try await wiper(proof: nil).wipe()
    }
}
