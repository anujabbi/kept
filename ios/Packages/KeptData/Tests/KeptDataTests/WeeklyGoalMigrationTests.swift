import GRDB
import KeptCore
import Testing
@testable import KeptData

/// Port of `WeeklyGoalMigrationTest`, for what it protects in the schema the iPhone store is
/// created with. Weekly goals are two tables (issue #165, story #172), which Android adds in its
/// migration from schema 6 to 7 and the iPhone store has from the start, so there is nothing to
/// migrate. What still has to hold is the rule the tables carry: the unique index on (`goalId`,
/// `date`) is what holds a goal to one session a day.
///
/// Not ported, as they test the migration itself:
/// `migrate6To7_addsBothTablesAndIndexes_andKeepsEveryExistingRow` (the tables, their columns and
/// the names of their indexes are `SchemaSmokeTests`) and `anEmptyReleaseDatabaseUpgrades`.
struct WeeklyGoalMigrationTests {
    /// A store holding what the Kotlin test's phone held before weekly goals: habits (one removed),
    /// entries, days, and a row in every other table. (`allowed_apps` and `day_records.lockedMillis`
    /// are Android's alone.)
    private func settledUser() async throws -> KeptDatabase {
        let db = try KeptDatabase.inMemory()
        try await db.execute("""
            INSERT INTO habits (id, title, iconKey, proofType, targetValue, unit, sortOrder, isActive, createdAt) VALUES
                (1, 'Exercise', 'run', 'MANUAL', 30, 'min', 0, 1, 1000),
                (2, 'Read', 'book', 'PHOTO', 1, 'check-in', 1, 1, 2000),
                (3, 'Tidy room', 'tidy', 'MANUAL', 1, 'check-in', 2, 0, 3000);
            INSERT INTO habit_entries (id, habitId, date, progressValue, completedAt, photoPath) VALUES
                (1, 1, '2026-11-24', 30, 111, NULL),
                (2, 2, '2026-11-24', 1, 222, '/photos/read.jpg'),
                (3, 1, '2026-11-25', 0, NULL, NULL);
            INSERT INTO day_records (date, habitsDone, habitsTotal, breaksUsed, unprotected, broken,
                writtenOff, countedForStreak, shieldConsumed, levelEnd, formId, streakEnd, finalized) VALUES
                ('2026-11-23', 1, 2, 1, 0, 1, 0, 0, 1, 3, 2, 11, 1),
                ('2026-11-24', 2, 2, 0, 0, 0, 0, 1, 0, 4, 3, 12, 1),
                ('2026-11-25', 0, 2, 0, 1, 0, 0, 0, 0, 4, 3, 12, 0);
            INSERT INTO lock_breaks (id, timestamp, unlockedUntil, date, levelCost, overCap) VALUES (1, 900, 1800, '2026-11-23', 1, 0);
            INSERT INTO protection_gaps (id, date, startMillis, endMillis, reason) VALUES (1, '2026-11-25', 10, 20, 'usage_access');
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (1, 1, '2026-11-01', 0, 1), (2, 3, '2026-11-20', 7, 0);
            """)
        return db
    }

    @Test func theIndexOnGoalAndDateIsUniqueSoADayHoldsOneSession() async throws {
        let db = try await settledUser()

        let unique = try await db.writer.read { db -> [String: Int] in
            var unique: [String: Int] = [:]
            for row in try Row.fetchAll(db, sql: "PRAGMA index_list(weekly_goal_entries)") { unique[row["name"]] = row["unique"] }
            return unique
        }
        #expect(unique == ["index_weekly_goal_entries_goalId_date": 1, "index_weekly_goal_entries_date": 0])
        try await db.execute("INSERT INTO weekly_goal_entries (goalId, date, completedAt) VALUES (1, '2026-11-25', 100)")
        let refused = await #expect(throws: DatabaseError.self) {
            try await db.execute("INSERT INTO weekly_goal_entries (goalId, date, completedAt) VALUES (1, '2026-11-25', 200)")
        }
        #expect(refused?.resultCode == .SQLITE_CONSTRAINT)
        // Another day, and another goal the same day, are fine.
        try await db.execute("INSERT INTO weekly_goal_entries (goalId, date, completedAt) VALUES (1, '2026-11-26', 300)")
        try await db.execute("INSERT INTO weekly_goal_entries (goalId, date, completedAt) VALUES (2, '2026-11-25', 400)")
        #expect(try await db.rows("SELECT COUNT(*) FROM weekly_goal_entries") == ["3"])
    }

    @Test func theNewDaosWorkOnTheUpgradedDatabaseAndOldIdsKeepCounting() async throws {
        let r = try await settledUser()

        let goalId = try await r.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: 5_000, effectiveFrom: "2026-11-25")
        )
        #expect(goalId == 1)
        #expect(try await r.weeklyGoalEntryDao().insertIfAbsent(WeeklyGoalEntryEntity(goalId: goalId, date: "2026-11-25", completedAt: 6_000)) > 0)
        #expect(try await r.weeklyGoalEntryDao().insertIfAbsent(WeeklyGoalEntryEntity(goalId: goalId, date: "2026-11-25", completedAt: 7_000)) == -1)
        #expect(try await r.weeklyGoalEntryDao().between(from: "2026-11-22", to: "2026-11-28").map(\.completedAt) == [6_000])
        #expect(try await r.weeklyGoalDao().active().map(\.title) == ["Exercise"])

        // The existing tables still take rows where they left off.
        #expect(try await r.habitDao().active().map(\.title) == ["Exercise", "Read"])
        #expect(try await r.galleryDao().insert(GalleryEntryEntity(formId: 4, unlockedDate: "2026-11-25", streakAtUnlock: 14)) == 3)
    }
}
