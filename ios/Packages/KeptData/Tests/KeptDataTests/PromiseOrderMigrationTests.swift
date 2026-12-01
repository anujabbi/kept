import KeptCore
import Testing
@testable import KeptData

/// Port of `PromiseOrderMigrationTest`, for what it protects in the store as the iPhone creates
/// it. Your promises (#236) lists daily habits and weekly goals by one shared `sortOrder`.
/// Android's migration from schema 9 to 10 moves every weekly goal after the active habits; the
/// iPhone store never held goals in an order of their own, so there is nothing to move. What
/// still has to hold is how the shared order is read and where a new promise goes.
///
/// Not ported, as they test the migration itself:
/// `migrate9To10_movesTheGoalsAfterTheHabits_andTouchesNothingElse` and `anEmptyDatabaseUpgrades`.
struct PromiseOrderMigrationTests {
    /// The Kotlin test's settled user as the migration leaves them: three active habits at 0, 1
    /// and 4 (one removed at 7, which does not count), and after them two active goals at 5 and
    /// 6 and a removed one at 7.
    private func settledUser() async throws -> KeptDatabase {
        let db = try KeptDatabase.inMemory()
        try await db.execute("""
            INSERT INTO habits (id, title, iconKey, proofType, targetValue, unit, sortOrder, isActive, createdAt) VALUES
                (1, 'Read', 'book', 'MANUAL', 10, 'pages', 0, 1, 1000), (2, 'Drink water', 'water', 'MANUAL', 8, 'glasses', 1, 1, 1000),
                (3, 'Walk', 'run', 'MANUAL', 20, 'min', 7, 0, 1000), (4, 'Practice guitar', 'music', 'MANUAL', 20, 'min', 4, 1, 1000);
            INSERT INTO habit_entries (id, habitId, date, progressValue, completedAt, photoPath) VALUES (1, 1, '2026-11-24', 10, 111, NULL);
            INSERT INTO weekly_goals (id, title, iconKey, daysPerWeek, isActive, createdAt, effectiveFrom, sortOrder, targetValue, unit) VALUES
                (1, 'Exercise', 'run', 4, 1, 3000, '2026-11-15', 5, 30, 'min'), (2, 'Study', 'study', 2, 1, 3500, '2026-11-16', 6, 45, 'min'),
                (3, 'Tidy room', 'tidy', 2, 0, 3500, '2026-11-16', 7, NULL, NULL);
            INSERT INTO weekly_goal_entries (id, goalId, date, completedAt) VALUES (1, 1, '2026-11-24', 6000);
            INSERT INTO day_records (date, habitsDone, habitsTotal, breaksUsed, unprotected, broken,
                writtenOff, countedForStreak, shieldConsumed, levelEnd, formId, streakEnd, finalized, weeklyDue, weeklyDone, weeklyMissed) VALUES
                ('2026-11-23', 3, 3, 0, 0, 0, 0, 1, 0, 4, 3, 12, 1, 1, 1, '');
            """)
        return db
    }

    /// The active promises in the order Your promises lists them. The cards are built here as
    /// `HabitEntity.promise()` and `WeeklyGoalEntity.promise()` build them in KeptFeatures, which
    /// this package does not see.
    private func titles(_ db: KeptDatabase) async throws -> [String] {
        let habits = try await db.habitDao().active().map {
            PromiseItem(
                id: $0.id, days: nil, title: $0.title, iconKey: $0.iconKey,
                amount: PromiseListCopy.habitAmount(photo: $0.proofType == .photo, target: $0.targetValue, unit: $0.unit), order: $0.sortOrder
            )
        }
        let goals = try await db.weeklyGoalDao().active().map {
            PromiseItem(
                id: $0.id, days: $0.daysPerWeek, title: $0.title, iconKey: $0.iconKey,
                amount: PromiseListCopy.goalAmount(title: $0.title, target: $0.targetValue, unit: $0.unit), order: $0.sortOrder
            )
        }
        return PromiseList.ordered(habits + goals).map(\.title)
    }

    @Test func anUpgradedListReadsHabitsFirstAndANewPromiseGoesAtTheEnd() async throws {
        let db = try await settledUser()
        let graph = KeptGraph(database: db, time: .fixed(at("2026-11-25", "09:00"), zone: .gmt))

        #expect(try await titles(db) == ["Read", "Drink water", "Practice guitar", "Exercise", "Study"])
        _ = try await graph.habits.addHabit(title: "Stretch", iconKey: "star", proofType: .manual, targetValue: 10, unit: "min")
        _ = try await graph.weeklyGoals.addGoal(title: "Swim", daysPerWeek: 1, targetValue: 30, unit: "min")
        #expect(try await titles(db) == ["Read", "Drink water", "Practice guitar", "Exercise", "Study", "Stretch", "Swim"])
    }
}
