import KeptCore
import Testing
@testable import KeptData

/// Port of `DayRecordWeeklyMigrationTest`, for what it protects in the schema the iPhone store is
/// created with. A day records its weekly must-do sessions (issue #165, story #176) in
/// `weeklyDue`, `weeklyDone` and `weeklyMissed`; Android adds the three columns in its migration
/// from schema 7 to 8, and the iPhone store has them from the start, so there is nothing to
/// migrate. What still has to hold is their defaults: a row written without them has no weekly
/// session due.
///
/// Not ported, as they test the migration itself: `migrate7To8_addsTheThreeColumns_withNoWeeklySessionDueOnExistingDays`
/// (that the columns are there is `SchemaSmokeTests`), `everyPastDayKeepsItsOutcome` (days closed
/// before an upgrade no iPhone has been through) and `anEmptyReleaseDatabaseUpgrades`.
struct DayRecordWeeklyMigrationTests {
    /// A store holding what a phone on 2.1 with a weekly goal held, each row written as that
    /// release wrote it: closed days of every outcome and today's open row, none naming a weekly
    /// column. (`allowed_apps` and `day_records.lockedMillis` are Android's alone.)
    private func settledUser() async throws -> KeptDatabase {
        let db = try KeptDatabase.inMemory()
        try await db.execute("""
            INSERT INTO habits (id, title, iconKey, proofType, targetValue, unit, sortOrder, isActive, createdAt) VALUES
                (1, 'Read', 'book', 'MANUAL', 10, 'pages', 0, 1, 1000), (2, 'Study', 'book', 'MANUAL', 45, 'min', 1, 1, 2000);
            INSERT INTO habit_entries (id, habitId, date, progressValue, completedAt, photoPath) VALUES (1, 1, '2026-11-24', 10, 111, NULL);
            INSERT INTO day_records (date, habitsDone, habitsTotal, breaksUsed, unprotected, broken,
                writtenOff, countedForStreak, shieldConsumed, levelEnd, formId, streakEnd, finalized) VALUES
                ('2026-11-18', 2, 2, 0, 0, 0, 0, 1, 0, 4, 3, 12, 1),
                ('2026-11-19', 1, 2, 1, 0, 1, 0, 0, 1, 3, 3, 12, 1),
                ('2026-11-20', 2, 2, 0, 1, 0, 0, 0, 0, 3, 3, 12, 1),
                ('2026-11-21', 2, 2, 0, 0, 0, 0, 0, 0, 3, 1, 0, 1),
                ('2026-11-22', 0, 2, 0, 0, 0, 0, 0, 0, 3, 1, 0, 1),
                ('2026-11-23', 1, 2, 4, 0, 1, 1, 0, 0, 2, 1, 0, 1),
                ('2026-11-24', 1, 2, 0, 0, 0, 0, 0, 0, 2, 1, 0, 0);
            INSERT INTO lock_breaks (id, timestamp, unlockedUntil, date, levelCost, overCap) VALUES (1, 900, 1800, '2026-11-19', 1, 0);
            INSERT INTO protection_gaps (id, date, startMillis, endMillis, reason) VALUES (1, '2026-11-20', 10, 20, 'usage_access');
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (1, 1, '2026-11-01', 0, 1);
            INSERT INTO weekly_goals (id, title, iconKey, daysPerWeek, isActive, createdAt, effectiveFrom, sortOrder) VALUES
                (1, 'Exercise', 'run', 4, 1, 3000, '2026-11-15', 2);
            INSERT INTO weekly_goal_entries (id, goalId, date, completedAt) VALUES (1, 1, '2026-11-18', 4000), (2, 1, '2026-11-22', 5000);
            """)
        return db
    }

    /// The three weekly columns of a day, as the Kotlin test's `Triple`.
    private struct Weekly: Equatable {
        var due: Int
        var done: Int
        var missed: String

        init(_ due: Int, _ done: Int, _ missed: String) {
            self.due = due
            self.done = done
            self.missed = missed
        }

        init(_ r: DayRecordEntity) { self.init(r.weeklyDue, r.weeklyDone, r.weeklyMissed) }
    }

    @Test func theUpgradedTableTakesTheNewColumnsAndARowWrittenWithoutThemGetsTheDefaults() async throws {
        let db = try await settledUser()
        let dao = db.dayRecordDao()
        // The rows written before the columns were named have no weekly session due.
        for day in try await dao.between(from: "2026-11-18", to: "2026-11-24") { #expect(Weekly(day) == Weekly(0, 0, ""), "\(day.date)") }

        // Today's open row is closed by the rollover.
        var open = try #require(try await dao.get("2026-11-24"))
        open.finalized = true
        open.weeklyDue = 2
        open.weeklyDone = 1
        open.weeklyMissed = "Exercise"
        try await dao.upsert(open)
        let closed = try #require(try await dao.get("2026-11-24"))
        #expect(Weekly(closed) == Weekly(2, 1, "Exercise"))

        // The live row the app creates for a new day does not name the columns.
        try await dao.insertIfAbsent(DayRecordEntity(date: "2026-11-25", habitsTotal: 2))
        try await db.execute(
            "INSERT INTO day_records (date, habitsDone, habitsTotal, breaksUsed, unprotected, broken, writtenOff, countedForStreak, shieldConsumed, levelEnd, formId, streakEnd, finalized) VALUES ('2026-11-26', 0, 2, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0)"
        )
        for date in ["2026-11-25", "2026-11-26"] {
            let r = try #require(try await dao.get(date))
            #expect(Weekly(r) == Weekly(0, 0, ""), "\(date)")
        }
        // The goal and its sessions are still there for the next rollover to read.
        #expect(try await db.weeklyGoalDao().active().map(\.title) == ["Exercise"])
        #expect(try await db.weeklyGoalEntryDao().between(from: "2026-11-01", to: "2026-11-30").map(\.date) == ["2026-11-18", "2026-11-22"])
    }
}
