import KeptCore
import Testing
@testable import KeptData

/// Port of `HabitActionsCelebrationTest`. A day finished on the lock screen gets its "Promise
/// kept" moment there, so it must not leave a celebration pending for KEPT as well; a day finished
/// in KEPT still does (issue #9, #127). The moment plays once per day across both (issue #130).
/// The real repositories and preferences on an in-memory store.
///
/// `the moment plays once per day across the lock screen and KEPT` is not repeated here:
/// `HabitActionsSmokeTests.theMomentPlaysOncePerDayAcrossTheLockedScreenAndHome` is that case,
/// step for step.
struct HabitActionsCelebrationTests {
    /// Noon, inside the default 7:00 am to 9:00 pm window, so every tick is on time.
    private func store(dueMinute: Int) async throws -> TestStore {
        let store = try TestStore("2026-11-25", "12:00")
        try await store.graph.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.celebrationPendingDate = nil
            s.celebrationShownDate = nil
            s.dueMinute = dueMinute
            return s
        }
        return store
    }

    private func pending(_ store: TestStore) async throws -> String? {
        try await store.graph.prefs.currentSettings().celebrationPendingDate
    }

    @Test func finishingOnTheLockScreenLeavesNoCelebrationPendingFinishingInKEPTDoes() async throws {
        let store = try await store(dueMinute: 21 * 60)
        let habits = store.graph.habits
        let actions = store.graph.actions
        let a = try await habits.addHabit(title: "Exercise", iconKey: "run", proofType: .manual, targetValue: 30, unit: "min")
        let b = try await habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")

        // Finished in KEPT: the moment waits for Home (issue #9).
        _ = try await actions.complete(habitId: a)
        _ = try await actions.complete(habitId: b)
        #expect(try await pending(store) == "2026-11-25")

        // Undone, then finished on the lock screen, which plays the moment itself.
        _ = try await actions.undo(b)
        #expect(try await pending(store) == nil)
        _ = try await actions.complete(habitId: b, momentShown: true)
        #expect(try await pending(store) == nil, "the lock screen plays today's moment itself")
        #expect(store.dayCompletion.completed == 2, "the day still counts as finished both times")

        // A tick on the lock screen that does not finish the day changes nothing either way.
        _ = try await actions.undo(b)
        _ = try await actions.undo(a)
        _ = try await actions.complete(habitId: a, momentShown: true)
        #expect(try await pending(store) == nil)
    }

    @Test func aDayFinishedAfterTheGiveUpTimeLeavesNothingToCelebrate() async throws {
        let store = try await store(dueMinute: 11 * 60)
        let a = try await store.graph.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        let event = try #require(try await store.graph.actions.complete(habitId: a))
        #expect(event.allDoneNow)
        #expect(!event.beforeDue, "noon is after the 11:00 am give-up time")
        #expect(try await pending(store) == nil)
        #expect(store.dayCompletion.completed == 0, "not a finished day")
    }
}
