// Port of feature/onboarding/OnboardingStartTodayTest.kt.

import KeptCore
import KeptData
import KeptUI
import Testing
@testable import KeptFeatures

/// What "Start today" writes (#207), through the real `OnboardingViewModel.finish` and
/// repositories on an in-memory store: every-day habits as daily habits, some-days habits
/// as weekly goals that carry the habit's target. Monday 23 November 2026, so a goal made today
/// still owes days.
@MainActor
struct OnboardingStartTodayTests {
    private let world: OnboardingWorld

    init() throws {
        world = try OnboardingWorld("2026-11-23", "09:00")
    }

    /// A fresh onboarding (a new launch), set up by `walk`, then "Start today" through the real
    /// `OnboardingViewModel.finish`, waited for until it calls back.
    private func startToday(_ walk: (OnboardingViewModel) throws -> Void = { _ in }) async throws {
        let vm = OnboardingViewModel(deps: world.deps)
        try walk(vm)
        var done = false
        await vm.finish { done = true }.value
        #expect(done, "Start today never called back")
    }

    /// Opens `title`'s promise, picks `days` a week (nil for every day) and taps Done, as the screen does.
    private func someDays(_ vm: OnboardingViewModel, _ title: String, _ days: Int?) throws {
        vm.openPromise(title)
        vm.promiseDone(try #require(vm.state.promise).draft.withDays(days))
        vm.closePromise()
    }

    /// "Add your own" with `name` typed, 20 minutes, every day.
    private func addOwn(_ vm: OnboardingViewModel, _ name: String) throws {
        vm.openAddHabit()
        vm.promiseDone(try #require(vm.state.promise).draft.withActivity(name))
        vm.closePromise()
    }

    private func goals() async throws -> [WeeklyGoalEntity] {
        for await goals in world.deps.weeklyGoals.observeGoals() { return goals }
        return []
    }

    /// The goals as a list reads them, with the copy's no-break spaces.
    private func listRows() async throws -> [String] {
        try await goals().map { goal in
            [goal.title, WeeklyGoalCopy.target(value: goal.targetValue, unit: goal.unit), WeeklyGoalCopy.days(goal.daysPerWeek)].compactMap { $0 }.joined(separator: " · ")
        }
    }

    private func habitTitles() async throws -> [String] {
        for await habits in world.deps.habits.observeHabits() { return habits.map(\.title) }
        return []
    }

    @Test func readDailyAndExerciseAt4DaysAWeek() async throws {
        try await startToday()
        #expect(try await habitTitles() == ["Read"])
        #expect(try await listRows() == ["Exercise · 30\u{00A0}min · 4\u{00A0}days\u{00A0}a\u{00A0}week"])
        let all = try await goals()
        #expect(all.count == 1)
        let goal = try #require(all.first)
        #expect(goal.targetValue == 30)
        #expect(goal.unit == "min")
        #expect(goal.effectiveFrom == "2026-11-23")
        #expect(try await world.settings().onboardingDone)
    }

    /// The process dying after the goals were written but before onboarding was marked done brings
    /// onboarding back on the next launch; finishing it again must not add the goals twice
    /// (review on #210).
    @Test func startTodayRunTwiceStillLeavesOneExerciseGoal() async throws {
        try await startToday()
        try await startToday()
        #expect(try await listRows() == ["Exercise · 30\u{00A0}min · 4\u{00A0}days\u{00A0}a\u{00A0}week"])
        #expect(try await habitTitles() == ["Read"])
    }

    /// With three weekly goals, an appending retry would hit the limit and drop goals silently.
    @Test func aRetryWithThreeWeeklyGoalsKeepsAllThreeOnce() async throws {
        let threeWeekly: (OnboardingViewModel) throws -> Void = { vm in
            vm.toggle(HabitTemplates.list[2])
            vm.toggle(HabitTemplates.list[3])
            try someDays(vm, "Practice", 2)
            try someDays(vm, "Study", 5)
        }
        try await startToday(threeWeekly)
        try await startToday(threeWeekly)
        #expect(try await goals().map(\.title) == ["Exercise", "Practice", "Study"])
    }

    @Test func loggingTheExerciseSessionIsOneTapAndCountsOneOfTheFourDays() async throws {
        try await startToday()
        let all = try await goals()
        #expect(all.count == 1)
        let id = try #require(all.first).id
        #expect(try await world.deps.weeklyGoals.logToday(id))
        let weeks = try await world.deps.weeklyGoals.thisWeek()
        #expect(weeks.count == 1)
        let week = try #require(weeks.first).week
        #expect(week.done == 1)
        #expect(week.doneToday)
    }

    @Test func eachWeeklyHabitCarriesItsTargetAndAPhotoHabitHasNone() async throws {
        try await startToday { vm in
            vm.toggle(HabitTemplates.list[0]) // Exercise off
            vm.toggle(HabitTemplates.list[2]) // Practice on, every day
            vm.toggle(HabitTemplates.list[4]) // Tidy room on
            try addOwn(vm, "Walk")
            try someDays(vm, "Read", 3)
            try someDays(vm, "Tidy room", 2)
            try someDays(vm, "Walk", 5)
        }
        #expect(try await listRows() == [
            "Read · 10\u{00A0}pages · 3\u{00A0}days\u{00A0}a\u{00A0}week",
            "Tidy room · 2\u{00A0}days\u{00A0}a\u{00A0}week",
            "Walk · 20\u{00A0}min · 5\u{00A0}days\u{00A0}a\u{00A0}week",
        ])
        #expect(try await habitTitles() == ["Practice"])
    }

    @Test func withEveryHabitEveryDayNoWeeklyGoalIsWritten() async throws {
        try await startToday { vm in
            try someDays(vm, "Exercise", nil)
        }
        #expect(try await listRows() == [])
        #expect(try await habitTitles() == ["Exercise", "Read"])
    }
}
