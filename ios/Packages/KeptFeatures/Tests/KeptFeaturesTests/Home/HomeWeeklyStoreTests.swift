// Port of feature/home/HomeWeeklyStoreTest.kt.

import KeptCore
import KeptData
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// Home's weekly card against what is stored (story #174): the real `HomeViewModel` and
/// repositories on an in-memory store, with a clock the test moves from day to day. The card is
/// read off what Home hands the view that draws it, and `weekly_goal_entries` off the store after
/// each action.
@MainActor
struct HomeWeeklyStoreTests {
    // Saturday 21 November 2026, the day the goal is set.
    private let store: TestStore

    init() throws {
        store = try TestStore(LocalDate.of(2026, 11, 21))
    }

    /// Home follows whichever view model is current; a new day gets a new one, as a new launch would.
    private func goTo(_ day: LocalDate, from previous: RunningHome? = nil) async throws -> RunningHome {
        previous?.stop()
        store.goTo(day)
        let home = RunningHome(store.deps)
        try await home.loaded(on: day)
        return home
    }

    private func entries() async throws -> [WeeklyGoalEntryEntity] {
        try await store.deps.graph.database.weeklyGoalEntryDao().between(from: "2026-01-01", to: "2027-12-31")
    }

    private func dates() async throws -> [String] { try await entries().map(\.date).sorted() }

    private func card(_ home: RunningHome, _ id: Int) throws -> WeeklyCard {
        let goal = try #require(home.state.weeklyGoals.first { $0.id == id })
        return weeklyCard(goal, lockEndedToday: home.state.pastDue)
    }

    private func title(_ home: RunningHome, _ id: Int) throws -> String {
        try card(home, id).title.replacing(String(WeeklyCardCopy.nbsp), with: " ")
    }

    private func strip(_ home: RunningHome, _ id: Int) throws -> [String] { try card(home, id).days.map(\.spoken) }

    private func waitForTitle(_ home: RunningHome, _ id: Int, _ expected: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await eventually("goal \(id) reads \"\(expected)\"", sourceLocation: sourceLocation) { (try? title(home, id)) == expected }
    }

    @Test func aWeekOfExerciseFromHomeStoresOneSessionADay() async throws {
        let deps = store.deps
        _ = try await deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        _ = try await deps.habits.addHabit(title: "Study", iconKey: "book", proofType: .manual, targetValue: 45, unit: "min")
        let goal = try #require(try await deps.weeklyGoals.addGoal(title: "Exercise", daysPerWeek: 4))

        // Sunday: a new week, nothing logged.
        var home = try await goTo(LocalDate.of(2026, 11, 22))
        defer { home.stop() }
        #expect(try title(home, goal) == "Exercise · 0 of 4 this week")
        #expect(try card(home, goal).status.line == "On track, no lock")

        // Two taps before the first lands store one session.
        home.vm.logWeekly(goal)
        home.vm.logWeekly(goal)
        try await waitForTitle(home, goal, "Exercise · 1 of 4 this week")
        // A third, which takes its turn after both, so Sunday's taps are all over before the clock
        // moves on.
        #expect(try await deps.actions.logWeekly(goal) == false, "a session is already stored for Sunday")
        #expect(try await dates() == ["2026-11-22"])
        #expect(try strip(home, goal)[0] == "Sunday, today, done")

        // Example B: Monday, one session on Sunday.
        home = try await goTo(LocalDate.of(2026, 11, 23), from: home)
        #expect(try title(home, goal) == "Exercise · 1 of 4 this week")
        #expect(Array(try strip(home, goal).prefix(3)) == ["Sunday, done", "Monday, today, not done yet", "Tuesday, coming up"])
        #expect(try card(home, goal).status.line == "On track, no lock")

        // Mark Monday done from the card, then ask again, three times: a done row takes no tap, and
        // a session asked for twice is stored once.
        home.vm.logWeekly(goal)
        try await waitForTitle(home, goal, "Exercise · 2 of 4 this week")
        #expect(try strip(home, goal)[1] == "Monday, today, done")
        #expect(try card(home, goal).doneToday)
        home.vm.logWeekly(goal)
        #expect(try await deps.actions.logWeekly(goal) == false)
        #expect(try await dates() == ["2026-11-22", "2026-11-23"])
        #expect(try title(home, goal) == "Exercise · 2 of 4 this week")

        // Undo takes Monday's session away and nothing else.
        home.vm.undoWeekly(goal)
        try await waitForTitle(home, goal, "Exercise · 1 of 4 this week")
        #expect(try await dates() == ["2026-11-22"])
        #expect(try strip(home, goal)[1] == "Monday, today, not done yet")

        // The habits and their count never moved.
        #expect(HomeCopy.count(done: home.state.today.done, total: home.state.today.total) == "0 of 2")
        #expect(home.state.today.total == 2)
        #expect(home.state.today.done == 0)
        #expect(try await deps.habits.today().total == 2)

        // The next Sunday: 0 of 4, an empty strip; last week's session is still stored.
        home = try await goTo(LocalDate.of(2026, 11, 29), from: home)
        #expect(try title(home, goal) == "Exercise · 0 of 4 this week")
        #expect(try strip(home, goal) == ["Sunday, today, not done yet"] + ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"].map { "\($0), coming up" })
        #expect(try await dates() == ["2026-11-22"])
    }

    @Test func exampleANothingLoggedByWednesdaySaysTodayCountsAndLoggingClearsIt() async throws {
        let goal = try #require(try await store.deps.weeklyGoals.addGoal(title: "Exercise", daysPerWeek: 4))
        let home = try await goTo(LocalDate.of(2026, 11, 25))
        defer { home.stop() }
        #expect(try title(home, goal) == "Exercise · 0 of 4 this week")
        #expect(Array(try strip(home, goal).prefix(5)) == ["Sunday, skipped", "Monday, skipped", "Tuesday, skipped", "Wednesday, today, not done yet", "Thursday, coming up"])
        #expect(try card(home, goal).status.line == "Today counts: apps lock until it's done")

        home.vm.logWeekly(goal)
        try await waitForTitle(home, goal, "Exercise · 1 of 4 this week")
        #expect(try card(home, goal).status.line == "On track, no lock")
        #expect(try await dates() == ["2026-11-25"])

        home.vm.undoWeekly(goal)
        try await waitForTitle(home, goal, "Exercise · 0 of 4 this week")
        #expect(try card(home, goal).status.line == "Today counts: apps lock until it's done")
        #expect(try await dates() == [])
    }

    @Test func threeGoalsKeepTheirSessionsApart() async throws {
        let weekly = store.deps.weeklyGoals
        let ids = [
            try #require(try await weekly.addGoal(title: "Exercise", daysPerWeek: 4)),
            try #require(try await weekly.addGoal(title: "Read", daysPerWeek: 2)),
            try #require(try await weekly.addGoal(title: "Practice", daysPerWeek: 7)),
        ]
        let home = try await goTo(LocalDate.of(2026, 11, 24))
        defer { home.stop() }
        #expect(home.state.weeklyGoals.map(\.id) == ids)
        let tags = try Tags.home(home.state)
        for id in ids { #expect(tags.has("home_weekly_card_\(id)")) }
        home.vm.logWeekly(ids[1])
        try await waitForTitle(home, ids[1], "Read · 1 of 2 this week")
        #expect(try title(home, ids[0]) == "Exercise · 0 of 4 this week")
        #expect(try title(home, ids[2]) == "Practice · 0 of 7 this week")
        #expect(try await entries().map(\.goalId) == [ids[1]])
    }
}
