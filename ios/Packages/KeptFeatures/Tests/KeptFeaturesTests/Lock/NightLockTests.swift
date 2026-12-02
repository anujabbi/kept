import Foundation
import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// The lock screen during night lockdown (issue #164, story #168): its copy, its mode, and
/// `lockUiFlow` with a pinned clock. Night lockdown holds whether or not the habits are done, so a
/// finished day never opens the screen then; one screen shows when both locks hold, the night one.
@MainActor
struct NightLockTests {
    private let clock = TestClock(lockInstant("2026-11-21T23:30:00Z"))
    private var time: TimeSource { clock.time }

    /// Night lockdown on, 11:00 pm to 7:00 am; one habit, `done` in time or not at all.
    private func lockState(done: Bool, settings: Settings = Settings(onboardingDone: true, nightLockEnabled: true)) -> LockState {
        let habit = HabitEntity(id: 1, title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "", createdAt: 0)
        let due = lockInstant("2026-11-21T21:00:00Z").toEpochMilli()
        let entry = done ? HabitEntryEntity(habitId: 1, date: "2026-11-21", progressValue: 1, completedAt: due - 60_000) : nil
        return LockState(
            settings: settings,
            today: TodaySummary(habits: [HabitToday(habit: habit, entry: entry, dueMillis: due)]),
            breakActiveUntil: nil,
            breaksUsedThisWeek: 0,
            userExceptions: [],
            unprotectedToday: false
        )
    }

    /// The flow over a lock state the test can replace, like a `MutableStateFlow`.
    private func ui(_ first: LockState) -> (state: LockWatch<LockUi>, lock: AsyncStream<LockState>.Continuation) {
        let (locks, input) = AsyncStream<LockState>.makeStream(bufferingPolicy: .bufferingNewest(1))
        input.yield(first)
        return (LockWatch(lockUiFlow(lockState: locks, sprig: lockOne(SprigState()), ticker: time.ticker(1_000), time: time)), input)
    }

    @Test func theNightCopy() {
        #expect(LockCopy.nightHeadline == "It's shutdown time.")
        #expect(LockCopy.nightLine(7 * 60) == "Apps open at 7:00 am.")
        #expect(LockCopy.nightLine(6 * 60 + 30) == "Apps open at 6:30 am.")
        #expect(LockCopy.nightPose == .sleep)
        #expect(NightNotice.title == "Night lockdown")
        #expect(NightNotice.text(7 * 60) == "Apps open at 7:00 am")
        // The iPhone screen says the same.
        #expect(IPhoneCopy.nightHeadline == LockCopy.nightHeadline)
    }

    @Test func atNightAFinishedDayKeepsTheScreenLockedInsteadOfOpeningIt() {
        #expect(LockMode.of(loaded: true, lockActive: true, blockedStillLocked: true, allDoneOnTime: true, night: true) == .locked)
        #expect(LockMode.of(loaded: true, lockActive: true, blockedStillLocked: true, allDoneOnTime: false, night: true) == .locked)
        // The lock no longer holds for it: gone, with no open state on the way.
        #expect(LockMode.of(loaded: true, lockActive: true, blockedStillLocked: false, allDoneOnTime: true, night: true) == .dismiss)
        #expect(LockMode.of(loaded: false, lockActive: false, blockedStillLocked: false, allDoneOnTime: false, night: true) == .locked)
    }

    @Test func withEveryHabitDoneTheNightLockHoldsAndShowsTheNightVariant() async throws {
        let state = try await ui(lockState(done: true)).state.next()
        #expect(state.lockActive)
        #expect(state.reason == .night)
        #expect(state.night)
        #expect(state.mode == .locked)
        #expect(!state.open, "no open state at night")
        #expect(!state.shouldDismiss)
        #expect(state.nightUntilMinute == 7 * 60)
    }

    @Test func aWrappingDailyWindowThatOverlapsTheNightWindowShowsOneScreenTheNightOne() async throws {
        let both = Settings(onboardingDone: true, lockFromMinute: 20 * 60, dueMinute: 8 * 60, nightLockEnabled: true)
        let state = try await ui(lockState(done: false, settings: both)).state.next()
        #expect(state.reason == .night)
        #expect(state.night)
        #expect(state.mode == .locked)
    }

    @Test func theLockStaysUpThroughMidnightAndTheRolloverAndLiftsAt700() async throws {
        let state = ui(lockState(done: true)).state
        _ = try await state.next()
        for at in ["2026-11-22T00:00:00Z", "2026-11-22T00:05:00Z", "2026-11-22T06:59:59Z"] {
            clock.now = lockInstant(at)
            let now = try await state.next()
            #expect(now.mode == .locked, "\(at)")
            #expect(now.night, "\(at)")
        }
        clock.advance(byMillis: 1_000)
        let lifted = try await state.next()
        #expect(!lifted.lockActive)
        #expect(lifted.reason == nil)
    }

    @Test func nightEndingWithHabitsLeftHandsOverToTheDailyLockScreen() async throws {
        let state = ui(lockState(done: false)).state
        #expect(try await state.next().night)
        clock.now = lockInstant("2026-11-22T07:00:00Z")
        let morning = try await state.next()
        #expect(morning.reason == .daily)
        #expect(!morning.night)
        #expect(morning.mode == .locked)
    }

    @Test func turningNightLockdownOffLiftsTheLockOnTheNextEmission() async throws {
        let (state, lock) = ui(lockState(done: false))
        #expect(try await state.next().mode == .locked)
        lock.yield(lockState(done: false, settings: Settings(onboardingDone: true, nightLockEnabled: false)))
        #expect(try await state.first("the lock to lift") { $0.mode == .dismiss }.mode == .dismiss)
    }

    @Test func aBreakAtNightTakesTheScreenAway() async throws {
        let (state, lock) = ui(lockState(done: false))
        _ = try await state.next()
        var paused = lockState(done: false)
        paused.breakActiveUntil = clock.now.plusSeconds(900)
        lock.yield(paused)
        let now = try await state.first("the break to show") { $0.reason == nil }
        #expect(now.reason == nil)
        #expect(now.mode == .dismiss)
    }
}
