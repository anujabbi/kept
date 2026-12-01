import KeptCore
import Testing
@testable import KeptData

/// Port of `RetiredPresetMigrationTest`, for what it protects on iPhone. Android's migration from
/// schema 5 to 6 deletes the saved copies of the retired "Sleep by 11" preset (issue #163); the
/// first rollover pass after it then brings today's open day record back in line with the habits
/// that are left, so the lock stops waiting on a habit that is gone. No iPhone store holds the
/// preset, so there is nothing to migrate, but the second half is a rule of the rollover that
/// holds here too: whenever a habit goes from under an open day, the next pass makes today's
/// record agree, and touches nothing else.
///
/// Each test takes the habit away with the migration's own statement, then runs the pass the app
/// runs on its first launch after it.
///
/// Not ported, as it tests the migration itself: `migrate5To6_deletesOnlyTheExactPresetRows`.
struct RetiredPresetMigrationTests {
    // Noon, inside the default 7:00 am to 9:00 pm lock window.
    private let today = "2026-11-25"
    private let store: TestStore
    private var g: KeptGraph { store.graph }
    private var now: Instant { store.clock.now }

    init() throws {
        store = try TestStore("2026-11-25", "12:00")
    }

    private func habit(_ id: Int, _ title: String, _ unit: String, target: Int = 1, active: Bool = true, icon: String = "sleep") async throws {
        try await g.database.execute(
            "INSERT INTO habits (id, title, iconKey, proofType, targetValue, unit, sortOrder, isActive, createdAt) "
                + "VALUES (\(id), '\(title)', '\(icon)', 'MANUAL', \(target), '\(unit)', \(id), \(active ? 1 : 0), 0)"
        )
    }

    private func entry(_ id: Int, habitId: Int, date: String, completedAt: Int?) async throws {
        try await g.database.execute(
            "INSERT INTO habit_entries (id, habitId, date, progressValue, completedAt, photoPath) "
                + "VALUES (\(id), \(habitId), '\(date)', \(completedAt == nil ? 0 : 1), \(completedAt.map(String.init) ?? "NULL"), NULL)"
        )
    }

    private func day(_ date: String, done: Int, total: Int, finalized: Bool, streakEnd: Int = 0) async throws {
        try await g.database.execute(
            "INSERT INTO day_records (date, habitsDone, habitsTotal, breaksUsed, unprotected, broken, "
                + "writtenOff, countedForStreak, shieldConsumed, levelEnd, formId, streakEnd, finalized) "
                + "VALUES ('\(date)', \(done), \(total), 0, 0, 0, 0, \(finalized ? 1 : 0), 0, 4, 3, \(streakEnd), \(finalized ? 1 : 0))"
        )
    }

    /// What Android's `MIGRATION_5_6` runs.
    private func retireThePreset() async throws {
        try await g.database.execute("DELETE FROM habits WHERE title = 'Sleep by 11' AND unit = 'check-in'")
    }

    /// The real first-launch call site: `AppViewModel.onResume` runs this.
    private func firstLaunchAfterUpgrade() async throws {
        _ = try await g.rollover.runPending()
        #expect(store.recaps.summaries.isEmpty, "no day closes in these tests, so no recap")
    }

    /// A settled user: onboarded, yesterday already rolled over, a streak and a level to lose.
    private func settledUser() async throws -> SprigState {
        try await g.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.firstUseDate = LocalDate(2026, 11, 1)
            s.lockFromMinute = 7 * 60
            s.dueMinute = 21 * 60
            return s
        }
        let sprig = SprigState(
            level: 4, streakDays: 12, bestStreak: 15, shieldAvailable: false, shieldWeekKey: "2026-W48",
            lastRolloverDate: LocalDate(2026, 11, 24), wilted: false, levelGrantedDate: "2026-11-24"
        )
        try await g.prefs.updateSprig { _ in sprig }
        return sprig
    }

    private func dayRows() async throws -> [String] { try await g.database.rows("SELECT * FROM day_records ORDER BY date") }

    // --- first launch after the upgrade --------------------------------------------------------

    @Test func theLockStopsWaitingOnTheRemovedHabitAndTodaysRecordAgrees() async throws {
        let sprigBefore = try await settledUser()
        try await habit(1, "Exercise", "min", target: 30, icon: "run")
        try await habit(2, "Sleep by 11", "check-in")
        try await entry(1, habitId: 1, date: today, completedAt: now.toEpochMilli() - 3_600_000)
        try await day("2026-11-24", done: 2, total: 2, finalized: true, streakEnd: 12)
        try await day(today, done: 1, total: 2, finalized: false)
        let yesterdayBefore = try #require(try await dayRows().first)
        let before = try await g.lock.currentState()
        #expect(before.habitsIncomplete, "locked before the upgrade")
        #expect(before.isLockActiveNow(now: now, localTime: g.time.localTime()))

        try await retireThePreset()
        try await firstLaunchAfterUpgrade()

        let after = try await g.lock.currentState()
        #expect(after.today.habits.map(\.habit.title) == ["Exercise"])
        #expect(!after.habitsIncomplete, "lock off after the upgrade")
        #expect(!after.isLockActiveNow(now: now, localTime: g.time.localTime()))
        let record = try #require(try await g.database.dayRecordDao().get(today))
        #expect(record.habitsDone == 1)
        #expect(record.habitsTotal == 1)
        #expect(!record.finalized, "today is still open")
        #expect(try await dayRows().first == yesterdayBefore, "the finalized day is not touched")
        // A day written without the three weekly columns has none due, none done, no goal named.
        #expect(yesterdayBefore.hasSuffix("|0|0|"))
        #expect(try await g.prefs.currentSprig() == sprigBefore, "no level granted or revoked, streak and shield as they were")
    }

    @Test func aRemainingHabitNotYetDoneStillLocks() async throws {
        _ = try await settledUser()
        try await habit(1, "Exercise", "min", target: 30, icon: "run")
        try await habit(2, "Sleep by 11", "check-in")
        try await day(today, done: 0, total: 2, finalized: false)

        try await retireThePreset()
        try await firstLaunchAfterUpgrade()

        let after = try await g.lock.currentState()
        #expect(after.habitsIncomplete)
        let record = try #require(try await g.database.dayRecordDao().get(today))
        #expect(record.habitsDone == 0)
        #expect(record.habitsTotal == 1)
    }

    @Test func aUserWhoseOnlyHabitWasThePresetEndsWithNoHabitsAndNoLock() async throws {
        let sprigBefore = try await settledUser()
        try await habit(1, "Sleep by 11", "check-in")
        try await day(today, done: 0, total: 1, finalized: false)
        #expect(try await g.lock.currentState().habitsIncomplete)

        try await retireThePreset()
        try await firstLaunchAfterUpgrade()

        let after = try await g.lock.currentState()
        #expect(after.today.total == 0)
        #expect(!after.habitsIncomplete)
        #expect(!after.isLockActiveNow(now: now, localTime: g.time.localTime()))
        let record = try #require(try await g.database.dayRecordDao().get(today))
        #expect(record.habitsDone == 0)
        #expect(record.habitsTotal == 0)
        #expect(try await g.prefs.currentSprig() == sprigBefore)
        // The add-a-habit path still saves.
        let id = try await g.habits.addHabitWithinLimit(title: "Drink water", iconKey: "water", proofType: .manual, targetValue: 8, unit: "glasses")
        #expect(try await g.database.habitDao().active().map(\.title) == ["Drink water"])
        #expect(id != nil)
    }
}
