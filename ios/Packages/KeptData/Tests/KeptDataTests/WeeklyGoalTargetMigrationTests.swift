import KeptCore
import Testing
@testable import KeptData

/// Port of `WeeklyGoalTargetMigrationTest`, for what it protects in the schema the iPhone store is
/// created with. A weekly goal keeps a target (story #205, task #206) in a nullable `targetValue`
/// and `unit`, which Android adds in its migration from schema 8 to 9 and the iPhone store has
/// from the start, so there is nothing to migrate. What still has to hold is what the two columns
/// being nullable means: a goal written without them has no target, counts its sessions and reads
/// exactly as a goal did before there were targets.
///
/// Not ported, as they test the migration itself:
/// `migrate8To9_addsTheTargetColumns_andExistingGoalsHaveNoTarget` (that the columns are there and
/// nullable is `SchemaSmokeTests`) and `anEmptyReleaseDatabaseUpgrades`.
struct WeeklyGoalTargetMigrationTests {
    /// A store holding what a phone on 2.1 held: two weekly goals (one removed), written as that
    /// release wrote them, with no target named, their sessions, a habit and a closed day.
    private func settledUser() async throws -> KeptDatabase {
        let db = try KeptDatabase.inMemory()
        try await db.execute("""
            INSERT INTO habits (id, title, iconKey, proofType, targetValue, unit, sortOrder, isActive, createdAt) VALUES
                (1, 'Read', 'book', 'MANUAL', 10, 'pages', 0, 1, 1000);
            INSERT INTO habit_entries (id, habitId, date, progressValue, completedAt, photoPath) VALUES (1, 1, '2026-11-24', 10, 111, NULL);
            INSERT INTO day_records (date, habitsDone, habitsTotal, breaksUsed, unprotected, broken,
                writtenOff, countedForStreak, shieldConsumed, levelEnd, formId, streakEnd, finalized, weeklyDue, weeklyDone, weeklyMissed) VALUES
                ('2026-11-23', 1, 1, 0, 0, 0, 0, 1, 0, 4, 3, 12, 1, 1, 0, 'Exercise');
            INSERT INTO lock_breaks (id, timestamp, unlockedUntil, date, levelCost, overCap) VALUES (1, 900, 1800, '2026-11-19', 1, 0);
            INSERT INTO protection_gaps (id, date, startMillis, endMillis, reason) VALUES (1, '2026-11-20', 10, 20, 'usage_access');
            INSERT INTO gallery (id, formId, unlockedDate, streakAtUnlock, seen) VALUES (1, 1, '2026-11-01', 0, 1);
            INSERT INTO weekly_goals (id, title, iconKey, daysPerWeek, isActive, createdAt, effectiveFrom, sortOrder) VALUES
                (1, 'Exercise', 'run', 4, 1, 3000, '2026-11-15', 1), (2, 'Tidy room', 'tidy', 2, 0, 3500, '2026-11-16', 2);
            INSERT INTO weekly_goal_entries (id, goalId, date, completedAt) VALUES
                (1, 1, '2026-11-18', 4000), (2, 1, '2026-11-22', 5000), (3, 1, '2026-11-24', 6000);
            """)
        return db
    }

    /// The copy with its no-break spaces as plain ones.
    private func nb(_ s: String) -> String { s.replacingOccurrences(of: String(WeeklyGoalCopy.nbsp), with: " ") }

    @Test func aMigratedGoalCountsItsSessionsAndReadsAsBefore() async throws {
        let r = try await settledUser()
        // Tuesday 24 November 2026: Sunday's and today's sessions count this week.
        let goals = KeptGraph(database: r, time: .fixed(at("2026-11-24", "12:00"), zone: .gmt)).weeklyGoals
        let g = try await goals.thisWeek().single()
        #expect(g.goal.title == "Exercise")
        #expect(g.goal.daysPerWeek == 4)
        #expect(g.goal.effectiveFrom == "2026-11-15")
        #expect(g.goal.targetValue == nil)
        #expect(g.goal.unit == nil)
        #expect(g.week.done == 2)

        let target = WeeklyGoalCopy.target(value: g.goal.targetValue, unit: g.goal.unit)
        #expect(target == nil)
        // The goal's card in Your promises, as `WeeklyGoalEntity.promise()` builds it in
        // KeptFeatures, which this package does not see.
        let promise = PromiseItem(
            id: g.goal.id, days: g.goal.daysPerWeek, title: g.goal.title, iconKey: g.goal.iconKey,
            amount: PromiseListCopy.goalAmount(title: g.goal.title, target: g.goal.targetValue, unit: g.goal.unit), order: g.goal.sortOrder
        )
        #expect(promise.amount == "Tap when done", "Your promises: no amount")
        #expect(nb(promise.chip) == "4 days a week")
        let card = WeeklyCard.of(activity: g.goal.title, week: g.week, goalTarget: target)
        #expect(nb(card.title) == "Exercise · 2 of 4 this week")
        #expect(card.todayDetail == WeeklyCardCopy.todayRow)
        #expect(WeeklyLockScreen.of(activity: g.goal.title, week: g.week, daysPerWeek: g.goal.daysPerWeek, goalTarget: target).todayDetail == WeeklyLockCopy.today)
        #expect(WeeklyLockCopy.rowDetail(target) == WeeklyLockCopy.rowDetail)

        // Saving it from the setup screen gives it a target, as editing does for any goal.
        #expect(try await goals.updateGoal(id: g.id, title: "Exercise", daysPerWeek: 4, targetValue: 30, unit: "min"))
        let saved = try #require(try await r.weeklyGoalDao().byId(g.id))
        #expect(saved.targetValue == 30 && saved.unit == "min")
    }
}
