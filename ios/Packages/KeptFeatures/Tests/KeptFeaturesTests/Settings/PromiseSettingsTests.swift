import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// Settings → add or edit a habit and add or edit a weekly goal, on the promise (#218), with the
/// real `SettingsViewModel` and `WeeklyGoalsViewModel` over an in-memory store: "every day" saves
/// a daily habit and a day count a weekly goal, from either list, with the amount and unit chosen;
/// an edit opens filled in and keeps the habit's history. Wednesday 25 November 2026.
///
/// The Android tests tap through the drawn pages. Here the same taps go to what the pages are
/// drawn from: `HabitEdit` and `WeeklyGoalEdit` (the edit pages) and `PromisePageModel` (the promise).
@MainActor
struct PromiseSettingsTests {
    private final class Closed {
        var count = 0
    }

    private let world: SettingsWorld
    private let settings: SettingsViewModel
    private let goals: WeeklyGoalsViewModel
    private let readId: Int
    private let closed = Closed()

    init() async throws {
        world = try SettingsWorld("2026-11-25", "09:00")
        try await world.deps.prefs.updateSettings { s in
            var changed = s
            changed.onboardingDone = true
            return changed
        }
        readId = try await world.deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        _ = try await world.deps.habits.markDone(habitId: readId)
        _ = try await world.database.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: 0, effectiveFrom: "2026-11-01", targetValue: 30, unit: "min")
        )
        settings = world.settings()
        goals = world.goals()
    }

    private func habitRows() async throws -> [String] {
        try await world.habits().map { "\($0.title) \($0.targetValue) \($0.unit)" }
    }

    private func goalRows() async throws -> [String] {
        try await world.activeGoals().map { g in
            plain([g.title, WeeklyGoalCopy.target(value: g.targetValue, unit: g.unit), WeeklyGoalCopy.days(g.daysPerWeek)].compactMap { $0 }.joined(separator: " · "))
        }
    }

    private func showHabit(_ id: Int?) async -> PromiseDriver? {
        let edit = HabitEdit(habitId: id, vm: settings, goals: goals, onClose: { self.closed.count += 1 })
        await world.await("the promise") { edit.page() != nil }
        return edit.page().map { PromiseDriver(initial: $0.initial, limits: $0.limits, remove: $0.remove, onDone: $0.onDone, onClose: edit.close) }
    }

    private func showGoal(_ id: Int?) async -> (page: PromiseDriver, edit: WeeklyGoalEdit)? {
        let edit = WeeklyGoalEdit(goalId: id, vm: goals, settings: settings, onClose: { self.closed.count += 1 })
        await world.await("the promise") { edit.page() != nil }
        return edit.page().map { (PromiseDriver(initial: $0.initial, limits: $0.limits, remove: $0.remove, onDone: $0.onDone, onClose: edit.close), edit) }
    }

    @Test func addAHabitEveryDaySavesADailyHabitWithTheAmountAndUnitChosen() async throws {
        let page = try #require(await showHabit(nil))
        // Read and Exercise are kept already, so a new promise starts on Practice, every day.
        #expect(page.sentence == "I will practice for 20 minutes, every day.")
        page.pick(.unit, "times")
        page.pick(.amount, "3")
        page.done()
        #expect(closed.count == 1)
        try await world.await("the habit") { try await habitRows().count == 2 }
        #expect(try await habitRows() == ["Read 10 pages", "Practice 3 times"])
        #expect(try await goalRows() == ["Exercise · 30 min · 4 days a week"])
    }

    @Test func addAHabitWithADayCountSavesAWeeklyGoalInstead() async throws {
        let page = try #require(await showHabit(nil))
        page.pickDays(2)
        page.pick(.amount, "45")
        page.done()
        try await world.await("the goal") { try await goalRows().count == 2 }
        #expect(try await goalRows() == ["Exercise · 30 min · 4 days a week", "Practice · 45 min · 2 days a week"])
        #expect(try await habitRows().count == 1)
    }

    @Test func addAWeeklyGoalStartsAt3DaysAndEveryDaySavesADailyHabit() async throws {
        let (page, _) = try #require(await showGoal(nil))
        #expect(page.sentence == "I will practice for 20 minutes, 3 days a week.")
        page.pickDays(0)
        page.done()
        try await world.await("the habit") { try await habitRows().count == 2 }
        #expect(try await world.habitTitles()[1] == "Practice")
        #expect(try await goalRows().count == 1)
    }

    @Test func addAWeeklyGoalSavesItWithItsAmountAndUnit() async throws {
        let (page, _) = try #require(await showGoal(nil))
        page.pick(.activity, "Read")
        page.pick(.amount, "20")
        page.pickDays(5)
        page.done()
        try await world.await("the goal") { try await goalRows().count == 2 }
        #expect(try await goalRows()[1] == "Read · 20 pages · 5 days a week")
    }

    @Test func atThreeWeeklyGoalsAddAHabitKeepsTheWeeklyChoicesOff() async throws {
        for title in ["Study", "Practice"] { _ = try await world.deps.weeklyGoals.addGoal(title: title, daysPerWeek: 2, targetValue: 20, unit: "min") }
        await world.await("the goals") { goals.state.goals.count == 3 }
        let page = try #require(await showHabit(nil))
        page.open(.days)
        #expect(page.option(.days, "days_3")?.enabled == false)
        #expect(page.limits.line == WeeklyGoalCopy.limitReached)
    }

    @Test func editingAHabitOpensItFilledInAndSavingKeepsItsHistory() async throws {
        let page = try #require(await showHabit(readId))
        #expect(page.sentence == "I will read 10 pages, every day.")
        page.pick(.amount, "20")
        page.done()
        try await world.await("the save") { try await world.habits().first?.targetValue == 20 }
        let read = try #require(try await world.habits().first)
        #expect(try await world.habits().count == 1)
        #expect(read.id == readId)
        // Today's tick is still there.
        #expect(try await world.database.habitEntryDao().forDate("2026-11-25").filter { $0.habitId == readId }.count == 1)
    }

    @Test func editingAGoalOpensItFilledInAndSavingKeepsItsId() async throws {
        let id = try #require(try await world.activeGoals().first).id
        let (page, _) = try #require(await showGoal(id))
        #expect(page.sentence == "I will exercise for 30 minutes, 4 days a week.")
        page.pick(.amount, "60")
        page.done()
        try await world.await("the save") { try await goalRows() == ["Exercise · 60 min · 4 days a week"] }
        #expect(try await world.activeGoals().map(\.id) == [id])
    }

    // Delete goal and its confirm (issue #165), on the promise. The goal's session is logged
    // first, so it holds no lock and only the usual question is asked.

    private func showExercise() async throws -> (id: Int, page: PromiseDriver, edit: WeeklyGoalEdit) {
        let id = try #require(try await world.activeGoals().first).id
        // The view model follows the lock: let it see the goal holding it, then no longer holding it.
        await world.await("the lock hold") { settings.lockHold.weeklyGoalHolds(id) }
        _ = try await world.deps.weeklyGoals.logToday(id)
        await world.await("the session") { !settings.lockHold.weeklyGoalHolds(id) }
        let (page, edit) = try #require(await showGoal(id))
        return (id, page, edit)
    }

    private func active(_ id: Int) async throws -> Bool {
        try await world.activeGoals().contains { $0.id == id }
    }

    @Test func deleteAsksFirstAndCancelKeepsTheGoal() async throws {
        let (id, page, edit) = try await showExercise()
        #expect(edit.deleteMessage == nil)
        #expect(page.model.canDone(taken: []))
        let remove = try #require(edit.page()?.remove)
        #expect(remove.label == "Delete goal")
        page.tapRemove()
        #expect(WeeklyGoalCopy.deleteTitle == "Delete this weekly goal?")
        #expect(edit.deleteMessage.map(plain) == "Exercise, 4 days a week will be removed from your weekly goals.")
        // Nothing is deleted before the answer.
        #expect(try await active(id))
        edit.cancelDelete()
        #expect(edit.deleteMessage == nil)
        #expect(try await active(id))
        #expect(closed.count == 0)
        // Still on the page, and it still works.
        #expect(page.canDone)
    }

    @Test func confirmingDeleteDeletesOnce() async throws {
        let (id, page, edit) = try await showExercise()
        page.tapRemove()
        edit.confirmDeleteGoal()
        try await world.await("the delete") { try await !active(id) && closed.count == 1 }
        #expect(edit.deleteMessage == nil)
        #expect(try await goalRows() == [])
        // A second answer, as from a double tap, deletes and closes nothing more.
        edit.confirmDeleteGoal()
        #expect(closed.count == 1)
    }

    @Test func theConfirmNamesTheSavedGoalNotTheUnsavedEdit() async throws {
        let (_, page, edit) = try await showExercise()
        page.pick(.activity, "Study")
        page.pickDays(6)
        page.tapRemove()
        #expect(edit.deleteMessage.map(plain) == "Exercise, 4 days a week will be removed from your weekly goals.")
    }
}
