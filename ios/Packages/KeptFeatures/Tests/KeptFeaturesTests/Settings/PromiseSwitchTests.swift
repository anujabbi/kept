import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// Switching a saved promise between every day and some days a week (#236), with the real
/// `SettingsViewModel` and `WeeklyGoalsViewModel` over an in-memory store, driven through what the
/// edit pages and the promise page are drawn from (`HabitEdit`, `WeeklyGoalEdit`, `PromisePageModel`).
///
/// Wednesday 25 November 2026, 9:00 am, inside the 7:00 am to 9:00 pm lock window. Your promises
/// holds, in this order: Read (10 pages, every day, set 1 November), Exercise (30 min, 4 days a
/// week) and Drink water (8 glasses, every day). Read was done Monday and Tuesday; nothing is done
/// today, so the daily lock holds.
@MainActor
struct PromiseSwitchTests {
    private final class Closed {
        var count = 0
    }

    private let world: SettingsWorld
    private let settings: SettingsViewModel
    private let goals: WeeklyGoalsViewModel
    private let readId: Int
    private let exerciseId: Int
    private let closed = Closed()

    /// A closed day in History, before any switch.
    private let monday = DayRecordEntity(date: "2026-11-23", habitsDone: 2, habitsTotal: 2, countedForStreak: true, streakEnd: 5, finalized: true)

    init() async throws {
        world = try SettingsWorld("2026-11-25", "09:00")
        try await world.deps.prefs.updateSettings { s in
            var changed = s
            changed.onboardingDone = true
            return changed
        }
        let nov1 = SettingsWorld.at("2026-11-01", "08:00").toEpochMilli()
        let db = world.database
        readId = try await db.habitDao().insert(
            HabitEntity(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages", sortOrder: 0, createdAt: nov1)
        )
        exerciseId = try await db.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: nov1, effectiveFrom: "2026-11-01", sortOrder: 1, targetValue: 30, unit: "min")
        )
        _ = try await db.habitDao().insert(
            HabitEntity(title: "Drink water", iconKey: "water", proofType: .manual, targetValue: 8, unit: "glasses", sortOrder: 2, createdAt: nov1)
        )
        for (date, time) in [("2026-11-23", "18:00"), ("2026-11-24", "19:00")] {
            _ = try await db.habitEntryDao().upsert(
                HabitEntryEntity(habitId: readId, date: date, progressValue: 10, completedAt: SettingsWorld.at(date, time).toEpochMilli())
            )
        }
        try await db.dayRecordDao().upsert(monday)
        settings = world.settings()
        goals = world.goals()
    }

    /// The edit page for habit `id` (or goal `id`), loaded, with the lock hold already read.
    private func show(_ id: Int, goal: Bool = false, held: Bool = true) async throws -> PromiseDriver {
        let page: PromiseEditPage?
        let close: () -> Void
        if goal {
            let edit = WeeklyGoalEdit(goalId: id, vm: goals, settings: settings, onClose: { self.closed.count += 1 })
            await world.await("the promise") { edit.page() != nil }
            page = edit.page()
            close = edit.close
        } else {
            let edit = HabitEdit(habitId: id, vm: settings, goals: goals, onClose: { self.closed.count += 1 })
            await world.await("the promise") { edit.page() != nil }
            page = edit.page()
            close = edit.close
        }
        await world.await("the lock hold") { settings.lockHold.daily == held }
        let shown = try #require(page)
        return PromiseDriver(initial: shown.initial, limits: shown.limits, remove: shown.remove, onDone: shown.onDone, onClose: close)
    }

    /// Waits for the lock-change confirm: the switch reads the habit's week before it asks.
    private func awaitConfirm() async {
        await world.await("the confirm") { settings.pendingLockChange != nil }
    }

    // --- every day → weekly ----------------------------------------------------------------------

    @Test func everyDayTo4DaysAWeekOnWednesdayCarriesMondayAndTuesdaySoHomeShows2Of4() async throws {
        let page = try await show(readId)
        page.pickDays(4)
        page.done()
        // Read is not done today and 2 of 4 leaves today free, so the switch would open apps: it asks.
        await awaitConfirm()
        #expect(settings.pendingLockChange?.message == PromiseSwitch.toWeeklyWhileLocked)
        settings.confirmPendingLockChange()
        try await world.await("the switch") { try await world.goalTitles().contains("Read") }
        await world.await("the page to close") { closed.count == 1 }

        #expect(try await world.habitTitles() == ["Drink water"])
        let read = try #require(try await world.deps.weeklyGoals.thisWeek().first { $0.goal.title == "Read" })
        #expect(read.goal.daysPerWeek == 4)
        // 10 pages a session, as the habit had.
        #expect(read.goal.targetValue == 10)
        #expect(read.goal.unit == "pages")
        #expect(read.goal.iconKey == "book")
        #expect(read.week.done == 2)
        #expect(read.week.target == 4)
        // 2 of 4 with 4 days left: today is free.
        #expect(!read.week.isMustDay)
        let card = WeeklyCard.of(activity: read.goal.title, week: read.week, goalTarget: WeeklyGoalCopy.target(value: read.goal.targetValue, unit: read.goal.unit))
        #expect(plain(card.title).hasSuffix("2 of 4 this week"))
    }

    @Test func cancelOnTheLockConfirmChangesNothingAndKeepsThePage() async throws {
        let page = try await show(readId)
        page.pickDays(3)
        page.done()
        await awaitConfirm()
        #expect(lockedNow == "Apps are locked right now")
        settings.cancelPendingLockChange()
        #expect(settings.pendingLockChange == nil)
        #expect(try await world.habitTitles() == ["Read", "Drink water"])
        #expect(try await world.goalTitles() == ["Exercise"])
        #expect(closed.count == 0)
        #expect(page.canDone)
        #expect(!page.model.cheering)
    }

    @Test func aSwitchThatKeepsTheLockAsksNothingAndTodaysTickIsTodaysSession() async throws {
        _ = try await world.deps.habits.markDone(habitId: readId)
        let page = try await show(readId)
        page.pickDays(2)
        page.done()
        try await world.await("the switch") { try await world.goalTitles().contains("Read") }
        #expect(settings.pendingLockChange == nil)
        await world.await("the page to close") { closed.count == 1 }
        let read = try #require(try await world.deps.weeklyGoals.thisWeek().first { $0.goal.title == "Read" })
        #expect(read.week.doneToday)
        // Monday, Tuesday and today.
        #expect(read.week.done == 3)
    }

    // --- weekly → every day ----------------------------------------------------------------------

    @Test func weeklyToEveryDayWithTodaysSessionLoggedIsDoneTodayAndAsksNothing() async throws {
        _ = try await world.deps.weeklyGoals.logToday(exerciseId)
        let page = try await show(exerciseId, goal: true)
        page.pickDays(0)
        page.done()
        try await world.await("the switch") { try await world.habitTitles().contains("Exercise") }
        #expect(settings.pendingLockChange == nil)
        await world.await("the page to close") { closed.count == 1 }
        #expect(try await world.goalTitles() == [])
        let exercise = try #require(try await world.deps.habits.today().habits.first { $0.habit.title == "Exercise" })
        // Today's session is today done.
        #expect(exercise.isDone)
        #expect(exercise.habit.targetValue == 30)
        #expect(exercise.habit.unit == "min")
        #expect(exercise.habit.iconKey == "run")
    }

    @Test func weeklyToEveryDayWithNoSessionTodayIsNotDoneYet() async throws {
        let page = try await show(exerciseId, goal: true)
        page.pickDays(0)
        page.done()
        try await world.await("the switch") { try await world.habitTitles().contains("Exercise") }
        let exercise = try #require(try await world.deps.habits.today().habits.first { $0.habit.title == "Exercise" })
        #expect(!exercise.isDone)
    }

    // --- place, history, limits ------------------------------------------------------------------

    @Test func aSwitchedPromiseKeepsItsPlaceInTheListAndItsPastStays() async throws {
        func order() async throws -> [String] {
            let items = PromiseList.ordered(try await world.habits().map { $0.promise() } + (try await world.activeGoals().map { $0.promise() }))
            return items.map { "\($0.title) \(plain($0.chip))" }
        }
        #expect(try await order() == ["Read Every day", "Exercise 4 days a week", "Drink water Every day"])

        _ = try await world.deps.promises.toDaily(goalId: exerciseId, d: PromiseDraft(activity: "Exercise", target: 30, unit: "min", days: nil))
        _ = try await world.deps.promises.toWeekly(habitId: readId, d: PromiseDraft(activity: "Read", target: 10, unit: "pages", days: 3))
        #expect(try await order() == ["Read 3 days a week", "Exercise Every day", "Drink water Every day"])

        // The page shows the same order, top to bottom: what `PromisesScreen` hands its content.
        await world.await("the list") {
            PromisesScreen.items(s: settings.state, g: goals.state)?.map(\.title) == ["Read", "Exercise", "Drink water"]
        }
        let items = try #require(PromisesScreen.items(s: settings.state, g: goals.state))
        #expect(PromiseListCopy.count(daily: items.filter { !$0.weekly }.count, weekly: items.filter(\.weekly).count) == "2 daily habits · 1 weekly goal")

        // Nothing is deleted: the old rows are inactive with their days, and History's days are as they were.
        let db = world.database
        #expect(try await db.habitDao().byId(readId)?.isActive == false)
        #expect(try await db.habitEntryDao().between(from: "2026-11-01", to: "2026-11-30").filter { $0.habitId == readId }.count == 2)
        #expect(try await db.weeklyGoalDao().byId(exerciseId)?.isActive == false)
        #expect(try await db.dayRecordDao().between(from: "2026-11-01", to: "2026-11-24") == [monday])
    }

    @Test func atThreeWeeklyGoalsAHabitCannotBecomeWeeklyAndSaysWhy() async throws {
        for title in ["Study", "Practice"] { _ = try await world.deps.weeklyGoals.addGoal(title: title, daysPerWeek: 2, targetValue: 20, unit: "min") }
        await world.await("the goals") { goals.state.goals.count == 3 }
        let page = try await show(readId)
        page.open(.days)
        #expect(page.option(.days, "days_3")?.enabled == false)
        #expect(page.option(.days, "days_0")?.enabled == true)
        #expect(page.limits.line == WeeklyGoalCopy.limitReached)
    }

    @Test func atTenHabitsAGoalCannotBecomeEveryDay() async throws {
        for i in 1...8 { _ = try await world.deps.habits.addHabit(title: "Habit \(i)", iconKey: "star", proofType: .manual, targetValue: 1, unit: "times") }
        await world.await("the habits") { settings.state.habits.count == 10 }
        let page = try await show(exerciseId, goal: true)
        page.open(.days)
        #expect(page.option(.days, "days_0")?.enabled == false)
        #expect(page.option(.days, "days_4")?.enabled == true)
        #expect(page.limits.line == HabitLimits.limitReached)
    }

    @Test func atTenHabitsAddCannotBeEveryDayEither() async throws {
        for i in 1...8 { _ = try await world.deps.habits.addHabit(title: "Habit \(i)", iconKey: "star", proofType: .manual, targetValue: 1, unit: "times") }
        await world.await("the habits") { settings.state.habits.count == 10 }
        let edit = WeeklyGoalEdit(goalId: nil, vm: goals, settings: settings, onClose: {})
        await world.await("add") { edit.page() != nil }
        let shown = try #require(edit.page())
        let page = PromiseDriver(initial: shown.initial, limits: shown.limits, onDone: shown.onDone)
        page.open(.days)
        #expect(page.option(.days, "days_0")?.enabled == false)
        #expect(page.limits.line == HabitLimits.limitReached)
    }

    @Test func theLastEveryDayHabitCannotBecomeWeekly() async throws {
        let water = try #require(try await world.habits().first { $0.title == "Drink water" })
        try await world.database.habitDao().deactivate(water.id)
        await world.await("the habits") { settings.state.habits.count == 1 }
        let page = try await show(readId)
        page.open(.days)
        #expect(page.option(.days, "days_3")?.enabled == false)
        #expect(page.limits.line == "Keep at least one habit every day.")
    }

    @Test func aSwitchThatFindsNoRoomChangesNothingAtAll() async throws {
        // Two Add pages, or Home and Settings, can fill the goals after the promise opened.
        for title in ["Study", "Practice"] { _ = try await world.deps.weeklyGoals.addGoal(title: title, daysPerWeek: 2, targetValue: 20, unit: "min") }
        #expect(try await world.deps.promises.toWeekly(habitId: readId, d: PromiseDraft(activity: "Read", target: 10, unit: "pages", days: 3)) == nil)
        #expect(try await world.habitTitles() == ["Read", "Drink water"])
        #expect(try await world.goalTitles() == ["Exercise", "Study", "Practice"])
        #expect(try await world.database.weeklyGoalEntryDao().between(from: "2026-11-22", to: "2026-11-28") == [])
    }
}
