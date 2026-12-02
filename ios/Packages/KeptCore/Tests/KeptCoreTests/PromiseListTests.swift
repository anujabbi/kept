import Testing
@testable import KeptCore

/// Port of `PromiseListTest.kt`. Your promises' rules that no screen test reaches cheaply (#236):
/// the order when two kinds share a place, the count's wording at zero, and switching across a
/// week's edge or onto a must-do day.
struct PromiseListTests {
    private let wed = LocalDate.parse("2026-11-25")!
    private let sun = LocalDate.parse("2026-11-22")!

    @Test func aDailyHabitAndAWeeklyGoalAtTheSamePlaceReadHabitFirstThenOldest() {
        func item(_ id: Int, _ days: Int?, _ order: Int) -> PromiseItem {
            PromiseItem(id: id, days: days, title: "x\(id)", iconKey: "star", amount: "", order: order)
        }
        let list = PromiseList.ordered([item(1, 3, 0), item(2, nil, 1), item(1, nil, 0), item(3, nil, 1)])
        #expect(list.map(\.key) == ["habit_1", "goal_1", "habit_2", "habit_3"])
    }

    @Test func theCountLeavesOutAKindThereIsNoneOf() {
        #expect(PromiseListCopy.count(daily: 1, weekly: 0) == "1 daily habit")
        #expect(PromiseListCopy.count(daily: 4, weekly: 1) == "4 daily habits · 1 weekly goal")
        #expect(PromiseListCopy.count(daily: 0, weekly: 2) == "2 weekly goals")
    }

    @Test func addOffersARowWhileEitherSideHasRoom() {
        #expect(PromiseList.canAdd(daily: 10, weekly: 2))
        #expect(PromiseList.canAdd(daily: 9, weekly: 3))
        #expect(!PromiseList.canAdd(daily: 10, weekly: 3))
    }

    @Test func onlyThisWeeksDoneDaysCarryOverAndASwitchOnSundayStartsTheWeekEmpty() throws {
        let done = try ["2026-11-20", "2026-11-21", "2026-11-22"].map { try #require(LocalDate.parse($0)) }
        #expect(PromiseSwitch.carried(done: done, today: sun) == [sun])
        #expect(
            PromiseSwitch.weekAfter(days: 3, habitStart: LocalDate.parse("2026-11-01")!, done: Array(done.prefix(2)), today: sun).done == 0,
            "Saturday's tick is last week's"
        )
    }

    @Test func theGoalCountsFromTheHabitsOwnStartSoItsFirstWeekIsNotCutShort() {
        #expect(PromiseSwitch.goalStart(habitStart: LocalDate.parse("2026-11-01")!, today: wed) == LocalDate.parse("2026-11-01")!)
        #expect(PromiseSwitch.goalStart(habitStart: wed, today: wed) == wed, "a habit set today starts today")
        let monday = LocalDate.parse("2026-11-23")!
        #expect(
            PromiseSwitch.weekAfter(days: 4, habitStart: monday, done: [LocalDate](), today: wed).target == 4,
            "set Monday, switched Wednesday to 4: the whole 4"
        )
        #expect(
            PromiseSwitch.weekAfter(days: 4, habitStart: wed, done: [LocalDate](), today: wed).target == 3,
            "set today: the rest of the week after today"
        )
    }

    @Test func aSwitchOpensTheLockOnlyWhenTheHabitHeldItAndTheGoalWillNot() {
        let start = LocalDate.parse("2026-11-01")!
        // Wednesday, nothing done: 3 a week fits Thursday to Saturday, so today is free.
        #expect(
            PromiseSwitch.opensLock(
                doneToday: false, after: PromiseSwitch.weekAfter(days: 3, habitStart: start, done: [LocalDate](), today: wed)
            )
        )
        // 4 a week with nothing done needs every day left: today is a must-do day, the lock holds.
        #expect(
            !PromiseSwitch.opensLock(
                doneToday: false, after: PromiseSwitch.weekAfter(days: 4, habitStart: start, done: [LocalDate](), today: wed)
            )
        )
        // Done today: the habit was not holding the lock.
        #expect(
            !PromiseSwitch.opensLock(doneToday: true, after: PromiseSwitch.weekAfter(days: 4, habitStart: start, done: [wed], today: wed))
        )
    }
}
