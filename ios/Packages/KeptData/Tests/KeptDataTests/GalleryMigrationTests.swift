import KeptCore
import Testing
@testable import KeptData

/// Port of `GalleryMigrationTest`, for what it protects in the schema the iPhone store is created
/// with. Android's `gallery` table lost `variantId` in its migration from schema 4 to 5 (issue
/// #125), which rebuilds the table; the tests make sure the rebuilt table still never hands out
/// an id twice and that the collection reads as before. The iPhone store has the final table from
/// the start, so there is nothing to migrate, and the same must hold of the table as created.
///
/// Not ported, as they test the migrations themselves:
/// `migrate4ToCurrent_dropsVariantIdAndKeepsEveryGalleryRow` (no `variantId` here to drop; the
/// columns are `SchemaSmokeTests`) and `migrate1ToCurrent_runsEveryMigration`.
struct GalleryMigrationTests {
    /// Three forms collected, one not yet seen: the gallery rows of the Kotlin test's release database.
    private func collected() async throws -> KeptDatabase {
        let db = try KeptDatabase.inMemory()
        try await db.execute("""
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (1, 1, '2026-09-01', 0, 1);
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (2, 2, '2026-09-04', 3, 1);
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (3, 3, '2026-09-08', 7, 0);
            """)
        return db
    }

    /// The store has handed out ids up to 5 but rows 4 and 5 are gone, so its sequence (5) is
    /// ahead of max(id) (3). The next unlock must get 6, not reuse 4.
    @Test func newUnlocksAfterTheMigrationNeverReuseAnOldId() async throws {
        let db = try await collected()
        try await db.execute("""
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (4, 4, '2026-09-15', 14, 1);
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (5, 5, '2026-10-06', 30, 1);
            DELETE FROM gallery WHERE id IN (4, 5);
            """)

        let sql = try await db.rows("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'gallery'").single()
        #expect(sql.contains("AUTOINCREMENT"), "\(sql)")
        // One sequence row only.
        #expect(try await db.rows("SELECT seq FROM sqlite_sequence WHERE name = 'gallery'") == ["5"])
        let id = try await db.galleryDao().insert(GalleryEntryEntity(formId: 4, unlockedDate: "2026-11-21", streakAtUnlock: 14))
        #expect(id == 6)
    }

    /// With an empty collection, ids start at 1.
    @Test func anEmptyCollectionUpgradesAndStartsAtOne() async throws {
        let db = try KeptDatabase.inMemory()
        let id = try await db.galleryDao().insert(GalleryEntryEntity(formId: 1, unlockedDate: "2026-11-21", streakAtUnlock: 0))
        #expect(id == 1)
    }

    /// The collection lists every form reached, newest first.
    @Test func theCollectionKeepsItsFormsAfterTheUpgrade() async throws {
        let db = try await collected()
        let forms = try #require(await db.galleryDao().observeAll().first()).map { SprigForm.fromId($0.formId) }
        #expect(forms == [.bloom, .bud, .sprig])
        #expect(try #require(await db.galleryDao().observeUnseen().first()).map(\.id) == [3])
    }
}
