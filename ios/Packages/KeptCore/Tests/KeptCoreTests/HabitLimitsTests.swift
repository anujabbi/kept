import Testing
@testable import KeptCore

/// Port of `HabitLimitsTest.kt`. The habit cap was four, hard-coded in three screens (issue #38).
/// It is ten now and lives in one place, so onboarding and Settings → Habits cannot drift apart again.
struct HabitLimitsTests {
    @Test func canRemoveOnlyWhileMoreThanOneIsLeft() {
        #expect(HabitLimits.canRemove(2))
        #expect(!HabitLimits.canRemove(1))
        #expect(!HabitLimits.canRemove(0))
    }
}
