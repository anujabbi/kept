import KeptCore
import os
import Testing
@testable import KeptData

/// Port of `ApplicationScopeDrainTest`, for what it protects on iPhone.
///
/// Android runs a tick's work on its application scope so it outlives the screen that asked for it
/// (issue #9), and `drainAndCancel`, which that file tests, is how its test suite waits for such
/// work. Here there is no scope to drain: `HabitActions` and `RolloverRunner` shield each call, so
/// one that has started runs to its end when its caller's task is cancelled. These pin that down
/// with the caller cancelled while the work is in flight. (A caller cancelled before the work
/// starts is `HabitActionsSmokeTests.aTickRunsToItsEndWhenItsCallerIsCancelled`.)
///
/// Not ported, as they test the Android helper and nothing of the app:
/// `work_that_never_ends_fails_the_test_and_is_cancelled` (the helper's timeout) and
/// `an_idle_scope_returns_at_once`. Each test here builds its own in-memory store, so no work can
/// land in the next test and nothing has to be drained.
struct ApplicationScopeDrainTests {
    /// Opened once; whoever waits before that waits until it is. The Kotlin test's `CompletableDeferred<Unit>`.
    private final class Gate: Sendable {
        private struct State {
            var open = false
            var waiters: [CheckedContinuation<Void, Never>] = []
        }

        private let state = OSAllocatedUnfairLock(initialState: State())

        func open() {
            let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>] in
                state.open = true
                defer { state.waiters = [] }
                return state.waiters
            }
            for waiter in waiters { waiter.resume() }
        }

        /// Not ended by cancellation: a cancelled waiter must still be seen to get through.
        func wait() async {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let isOpen = state.withLock { state -> Bool in
                    if !state.open { state.waiters.append(continuation) }
                    return state.open
                }
                if isOpen { continuation.resume() }
            }
        }
    }

    /// Follow-up work that is held at a gate, then writes to the store, as the notification layer
    /// reads and writes it. A write made from a cancelled task fails, so `finished` only counts
    /// work that was not cut off.
    private final class HeldWork: DayCompletionReactor, RecapNotifier {
        let started = Gate()
        let release = Gate()
        private let prefs: KeptPreferences
        private let counts = OSAllocatedUnfairLock(initialState: (finished: 0, cancelled: 0))

        init(_ database: KeptDatabase) {
            prefs = KeptPreferences(database: database)
        }

        var finished: Int { counts.withLock { $0.finished } }
        /// Times the work found its own task cancelled.
        var cancelled: Int { counts.withLock { $0.cancelled } }

        private func work(goalId: Int) async throws {
            started.open()
            await release.wait()
            if Task.isCancelled { counts.withLock { $0.cancelled += 1 } }
            try await prefs.markMustDoNotified(goalId: goalId, date: "written-by-the-follow-up")
            counts.withLock { $0.finished += 1 }
        }

        func onDayCompleted() async throws { try await work(goalId: 1) }

        func showRecap(summary: RolloverEngine.DaySummary, unlocks: [RolloverEngine.Unlock]) async {
            try? await work(goalId: 2)
        }
    }

    private func graph(_ hhmm: String) async throws -> (TestClock, KeptGraph, HeldWork, AnalyticsRecorder, read: Int) {
        let clock = TestClock(at("2026-11-25", hhmm))
        let database = try KeptDatabase.inMemory()
        let held = HeldWork(database)
        let analytics = AnalyticsRecorder()
        let graph = KeptGraph(database: database, time: clock.time, analytics: analytics, dayCompletion: held, recap: held)
        try await graph.prefs.updateSettings { stored in
            var s = stored
            s.onboardingDone = true
            s.firstUseDate = LocalDate(2026, 11, 1)
            return s
        }
        try await graph.prefs.updateSprig { _ in
            SprigState(level: 3, streakDays: 5, bestStreak: 5, shieldAvailable: false, shieldWeekKey: "2026-W48", lastRolloverDate: LocalDate(2026, 11, 24))
        }
        let read = try await graph.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        return (clock, graph, held, analytics, read)
    }

    /// The Locked screen ticks the last habit and then claims the moment to play it; the lock
    /// lifts with that tick, the screen goes, and its task is cancelled while the tick's follow-up
    /// is still in flight. The tick, its follow-up and the claim that comes after all land.
    @Test func waitsForWorkInFlightBeforeReturning() async throws {
        let (_, graph, held, analytics, read) = try await graph("09:00")
        let actions = graph.actions

        let screen = Task { () -> Bool in
            _ = try await actions.complete(habitId: read, momentShown: true)
            return try await actions.claimMoment()
        }
        // Stands in for the claim: still suspended when the screen is gone.
        await held.started.wait()
        screen.cancel()
        #expect(held.finished == 0)
        held.release.open()
        let claimed = try await screen.value

        #expect(held.finished == 1, "the write landed before the call returned")
        #expect(held.cancelled == 0, "the follow-up was not cancelled with the screen")
        #expect(try await graph.prefs.mustDoNotified() == [1: "written-by-the-follow-up"])
        #expect(try await graph.habits.today().allDoneOnTime)
        #expect(try await graph.prefs.currentSprig().level == 4)
        #expect(analytics.events == ["habit_completed", "day_completed"])
        // The claim was made from a task already cancelled, and is stored all the same.
        #expect(claimed)
        #expect(try await graph.prefs.currentSettings().celebrationShownDate == "2026-11-25")
        #expect(try await !actions.claimMoment(), "claimed once")
    }

    /// Work a call starts as it finishes: a rollover that has closed its days then hands the recap
    /// over. That still happens when the caller is gone by then, so a day is never closed without
    /// its recap.
    @Test func waitsForWorkLaunchedByWorkThatIsFinishing() async throws {
        let (clock, graph, held, analytics, read) = try await graph("09:00")
        _ = try await graph.habits.markDone(habitId: read)

        // Thursday, just after midnight: Wednesday is closed, and its recap is held at the gate.
        clock.now = at("2026-11-26", "00:05")
        let rollover = graph.rollover
        let caller = Task { try await rollover.runPending() }
        await held.started.wait()
        caller.cancel()
        #expect(held.finished == 0)
        held.release.open()
        let outputs = try await caller.value

        #expect(outputs.map(\.summary.date) == [LocalDate(2026, 11, 25)])
        #expect(held.finished == 1, "the recap was handed over")
        #expect(held.cancelled == 0)
        #expect(try await graph.prefs.mustDoNotified() == [2: "written-by-the-follow-up"])
        let day = try #require(try await graph.database.dayRecordDao().get("2026-11-25"))
        #expect(day.finalized && day.countedForStreak)
        #expect(try await graph.prefs.currentSprig().streakDays == 6)
        #expect(try await graph.prefs.currentSettings().pendingRecapDate == "2026-11-25")
        #expect(analytics.events == ["rollover"])
        // A second pass, asked for by a caller that is already cancelled, finds nothing left to do.
        let late = Task { try await rollover.runPending() }
        late.cancel()
        #expect(try await late.value == [])
        #expect(held.finished == 1)
    }
}
