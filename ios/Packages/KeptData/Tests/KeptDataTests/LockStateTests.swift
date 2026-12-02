import KeptCore
import Testing
@testable import KeptData

/// Port of `LockStateTest`. `LockState.isLockActiveNow` is the guard `SettingsViewModel` uses to
/// decide whether a lock-affecting settings change (issue #1) needs confirmation. It should agree
/// exactly with `LockPolicy.isLockActive`, which drives real enforcement.
struct LockStateTests {
    private let now = at("2026-09-13", "12:00")

    private func state(
        lockFromMinute: Int = 7 * 60,
        dueMinute: Int = 21 * 60,
        habitsIncomplete: Bool = true,
        breakActiveUntil: Instant? = nil,
        onboardingDone: Bool = true
    ) -> LockState {
        LockState(
            settings: Settings(onboardingDone: onboardingDone, lockFromMinute: lockFromMinute, dueMinute: dueMinute),
            today: TodaySummary(habits: [HabitToday(habit: habit(), entry: habitsIncomplete ? nil : doneEntry())]),
            breakActiveUntil: breakActiveUntil,
            breaksUsedThisWeek: 0,
            userExceptions: [],
            unprotectedToday: false
        )
    }

    private func habit() -> HabitEntity {
        HabitEntity(id: 1, title: "Read", iconKey: "star", proofType: .manual, targetValue: 1, unit: "", createdAt: 0)
    }

    private func doneEntry() -> HabitEntryEntity {
        HabitEntryEntity(habitId: 1, date: "2026-09-13", progressValue: 1, completedAt: now.toEpochMilli())
    }

    @Test func insideTheWindowWithAnUndoneHabitTheLockIsActive() {
        #expect(state().isLockActiveNow(now: now, localTime: LocalTime.of(9, 0)))
    }

    @Test func outsideTheWindowTheLockIsNotActive() {
        #expect(!state().isLockActiveNow(now: now, localTime: LocalTime.of(23, 0)))
    }

    @Test func onceEveryHabitIsDoneTheLockIsNotActive() {
        #expect(!state(habitsIncomplete: false).isLockActiveNow(now: now, localTime: LocalTime.of(9, 0)))
    }

    @Test func anActiveBreakSuspendsTheLock() {
        let until = now.plusSeconds(600)
        #expect(!state(breakActiveUntil: until).isLockActiveNow(now: now, localTime: LocalTime.of(9, 0)))
    }

    @Test func beforeOnboardingIsDoneTheLockIsNeverActive() {
        #expect(!state(onboardingDone: false).isLockActiveNow(now: now, localTime: LocalTime.of(9, 0)))
    }
}
