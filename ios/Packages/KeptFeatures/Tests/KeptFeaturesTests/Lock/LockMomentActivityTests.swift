import CoreGraphics
import KeptAnalytics
import KeptCore
import KeptData
import Observation
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Every surface the Locked screen showed, in order, read each time something it draws from changes.
@MainActor
final class SurfaceLog {
    private(set) var seen: [LockedSurface] = []
    private(set) var opened = false
    private let vm: LockViewModel

    init(_ vm: LockViewModel) {
        self.vm = vm
        watch()
    }

    private func watch() {
        let (surface, open) = withObservationTracking {
            (vm.surface, vm.shown(vm.state).open)
        } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
        seen.append(surface)
        if open && surface == .lock { opened = true }
    }
}

/// The lock-screen path of "Promise kept" (issue #130), on the real view model and store. Ticking
/// the last habit in time plays the full-screen moment inside the Locked screen; it is not played
/// twice; tapping carries on to the gold open state with "Done"; and KEPT, opened later the same
/// day, does not show it a second time. A day finished in KEPT still shows it there.
///
/// Goldens: `app/src/test/screenshots/lock_celebrate_*`, at 412 × 915 and 360 × 640.
@MainActor
struct LockMomentActivityTests {
    private let clock = TestClock(lockInstant("2026-11-25T09:00:00Z"))
    private let analytics = LockRecorder()
    private let deps: Dependencies
    private let habitId: Int

    init() async throws {
        deps = try lockDependencies(clock, analytics)
        // A window open all day, with one habit undone, so the lock is on whatever the time.
        try await deps.prefs.updateSettings { var s = $0; s.onboardingDone = true; s.lockFromMinute = 0; s.dueMinute = 24 * 60 - 1; return s }
        habitId = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
    }

    private var today: String { deps.time.todayKey() }

    /// The Locked screen's view model, following the store as the screen's `.task` has it do.
    private func show() async throws -> (vm: LockViewModel, running: Task<Void, Never>) {
        let vm = LockViewModel(deps: deps, breakTimer: TestBreakClock().timer(MemoryBreakTimerStore()))
        let running = Task { await vm.run() }
        try await lockAwait("the lock screen's state") { vm.state.loaded && vm.state.remaining == 1 }
        #expect(vm.surface == .lock)
        return (vm, running)
    }

    /// Ticks the last habit on the lock screen and waits for the moment. With `waitForClaim` it
    /// also waits until the claim is stored: the moment stands in as soon as the tick is made,
    /// before `celebrationShownDate` is written.
    private func finishOnTheLockScreen(waitForClaim: Bool = true) async throws -> (vm: LockViewModel, running: Task<Void, Never>) {
        let shown = try await show()
        shown.vm.complete(habitId)
        #expect(shown.vm.finishing, "the moment stands in from the tap")
        try await lockAwait("the moment") { shown.vm.surface == .moment }
        if waitForClaim {
            try await lockAwait("the claim") { try await deps.prefs.currentSettings().celebrationShownDate == today }
        }
        return shown
    }

    private func playsOnTheLockScreen(_ fontScale: Double, size: String) async throws {
        let (vm, running) = try await finishOnTheLockScreen()
        defer { running.cancel() }
        let s = vm.shown(vm.state)
        let day = CelebrationCopy.streakDay(s.sprig.streakDays)
        #expect(CelebrationCopy.headline == "Promise kept.")
        #expect(CelebrationCopy.line(day) == "Day 1 of your streak. Apps are open.")
        let moment = try LockShots.against("lock_celebrate\(size)_font\(fontScale)") {
            PromiseKeptMoment(form: s.sprig.form, streakDays: s.sprig.streakDays, onCarryOn: {})
        }
        #expect(moment.share < (fontScale > 1 ? 0.02 : 0.012), "the moment is \(moment.share * 100)% apart from its golden")
        #expect(try await deps.prefs.currentSettings().celebrationShownDate == today, "the lock screen took today's moment")
        #expect(try await deps.prefs.currentSettings().celebrationPendingDate == nil, "nothing left pending for KEPT")
        try await lockAwait("the moment to be reported") { analytics.count("screen:\(Screens.celebration)") == 1 }

        // The screen is built again: the moment is still up, and its motion is not played again.
        #expect(vm.momentIntroPending)
        vm.momentIntroStarted()
        #expect(!vm.momentIntroPending, "played once")
        #expect(vm.surface == .moment)

        // Tap to carry on: the gold open state.
        vm.carryOn()
        #expect(vm.surface == .lock, "gone")
        let open = vm.shown(vm.state)
        let face = LockFace.of(open)
        #expect(face.footer == .open("Done"))
        #expect(face.headline == "Apps are open.")
        if fontScale == 1 { try LockScreenshotTests.check("lock_celebrate\(size)_then_open_font1.0", open) }
    }

    @Test(arguments: ["", "_360"])
    func finishedOnTheLockScreenThePromiseKeptMomentPlaysThereThenTheOpenState(size: String) async throws {
        try await playsOnTheLockScreen(1, size: size)
    }

    @Test(arguments: ["", "_360"])
    func atFont2(size: String) async throws {
        try await playsOnTheLockScreen(2, size: size)
    }

    /// Ticks the last habit and checks at every change, until the open state has shown and
    /// settled, that the "Promise kept" moment never appears, not even while the tick is in
    /// flight (review of PR #144).
    private func tickAndNeverCelebrate(_ vm: LockViewModel, _ what: String) async throws {
        let log = SurfaceLog(vm)
        vm.complete(habitId)
        try await lockAwait("\(what): the open state") { log.opened }
        try await Task.sleep(for: .milliseconds(150))
        #expect(!log.seen.contains(.moment), "\(what): the moment showed")
        #expect(!vm.finishing && !vm.moment)
        #expect(LockFace.of(vm.shown(vm.state)).footer == .open("Done"))
    }

    @Test func finishedAgainOnTheLockScreenAfterAnUndoDoesNotCelebrateAgain() async throws {
        // Carry on, undo and tick again without waiting for the first claim to be stored.
        let (vm, running) = try await finishOnTheLockScreen(waitForClaim: false)
        defer { running.cancel() }
        vm.carryOn()
        try await lockAwait("the open state") { vm.surface == .lock && vm.shown(vm.state).open }
        // Hold to undo in the open state: back to locked.
        vm.undo(habitId)
        try await lockAwait("the locked state") { !vm.shown(vm.state).open && vm.state.remaining == 1 }
        #expect(LockFace.of(vm.shown(vm.state)).headline == IPhoneCopy.lockedHeadline)
        try await tickAndNeverCelebrate(vm, "re-finished on the lock screen")
    }

    @Test func aDayCelebratedInKeptThenUndoneDoesNotCelebrateOnTheLockScreen() async throws {
        _ = try await deps.actions.complete(habitId: habitId)
        #expect(try await deps.actions.claimMoment(), "KEPT showed it")
        _ = try await deps.actions.undo(habitId)
        let (vm, running) = try await show()
        defer { running.cancel() }
        try await tickAndNeverCelebrate(vm, "celebrated in KEPT, finished on the lock screen")
    }

    @Test func keptDoesNotShowItAgainTheSameDay() async throws {
        let (_, running) = try await finishOnTheLockScreen()
        running.cancel()
        // What Home asks before it shows the moment.
        let settings = try await deps.prefs.currentSettings()
        let finished = try await deps.habits.today().allDoneOnTime
        #expect(finished)
        #expect(!MomentRules.dueInKept(pendingDate: settings.celebrationPendingDate, shownDate: settings.celebrationShownDate, today: today, allDoneOnTime: finished), "a second showing in KEPT")
    }

    @Test func aDayFinishedInKeptStillShowsItInKept() async throws {
        _ = try await deps.actions.complete(habitId: habitId)
        let settings = try await deps.prefs.currentSettings()
        #expect(MomentRules.dueInKept(pendingDate: settings.celebrationPendingDate, shownDate: settings.celebrationShownDate, today: today, allDoneOnTime: true))
        // Home takes it and plays it.
        #expect(try await deps.actions.claimMoment())
        #expect(try await deps.prefs.currentSettings().celebrationShownDate == today)
        // And the lock screen, if it were opened now, plays nothing more today.
        #expect(try await !deps.actions.claimMoment())
        let (vm, running) = try await show(done: true)
        defer { running.cancel() }
        #expect(vm.surface == .lock && vm.shown(vm.state).open)
    }

    private func show(done: Bool) async throws -> (vm: LockViewModel, running: Task<Void, Never>) {
        let vm = LockViewModel(deps: deps, breakTimer: TestBreakClock().timer(MemoryBreakTimerStore()))
        let running = Task { await vm.run() }
        try await lockAwait("the lock screen's state") { vm.state.loaded && (vm.state.remaining == 0) == done }
        return (vm, running)
    }
}
