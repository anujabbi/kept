import Foundation
import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// `lockUiFlow`, the `combine` behind `LockViewModel.state`. It re-reads the injected `TimeSource`
/// on every tick of `TimeSource.ticker(1_000)` (issue #15), so the window ending lifts the lock
/// on time; and a day finished in time turns the lock screen into its open state instead of
/// dismissing it (issue #127).
@MainActor
struct LockUiFlowTests {
    // The default window locks from 7:00 am to 9:00 pm.
    private let clock = TestClock(lockInstant("2026-09-16T20:59:59Z"))
    private var time: TimeSource { clock.time }

    private func lockState(done: Bool) -> LockState {
        let habit = HabitEntity(id: 1, title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "", createdAt: 0)
        let due = lockInstant("2026-09-16T21:00:00Z").toEpochMilli()
        let entry = done ? HabitEntryEntity(habitId: 1, date: "2026-09-16", progressValue: 1, completedAt: due - 60_000) : nil
        return LockState(
            settings: Settings(onboardingDone: true),
            today: TodaySummary(habits: [HabitToday(habit: habit, entry: entry, dueMillis: due)]),
            breakActiveUntil: nil,
            breaksUsedThisWeek: 0,
            userExceptions: [],
            unprotectedToday: false
        )
    }

    private func ui(_ lock: LockState, showing: Int = 0) -> LockWatch<LockUi> {
        LockWatch(lockUiFlow(lockState: lockOne(lock), sprig: lockOne(SprigState()), ticker: time.ticker(1_000), time: time, showing: showing))
    }

    @Test func theWindowEndingLiftsTheLockOnTheNextTick() async throws {
        let state = ui(lockState(done: false))
        #expect(try await state.next().mode == .locked)

        clock.advance(byMillis: 1_000)
        let lifted = try await state.next()
        #expect(lifted.mode == .dismiss)
        #expect(lifted.shouldDismiss)
    }

    @Test func aDayFinishedInTimeOpensTheLockScreenInsteadOfDismissingIt() async throws {
        let state = try await ui(lockState(done: true)).next()
        #expect(!state.lockActive)
        #expect(state.mode == .open)
        #expect(state.open)
        #expect(!state.shouldDismiss)
    }

    @Test func aStateFromAnEarlierShowingIsNeverShown() async throws {
        // Left gold, then shown again (the next day): the old state is dropped until the new
        // showing's first emission.
        let stale = LockUi(loaded: true, lock: lockState(done: true), lockActive: false, blockedStillLocked: false, showing: 0)
        #expect(stale.mode == .open)
        let shown = stale.forShowing(1)
        #expect(!shown.open)
        #expect(!shown.shouldDismiss)
        #expect(!shown.loaded)
        #expect(stale == stale.forShowing(0))

        let fresh = try await ui(lockState(done: false), showing: 1).next()
        #expect(fresh.showing == 1)
        #expect(fresh.forShowing(1).mode == .locked)
    }

    @Test func nothingIsDecidedBeforeTheFirstEmission() {
        #expect(LockUi().mode == .locked)
        #expect(!LockUi().shouldDismiss)
    }
}
