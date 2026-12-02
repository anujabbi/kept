import KeptCore
import Testing
@testable import KeptData

/// Port of `HabitActionsWeeklyTest`. On a must-do day the promise is the habits and the session
/// (issue #165, story #176). What finishing a day sets off (the day's level, the "Promise kept"
/// moment left for KEPT, the shade's "All habits done", and `day_completed`) waits for whichever
/// of the two comes last, and none of it happens for a day whose session is skipped or logged
/// after the give-up time.
///
/// The real `HabitActions` and repositories on an in-memory store. Wednesday 25 November 2026
/// with "Exercise, 4 days a week" and nothing logged since Sunday: example A's must-do day. One
/// daily habit, the 7:00 am to 9:00 pm window.
///
/// `the last habit does not finish a must-do day, the session does` is not repeated here: it is
/// the first half of `HabitActionsSmokeTests.onAMustDoDayTheLastHabitDoesNotFinishTheDayTheSessionDoes`,
/// step for step.
struct HabitActionsWeeklyTests {
    /// The store as the Kotlin `setUp` leaves it, and the daily habit's id.
    private struct World {
        let store: TestStore
        let read: Int

        var actions: HabitActions { store.graph.actions }
        /// Times the shade was told the whole day is finished: the "All habits done" half.
        var shadeCalls: Int { store.dayCompletion.completed }

        func goal(_ title: String = "Exercise", days: Int = 4) async throws -> Int {
            try await store.graph.database.weeklyGoalDao().insert(
                WeeklyGoalEntity(title: title, iconKey: "run", daysPerWeek: days, createdAt: 0, effectiveFrom: "2026-11-01", sortOrder: days)
            )
        }

        func at(_ hhmm: String) { store.goTo("2026-11-25", hhmm) }

        func completed() -> [[String: DataAnalyticsValue]] { store.analytics.properties(of: "day_completed") }
        func level() async throws -> Int { try await store.graph.prefs.currentSprig().level }
        func pending() async throws -> String? { try await store.graph.prefs.currentSettings().celebrationPendingDate }

        /// Nothing a finished day sets off has happened. The reminder is not one of those things:
        /// it goes with the last habit, session or no session (see the first test below).
        func assertDayOpen(_ why: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
            #expect(completed() == [], "\(why): day_completed", sourceLocation: sourceLocation)
            #expect(try await level() == 3, "\(why): the level", sourceLocation: sourceLocation)
            #expect(try await pending() == nil, "\(why): the moment", sourceLocation: sourceLocation)
            #expect(shadeCalls == 0, "\(why): \"All habits done\"", sourceLocation: sourceLocation)
        }
    }

    private func world() async throws -> World {
        let store = try TestStore("2026-11-25", "09:00")
        try await store.graph.prefs.clearAll()
        try await store.graph.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.lockFromMinute = 7 * 60
            s.dueMinute = 21 * 60
            return s
        }
        try await store.graph.prefs.updateSprig { _ in SprigState(level: 3, streakDays: 5) }
        let read = try await store.graph.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        return World(store: store, read: read)
    }

    /// The last habit is ticked in the app while the session is unlogged (review of PR #187). The
    /// reminder has nothing left to remind about, so it goes with the tick; "All habits done"
    /// waits for the session.
    ///
    /// Android drives the real shade here. The data layer raises `onHabitsDoneDayOpen` for the
    /// reminder and `onDayCompleted` for "All habits done", which is what this asserts; what
    /// Notification Centre then shows is KeptNotify's
    /// `NotificationDayCompletionTests.onAMustDoDayTheLastHabitTakesTheReminderDownAndTheSessionAnnouncesTheDay`.
    @Test func theTickThatFinishesTheHabitsOnAMustDoDayTakesTheReminderDownAllHabitsDoneWaitsForTheSession() async throws {
        let w = try await world()
        let g = try await w.goal()
        #expect(w.store.dayCompletion.habitsDoneDayOpen == 0)

        _ = try await w.actions.complete(habitId: w.read)

        #expect(w.store.dayCompletion.habitsDoneDayOpen == 1, "the reminder is still up for a habit that is done")
        #expect(w.shadeCalls == 0, "\"All habits done\" before the session")
        #expect(w.completed() == [], "day_completed before the session")

        w.at("10:00")
        _ = try await w.actions.logWeekly(g)
        #expect(w.shadeCalls == 1, "\"All habits done\" once the session is logged")
        #expect(w.store.dayCompletion.habitsDoneDayOpen == 1)
        #expect(w.completed().count == 1)
    }

    @Test func withTheSessionLoggedFirstTheLastHabitFinishesTheDay() async throws {
        let w = try await world()
        let g = try await w.goal()
        #expect(try await w.actions.logWeekly(g))
        try await w.assertDayOpen("session logged, a habit left")

        _ = try await w.actions.complete(habitId: w.read)

        #expect(w.completed().count == 1)
        #expect(try await w.level() == 4)
        #expect(try await w.pending() == "2026-11-25")
        #expect(w.shadeCalls == 1)
    }

    @Test func withTwoMustDoGoalsTheDayWaitsForBoth() async throws {
        let w = try await world()
        let exercise = try await w.goal("Exercise", days: 4)
        let dune = try await w.goal("Read Dune", days: 5)
        _ = try await w.actions.complete(habitId: w.read)
        _ = try await w.actions.logWeekly(exercise)
        try await w.assertDayOpen("one of two sessions logged")
        _ = try await w.actions.logWeekly(dune)
        #expect(w.completed().count == 1)
        #expect(try await w.level() == 4)
    }

    @Test func undoingTheMustDoSessionOpensTheDayAgainAndTakesItsLevelBack() async throws {
        let w = try await world()
        let g = try await w.goal()
        _ = try await w.actions.complete(habitId: w.read)
        _ = try await w.actions.logWeekly(g)
        #expect(try await w.level() == 4)

        #expect(try await w.actions.undoWeekly(g))
        #expect(try await w.level() == 3)
        #expect(try await w.pending() == nil, "nothing left to celebrate")
        #expect(try await !w.actions.undoWeekly(g), "there is no session to undo twice")
        #expect(try await w.level() == 3)

        // Logged again: the day is kept again, one level, not two.
        _ = try await w.actions.logWeekly(g)
        #expect(try await w.level() == 4)
        #expect(try await w.pending() == "2026-11-25")
    }

    @Test func aSecondTapLogsNothingAndFinishesNothingTwice() async throws {
        let w = try await world()
        let g = try await w.goal()
        _ = try await w.actions.complete(habitId: w.read)
        #expect(try await w.actions.logWeekly(g))
        #expect(try await !w.actions.logWeekly(g))
        #expect(try await !w.actions.logWeekly(99), "a goal that is not there")
        #expect(w.completed().count == 1)
        #expect(w.shadeCalls == 1)
        #expect(try await w.level() == 4)
    }

    @Test func aSessionLoggedAfterTheGiveUpTimeDoesNotFinishTheDay() async throws {
        let w = try await world()
        let g = try await w.goal()
        _ = try await w.actions.complete(habitId: w.read)
        w.at("21:00")
        #expect(try await w.actions.logWeekly(g), "it is stored, and counts toward the week")
        #expect(try await w.store.graph.weeklyGoals.thisWeek().single().week.done == 1)
        try await w.assertDayOpen("the session came at the give-up time")
    }

    @Test func onADayThatIsNotAMustDoDayTheHabitsFinishItAndASessionChangesNothing() async throws {
        let w = try await world()
        // 2 a week on a Wednesday with nothing logged: 4 days left, so today can be skipped.
        let g = try await w.goal(days: 2)
        _ = try await w.actions.complete(habitId: w.read)
        #expect(w.completed().count == 1)
        #expect(try await w.level() == 4)
        #expect(try await w.pending() == "2026-11-25")

        #expect(try await w.actions.logWeekly(g))
        #expect(w.completed().count == 1, "the session is not what finished the day")
        #expect(w.shadeCalls == 1)
        #expect(try await w.actions.undoWeekly(g))
        #expect(try await w.level() == 4, "undoing it takes nothing back")
        #expect(try await w.pending() == "2026-11-25")
    }

    @Test func noHabitsTickedTheSessionAloneFinishesNothing() async throws {
        let w = try await world()
        let g = try await w.goal()
        _ = try await w.actions.logWeekly(g)
        try await w.assertDayOpen("session logged, the habit not ticked")
    }
}
