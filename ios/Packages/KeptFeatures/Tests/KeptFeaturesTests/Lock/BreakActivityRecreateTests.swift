import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// On Android this is the real `LockActivity`: "Break the lock" opens the break screen, then a
/// rotation rebuilds the activity. On iPhone the screen is rebuilt when KEPT is closed and opened
/// again; the break page must still be there and its countdown must carry on where it was, not
/// start over or drop back to the lock screen (issue #128). `TestBreakClock` stands in for the
/// clock that counts from the phone's start.
@MainActor
struct BreakActivityRecreateTests {
    private let clock = TestClock(lockInstant("2026-11-25T09:00:00Z"))
    private let breakClock = TestBreakClock()
    private let saved = MemoryBreakTimerStore()
    private let deps: Dependencies

    init() async throws {
        deps = try lockDependencies(clock)
        try await deps.prefs.updateSettings { var s = $0; s.onboardingDone = true; s.lockFromMinute = 0; s.dueMinute = 24 * 60 - 1; return s }
        _ = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
    }

    /// A Locked screen on the same saved state, as each launch of the app builds one.
    private func screen() async throws -> (vm: LockViewModel, running: Task<Void, Never>) {
        let vm = LockViewModel(deps: deps, breakTimer: breakClock.timer(saved))
        let running = Task { await vm.run() }
        try await lockAwait("the lock screen's state") { vm.state.loaded }
        return (vm, running)
    }

    private func page(_ vm: LockViewModel) -> BreakFace { BreakFace.of(state: vm.shown(vm.state), secondsLeft: vm.breakTimer.secondsLeft) }

    @Test func theCountdownCarriesOnAcrossARotation() async throws {
        let (vm, running) = try await screen()
        #expect(vm.surface == .lock)
        vm.startBreak()
        #expect(vm.surface == .breakPage)
        await breakClock.advance(20_000)
        #expect(page(vm).clock == "0:40")
        running.cancel()

        let (rebuilt, again) = try await screen()
        defer { again.cancel() }
        #expect(rebuilt.surface == .breakPage)
        #expect(page(rebuilt).clock == "0:40")
        #expect(!page(rebuilt).unlockEnabled)
        #expect(rebuilt.breakTimer.introPlayed == vm.breakTimer.introPlayed)

        await breakClock.advance(40_000)
        #expect(page(rebuilt).clock == "0:00")
        #expect(page(rebuilt).clockLabel == "You can unlock now")
        #expect(page(rebuilt).unlockEnabled)

        // "Never mind, go back" returns to the lock screen; a new break starts from a full minute.
        rebuilt.cancelBreak()
        #expect(rebuilt.surface == .lock)
        rebuilt.startBreak()
        #expect(rebuilt.surface == .breakPage)
        #expect(page(rebuilt).clock == "1:00")
    }

    /// Break, then away, then the Locked screen is asked for again a while later (a new showing).
    /// It opens on the lock screen, not on the old break at 0:00, and a break taken now waits its
    /// own minute (review of PR #141).
    @Test func aNewShowingOpensOnTheLockScreenNotAnOldBreak() async throws {
        let (vm, running) = try await screen()
        defer { running.cancel() }
        vm.startBreak()
        await breakClock.advance(70_000)
        #expect(page(vm).unlockEnabled)

        vm.onShown()
        #expect(vm.surface == .lock)
        try await lockAwait("the new showing's state") { vm.shown(vm.state).loaded }
        #expect(LockFace.of(vm.shown(vm.state)).headline == IPhoneCopy.lockedHeadline)

        vm.startBreak()
        #expect(vm.surface == .breakPage)
        #expect(page(vm).clock == "1:00")
        #expect(!page(vm).unlockEnabled)
    }

    // Not on Android, where finishing the activity throws its saved state away.

    /// The unlock closes the screen and nothing of the break is left for the next one.
    @Test func afterTheUnlockTheNextScreenStartsOnTheLockFace() async throws {
        let (vm, running) = try await screen()
        vm.startBreak()
        await breakClock.advance(60_000)
        var closed = false
        vm.breakLock {
            vm.onClosed()
            closed = true
        }
        try await lockAwait("the screen to close") { closed }
        #expect(vm.surface == .breakPage, "the page stays as it was while the screen goes")
        #expect(!vm.shown(vm.state).shouldDismiss, "the lifted lock does not close it a second time")
        running.cancel()

        let (next, again) = try await screen()
        defer { again.cancel() }
        #expect(next.surface == .lock)
        #expect(!next.breakTimer.breaking)
        try await lockAwait("the lifted lock") { next.shown(next.state).shouldDismiss }
    }
}
