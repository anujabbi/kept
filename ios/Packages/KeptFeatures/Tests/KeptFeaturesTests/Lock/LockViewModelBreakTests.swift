import KeptAnalytics
import KeptCore
import KeptData
import os
import Testing
@testable import KeptFeatures

/// `LockViewModel`'s break: what it reports and when (once per break, not each time the screen is
/// built), and that a new showing of the lock screen never opens on a break left over from an
/// earlier one (review of PR #141). Real repositories on an in-memory store; a recording
/// `Analytics`; `TestBreakClock` stands in for the clock that counts from the phone's start.
@MainActor
struct LockViewModelBreakTests {
    private let analytics = LockRecorder()
    private let breakClock = TestBreakClock()
    private let deps: Dependencies

    init() async throws {
        deps = try lockDependencies(TestClock(lockInstant("2026-11-25T09:00:00Z")), analytics)
        try await deps.prefs.updateSettings { var s = $0; s.onboardingDone = true; s.lockFromMinute = 0; s.dueMinute = 24 * 60 - 1; return s }
        _ = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
    }

    private func viewModel(_ saved: any BreakTimerStore) -> LockViewModel {
        LockViewModel(deps: deps, breakTimer: breakClock.timer(saved))
    }

    private func waitSeconds(_ s: Int) async { await breakClock.advance(s * 1_000) }

    @Test func breakStartedIsReportedOncePerBreakNotPerRecreation() {
        let saved = MemoryBreakTimerStore()
        let vm = viewModel(saved)
        vm.startBreak()
        vm.startBreak()
        #expect(analytics.count("lock_break_started") == 1)
        #expect(analytics.count("screen:\(Screens.break)") == 1)

        // The app was closed and opened again: a new view model on the same saved state.
        let rebuilt = viewModel(saved)
        #expect(rebuilt.breakTimer.breaking)
        rebuilt.startBreak()
        #expect(analytics.count("lock_break_started") == 1)
        #expect(analytics.count("screen:\(Screens.break)") == 1)

        rebuilt.cancelBreak()
        #expect(analytics.count("lock_break_cancelled") == 1)
        #expect(!rebuilt.breakTimer.breaking)
    }

    @Test func confirmingReportsHowLongTheScreenWasOpen() async throws {
        let vm = viewModel(MemoryBreakTimerStore())
        vm.startBreak()
        await waitSeconds(65)
        #expect(vm.breakTimer.secondsLeft == 0)
        var done = false
        vm.breakLock { done = true }
        try await lockAwait("breakLock to finish") { done }
        #expect(done, "breakLock finished")
        let broken = try #require(analytics.events.filter { $0.name == "lock_broken" }.first)
        #expect(analytics.count("lock_broken") == 1)
        guard case let .int(waited)? = broken.properties["seconds_waited"] else {
            Issue.record("seconds_waited is \(String(describing: broken.properties["seconds_waited"]))")
            return
        }
        #expect(waited >= 60, "seconds_waited \(waited)")
        // What the break did to the store.
        #expect(try await deps.lock.currentState().breakActiveUntil != nil)
        #expect(try await deps.sprig.current().wilted)
    }

    @Test func aNewShowingNeverOpensOnAnOldBreak() async {
        let saved = MemoryBreakTimerStore()
        let vm = viewModel(saved)
        vm.startBreak()
        vm.breakTimer.markIntroPlayed()
        await waitSeconds(70)
        #expect(vm.breakTimer.secondsLeft == 0)

        // Away, then the Locked screen is asked for again.
        vm.onShown()
        #expect(!vm.breakTimer.breaking, "the new showing opens on the break")
        #expect(analytics.count("lock_break_cancelled") == 0, "closing a stale break is not the user's cancel")
        #expect(!viewModel(saved).breakTimer.breaking, "the reset is saved too")

        vm.startBreak()
        #expect(vm.breakTimer.secondsLeft == 60)
        #expect(!vm.breakTimer.introPlayed, "the rise plays for the new break")
        #expect(analytics.count("lock_break_started") == 2)
    }

    // Not in `LockViewModelBreakTest.kt`: what the iPhone screen adds.

    /// The shell brings the shields in line once the break is stored, before the screen closes.
    @Test func breakingTheLockRefreshesTheShieldsBeforeItCloses() async throws {
        let enforcer = CountingEnforcer()
        var withLock = deps
        withLock.lockControl = enforcer
        let vm = LockViewModel(deps: withLock, breakTimer: breakClock.timer(MemoryBreakTimerStore()))
        vm.startBreak()
        await waitSeconds(60)
        var refreshedWhenClosed = -1
        vm.breakLock { refreshedWhenClosed = enforcer.refreshes }
        try await lockAwait("the screen to close") { refreshedWhenClosed >= 0 }
        #expect(refreshedWhenClosed == 1)
    }

    /// Closing the screen ends its break without a word, as finishing the activity does on Android.
    @Test func closingTheScreenDropsItsBreakSilently() async {
        let saved = MemoryBreakTimerStore()
        let vm = viewModel(saved)
        vm.startBreak()
        await waitSeconds(20)
        vm.onClosed()
        #expect(vm.breakTimer.breaking, "the page stays until the screen is gone")
        #expect(!viewModel(saved).breakTimer.breaking, "the next showing starts on the lock screen")
        #expect(analytics.count("lock_break_cancelled") == 0)
    }
}

/// Counts how often the shields were asked to follow the store.
final class CountingEnforcer: LockEnforcing {
    private let count = OSAllocatedUnfairLock(initialState: 0)

    var refreshes: Int { count.withLock { $0 } }

    func refresh() async { count.withLock { $0 += 1 } }
}
