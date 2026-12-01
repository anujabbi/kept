import KeptCore
import Testing
@testable import KeptData

/// A tick, an undo and a tick again through `HabitActions`, and a must-do day, where the habits
/// are half of the promise. Wednesday 25 November 2026, the 7:00 am to 9:00 pm window.
struct HabitActionsSmokeTests {
    private func store(_ hhmm: String = "09:00") async throws -> (TestStore, read: Int) {
        let store = try TestStore("2026-11-25", hhmm)
        try await store.graph.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            return s
        }
        try await store.graph.prefs.updateSprig { _ in SprigState(level: 3, streakDays: 5) }
        let read = try await store.graph.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        return (store, read)
    }

    /// "Exercise, 4 days a week", set on 1 November, nothing logged since Sunday: today is a must-do day.
    private func mustDoGoal(_ store: TestStore, title: String = "Exercise", days: Int = 4) async throws -> Int {
        try await store.graph.database.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: title, iconKey: "run", daysPerWeek: days, createdAt: 0, effectiveFrom: "2026-11-01", sortOrder: days)
        )
    }

    private func level(_ store: TestStore) async throws -> Int { try await store.graph.prefs.currentSprig().level }
    private func pending(_ store: TestStore) async throws -> String? { try await store.graph.prefs.currentSettings().celebrationPendingDate }

    @Test func tickUndoTick() async throws {
        let (store, read) = try await store()
        let actions = store.graph.actions

        let event = try #require(try await actions.complete(habitId: read))
        #expect(event.allDoneNow && event.beforeDue && event.habitCount == 1 && event.minutesBeforeDue == 720)
        #expect(try await level(store) == 4)
        #expect(try await store.graph.prefs.currentSprig().levelGrantedDate == "2026-11-25")
        #expect(try await pending(store) == "2026-11-25")
        #expect(store.dayCompletion.completed == 1)
        #expect(store.analytics.events == ["habit_completed", "day_completed"])
        #expect(store.analytics.properties(of: "habit_completed") == [["before_due": .bool(true), "minutes_after_lock_start": .int(120), "source": .string("app")]])
        #expect(store.analytics.properties(of: "day_completed") == [["habit_count": .int(1), "minutes_before_due": .int(720)]])
        #expect(try await store.graph.days.get(LocalDate(2026, 11, 25)) == DayRecordEntity(date: "2026-11-25", habitsDone: 1, habitsTotal: 1))
        // Ticked twice: once.
        #expect(try await actions.complete(habitId: read, source: .notification) == nil)
        #expect(try await level(store) == 4)

        let undone = try #require(try await actions.undo(read))
        #expect(undone.habit.id == read)
        #expect(try await level(store) == 3)
        #expect(try await pending(store) == nil)
        #expect(try await store.graph.habits.today().done == 0)
        #expect(try await store.graph.days.get(LocalDate(2026, 11, 25))?.habitsDone == 0)
        #expect(try await actions.undo(read) == nil)
        #expect(store.analytics.events == ["habit_completed", "day_completed", "habit_completion_undone"])
        // The row stays, with no completion time.
        let entry = try #require(try await store.graph.database.habitEntryDao().forHabitOnDate(habitId: read, date: "2026-11-25"))
        #expect(entry.completedAt == nil && entry.progressValue == 0)

        store.goTo("2026-11-25", "10:30")
        _ = try await actions.complete(habitId: read, photoPath: "proof_1.jpg", source: .notification)
        #expect(try await level(store) == 4)
        #expect(try await pending(store) == "2026-11-25")
        #expect(store.dayCompletion.completed == 2)
        #expect(store.analytics.properties(of: "habit_completed").last?["source"] == .string("notification"))
        let again = try #require(try await store.graph.database.habitEntryDao().forHabitOnDate(habitId: read, date: "2026-11-25"))
        #expect(again.id == entry.id && again.completedAt == store.clock.now.toEpochMilli() && again.photoPath == "proof_1.jpg")
    }

    @Test func theMomentPlaysOncePerDayAcrossTheLockedScreenAndHome() async throws {
        let (store, read) = try await store("12:00")
        let actions = store.graph.actions

        // Finished on the Locked screen, which takes the moment and plays it: nothing waits for Home.
        _ = try await actions.complete(habitId: read, momentShown: true)
        #expect(try await pending(store) == nil)
        #expect(try await actions.claimMoment())
        #expect(try await store.graph.prefs.currentSettings().celebrationShownDate == "2026-11-25")
        #expect(try await !actions.claimMoment())

        // Undone and finished again on Home: already played today.
        _ = try await actions.undo(read)
        _ = try await actions.complete(habitId: read)
        #expect(try await pending(store) == nil)
        #expect(store.dayCompletion.completed == 2)

        // The next day it plays again.
        store.goTo("2026-11-26", "12:00")
        #expect(try await actions.claimMoment())
    }

    @Test func aDayFinishedAfterTheGiveUpTimeLeavesNothingToCelebrate() async throws {
        let (store, read) = try await store("21:00")
        let event = try #require(try await store.graph.actions.complete(habitId: read))
        #expect(event.allDoneNow && !event.beforeDue && event.minutesBeforeDue == 0)
        #expect(try await pending(store) == nil)
        #expect(try await level(store) == 3)
        #expect(store.dayCompletion.completed == 0 && store.dayCompletion.habitsDoneDayOpen == 0)
        let today = try await store.graph.habits.today()
        #expect(today.allDone && !today.allDoneOnTime && today.anyLate)
    }

    @Test func onAMustDoDayTheLastHabitDoesNotFinishTheDayTheSessionDoes() async throws {
        let (store, read) = try await store()
        let actions = store.graph.actions
        let goal = try await mustDoGoal(store)

        let event = try #require(try await actions.complete(habitId: read))
        #expect(event.allDoneNow && event.beforeDue)
        #expect(store.analytics.properties(of: "day_completed").isEmpty)
        #expect(try await level(store) == 3)
        #expect(try await pending(store) == nil)
        #expect(store.dayCompletion.completed == 0)
        // The reminder is about the habits, so it comes down with the last of them.
        #expect(store.dayCompletion.habitsDoneDayOpen == 1)

        store.goTo("2026-11-25", "10:00")
        #expect(try await actions.logWeekly(goal))
        #expect(store.analytics.properties(of: "day_completed") == [["habit_count": .int(1), "minutes_before_due": .int(660)]])
        #expect(try await level(store) == 4)
        #expect(try await pending(store) == "2026-11-25")
        #expect(store.dayCompletion.completed == 1)

        // A second tap, or a goal that is not there, logs nothing and finishes nothing twice.
        #expect(try await !actions.logWeekly(goal))
        #expect(try await !actions.logWeekly(99))
        #expect(store.dayCompletion.completed == 1)

        // Undoing the session opens the day again and takes its level back, once.
        #expect(try await actions.undoWeekly(goal))
        #expect(try await level(store) == 3)
        #expect(try await pending(store) == nil)
        #expect(try await !actions.undoWeekly(goal))
        #expect(try await level(store) == 3)
        #expect(try await actions.logWeekly(goal))
        #expect(try await level(store) == 4)
    }

    @Test func withTwoMustDoGoalsTheDayWaitsForBothAndALateSessionFinishesNothing() async throws {
        let (store, read) = try await store()
        let actions = store.graph.actions
        let exercise = try await mustDoGoal(store, title: "Exercise", days: 4)
        let dune = try await mustDoGoal(store, title: "Read Dune", days: 5)

        #expect(try await actions.logWeekly(exercise))
        _ = try await actions.complete(habitId: read)
        #expect(store.dayCompletion.completed == 0)
        store.goTo("2026-11-25", "21:00")
        #expect(try await actions.logWeekly(dune))  // stored, and counts toward the week
        #expect(try await store.graph.weeklyGoals.thisWeek().map(\.week.done) == [1, 1])
        #expect(store.dayCompletion.completed == 0)
        #expect(try await level(store) == 3)
        #expect(try await pending(store) == nil)
    }

    @Test func onADayThatIsNotAMustDoDayASessionChangesNothing() async throws {
        let (store, read) = try await store()
        let actions = store.graph.actions
        // 2 a week on a Wednesday with nothing logged: 4 days left, so today can be skipped.
        let goal = try await mustDoGoal(store, days: 2)
        _ = try await actions.complete(habitId: read)
        #expect(store.dayCompletion.completed == 1)
        #expect(try await level(store) == 4)

        #expect(try await actions.logWeekly(goal))
        #expect(store.dayCompletion.completed == 1)
        #expect(try await actions.undoWeekly(goal))
        #expect(try await level(store) == 4)
        #expect(try await pending(store) == "2026-11-25")
    }

    /// The Locked screen goes away, and its task with it, the moment the lock lifts.
    @Test func aTickRunsToItsEndWhenItsCallerIsCancelled() async throws {
        let (store, read) = try await store()
        let actions = store.graph.actions
        let caller = Task { try await actions.complete(habitId: read) }
        caller.cancel()
        _ = try? await caller.value
        // Whatever the caller saw, the tick, the level and the day's follow-up all happened, once.
        #expect(try await store.graph.habits.today().allDoneOnTime)
        #expect(try await level(store) == 4)
        let deadline = ContinuousClock.now + .seconds(5)
        while store.dayCompletion.completed == 0 && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
        #expect(store.dayCompletion.completed == 1)
        #expect(store.analytics.events == ["habit_completed", "day_completed"])
    }

    @Test func ticksAtTheSameMomentFinishTheDayOnce() async throws {
        let (store, read) = try await store()
        let actions = store.graph.actions
        let goal = try await mustDoGoal(store)
        async let ticked = actions.complete(habitId: read)
        async let logged = actions.logWeekly(goal)
        _ = try await (ticked, logged)
        #expect(store.dayCompletion.completed == 1)
        #expect(store.analytics.properties(of: "day_completed").count == 1)
        #expect(try await level(store) == 4)
    }
}
