import Testing
@testable import KeptCore

/// Port of `WeeklyGoalSetupTest.kt`. The weekly goal list's copy (issue #165, story #173). Goals are
/// set on the promise since #218.
struct WeeklyGoalSetupTests {
    private func plain(_ s: String) -> String { s.plain(WeeklyGoalCopy.nbsp) }

    @Test func theTargetReadsAsAHabitAmountExceptOneTime() throws {
        #expect(plain(try #require(WeeklyGoalCopy.target(value: 10, unit: "pages"))) == "10 pages")
        #expect(plain(try #require(WeeklyGoalCopy.target(value: 1, unit: "pages"))) == "1 page")
        #expect(plain(try #require(WeeklyGoalCopy.target(value: 8, unit: "glasses"))) == "8 glasses")
        #expect(plain(try #require(WeeklyGoalCopy.target(value: 1, unit: "times"))) == "1 time")
        #expect(WeeklyGoalCopy.target(value: nil, unit: nil) == nil)
        #expect(!(try #require(WeeklyGoalCopy.target(value: 30, unit: "min"))).contains(" "), "the target never wraps")
    }

    @Test func theDeleteConfirmNamesTheGoalAndItsDays() {
        #expect(plain(WeeklyGoalCopy.deleteBody(name: "Exercise", days: 4)) == "Exercise, 4 days a week will be removed from your weekly goals.")
    }
}
