import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// On Android this is the real `LockActivity` raised again over another app and then rebuilt by a
/// rotation. An iPhone has no rotation here and the screen covers no app; what is left to protect
/// is the same thing in the Locked screen's terms: shown again (a new showing), it shows today's
/// habits and not a blank stale-guarded state; a view model built anew on the same store shows
/// the same; and it still gets out of the way when the lock lifts.
@MainActor
struct LockActivityRecreateTests {
    private let clock = TestClock(lockInstant("2026-11-25T09:00:00Z"))
    private let deps: Dependencies

    init() async throws {
        deps = try lockDependencies(clock)
        // A window open all day, with one habit undone, so the lock is on whatever the time.
        try await deps.prefs.updateSettings { var s = $0; s.onboardingDone = true; s.lockFromMinute = 0; s.dueMinute = 24 * 60 - 1; return s }
        _ = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
    }

    private func viewModel() -> LockViewModel { LockViewModel(deps: deps, breakTimer: TestBreakClock().timer(MemoryBreakTimerStore())) }

    @Test func aRecreatedLockScreenStillShowsTodayAndStillDismisses() async throws {
        let vm = viewModel()
        let running = Task { await vm.run() }
        defer { running.cancel() }
        try await lockAwait("today's habits") { vm.shown(vm.state).loaded }
        #expect(LockFace.of(vm.shown(vm.state)).rows.map(\.tag) == ["lock_habit_1"])

        // Asked for again while it is up: a new showing. The last state is dropped at once…
        vm.onShown()
        #expect(vm.showing == 1)
        #expect(!vm.shown(vm.state).loaded, "the earlier showing's state is still shown")
        // …and today's arrives for the new one.
        try await lockAwait("the new showing's state") { vm.shown(vm.state).loaded }
        let face = LockFace.of(vm.shown(vm.state))
        #expect(face.rows.map(\.tag) == ["lock_habit_1"])
        #expect(face.headline == IPhoneCopy.lockedHeadline)
        #expect(face.count == "0 of 1")

        // The screen is built again from nothing (the app was closed): the same day shows.
        let rebuilt = viewModel()
        let again = Task { await rebuilt.run() }
        defer { again.cancel() }
        try await lockAwait("the rebuilt screen's state") { rebuilt.shown(rebuilt.state).loaded }
        #expect(LockFace.of(rebuilt.shown(rebuilt.state)).count == "0 of 1")
        #expect(!rebuilt.shown(rebuilt.state).shouldDismiss)

        // The lock lifts (a break taken elsewhere): both get out of the way.
        _ = try await deps.lock.breakLock()
        try await lockAwait("the screen to get out of the way") { vm.shown(vm.state).shouldDismiss && rebuilt.shown(rebuilt.state).shouldDismiss }
    }
}
