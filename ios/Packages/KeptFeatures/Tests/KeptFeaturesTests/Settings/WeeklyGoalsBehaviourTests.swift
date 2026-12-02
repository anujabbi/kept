import KeptCore
import KeptData
import KeptUI
import Testing
@testable import KeptFeatures

/// What a weekly promise stores (issue #165, story #173). The goal is set on the promise (#218):
/// `PromiseBehaviourTests`; it is listed in Your promises (#236): `PromisesBehaviourTests`.
@MainActor
struct WeeklyGoalsBehaviourTests {
    private let world: SettingsWorld
    private let vm: WeeklyGoalsViewModel

    // Saturday 21 November 2026.
    init() throws {
        world = try SettingsWorld("2026-11-21", "12:00")
        vm = WeeklyGoalsViewModel(deps: world.deps)
    }

    private func active() async throws -> [WeeklyGoalEntity] { try await world.activeGoals() }

    /// The goal as its card in Your promises (#236) reads: name, amount, how often.
    private func card(_ g: WeeklyGoalEntity) -> String {
        let p = g.promise()
        return plain("\(p.title) · \(p.amount) · \(p.chip)")
    }

    @Test func savingExercise4StoresOneActiveGoalFromToday() async throws {
        await vm.add(PromiseRules.fresh(taken: [String](), days: 4)).value
        let all = try await active()
        let goal = try #require(all.first)
        #expect(all.count == 1)
        #expect(goal.title == "Exercise")
        #expect(goal.daysPerWeek == 4)
        #expect(goal.isActive)
        #expect(goal.effectiveFrom == "2026-11-21")
        #expect(goal.iconKey == HabitIconRules.forName("Exercise"))
        #expect(goal.iconKey == "run")
        #expect(card(goal) == "Exercise · 30 min · 4 days a week")
    }

    @Test func addingThenEditingTheTargetUpdatesTheListRow() async throws {
        await vm.add(PromiseRules.fresh(taken: [String](), days: 4)).value
        let goal = try #require(try await active().first)
        #expect(goal.targetValue == 30)
        #expect(goal.unit == "min")
        #expect(card(goal) == "Exercise · 30 min · 4 days a week")
        let opened = PromiseRules.ofGoal(title: goal.title, days: goal.daysPerWeek, target: goal.targetValue, unit: goal.unit)
        #expect(plain(opened.sentence) == "I will exercise for 30 minutes, 4 days a week.")
        await vm.save(id: goal.id, d: opened.withTarget(45)).value
        let saved = try await active()
        #expect(saved.map(card) == ["Exercise · 45 min · 4 days a week"])
    }

    @Test func aCustomNameIsSavedTrimmedWithItsIcon() async throws {
        await vm.add(PromiseDraft(activity: "  Call grandma ", days: 1)).value
        let all = try await active()
        let goal = try #require(all.first)
        #expect(all.count == 1)
        #expect(goal.title == "Call grandma")
        #expect(goal.iconKey == HabitIconRules.fallback)
        #expect(goal.daysPerWeek == 1)
    }

    @Test func aDraftWithNoActivityStoresNothing() async throws {
        await vm.add(PromiseDraft(activity: "   ", days: 4)).value
        #expect(try await active() == [])
        await vm.add(PromiseDraft(activity: "Read", days: 2)).value
        let id = try #require(try await active().first).id
        await vm.save(id: id, d: PromiseDraft(activity: "", days: 5)).value
        let kept = try await active()
        #expect(kept.map(\.title) == ["Read"])
        #expect(kept.map(\.daysPerWeek) == [2])
    }

    @Test func editingChangesTheGoalAndTheListAndKeepsThisWeeksSessions() async throws {
        world.goTo("2026-11-09", "12:00") // set the week before last
        await vm.add(PromiseDraft(activity: "Exercise", days: 4)).value
        let id = try #require(try await active().first).id
        world.goTo("2026-11-16", "12:00") // Monday
        #expect(try await world.deps.weeklyGoals.logToday(id))
        world.goTo("2026-11-18", "12:00") // Wednesday
        #expect(try await world.deps.weeklyGoals.logToday(id))

        await vm.save(id: id, d: PromiseDraft(activity: "Swim", days: 2)).value

        let all = try await active()
        let goal = try #require(all.first)
        #expect(all.count == 1)
        #expect(goal.id == id)
        #expect(goal.title == "Swim")
        #expect(goal.daysPerWeek == 2)
        // The start date does not move.
        #expect(goal.effectiveFrom == "2026-11-09")
        #expect(card(goal) == "Swim · 20 min · 2 days a week")
        let week = try #require(try await world.deps.weeklyGoals.thisWeek().first).week
        // Both sessions are still counted.
        #expect(week.done == 2)
        #expect(week.target == 2)
        #expect(try await world.database.weeklyGoalEntryDao().between(from: "2026-11-15", to: "2026-11-21").count == 2)
    }

    @Test func deletingRemovesTheGoalFromTheListAndMakesRoom() async throws {
        for title in ["Exercise", "Read", "Study"] { await vm.add(PromiseDraft(activity: title, days: 3)).value }
        await vm.add(PromiseDraft(activity: "Practice", days: 3)).value
        // A fourth is not stored.
        #expect(try await active().map(\.title) == ["Exercise", "Read", "Study"])
        await vm.remove(try await active()[1].id).value
        #expect(try await active().map(\.title) == ["Exercise", "Study"])
        await vm.add(PromiseDraft(activity: "Practice", days: 3)).value
        #expect(try await active().map(\.title) == ["Exercise", "Study", "Practice"])
    }

    /// Every tappable part of the delete confirm has words for VoiceOver and is 48pt to touch.
    @Test func theDeleteConfirmIsAccessible() {
        for (text, color) in [(WeeklyGoalCopy.cancel, DaybreakColors.ink), (WeeklyGoalCopy.delete, DaybreakColors.danger)] {
            #expect(!text.isEmpty)
            let size = settingsDrawnSize(DialogButton(text: text, color: color, onClick: {}))
            #expect(size.width >= 48, "'\(text)' is \(size.width)pt wide")
            #expect(size.height >= 48, "'\(text)' is \(size.height)pt tall")
        }
    }
}
