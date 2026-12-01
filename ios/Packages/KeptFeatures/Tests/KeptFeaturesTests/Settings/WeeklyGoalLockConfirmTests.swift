import KeptAnalytics
import KeptCore
import KeptData
import Testing
@testable import KeptFeatures

/// Lowering or deleting a weekly goal that holds the lock goes through the lock-change confirm
/// (issue #165, Edge cases; story #175): the real `SettingsViewModel` and `WeeklyGoalsViewModel`
/// on an in-memory store, driven through what the edit page is drawn from (`WeeklyGoalEdit` and
/// `PromisePageModel`). Wednesday 25 November 2026, 9:00 am, inside the 7:00 am to 9:00 pm window;
/// the one daily habit is ticked, so "Exercise, 4 days a week" with nothing logged is what holds
/// the lock.
@MainActor
struct WeeklyGoalLockConfirmTests {
    private final class Closed {
        var count = 0
    }

    private let world: SettingsWorld
    private let settings: SettingsViewModel
    private let goals: WeeklyGoalsViewModel
    private let goalId: Int
    private let closed = Closed()

    init() async throws {
        world = try SettingsWorld("2026-11-25", "09:00")
        try await world.deps.prefs.updateSettings { s in
            var changed = s
            changed.onboardingDone = true
            return changed
        }
        let read = try await world.deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 1, unit: "")
        _ = try await world.deps.habits.markDone(habitId: read)
        goalId = try await world.database.weeklyGoalDao().insert(
            WeeklyGoalEntity(title: "Exercise", iconKey: "run", daysPerWeek: 4, createdAt: 0, effectiveFrom: "2026-11-01")
        )
        settings = world.settings()
        goals = world.goals()
    }

    private func locked() async throws -> Bool { try await world.locked() }
    private func days() async throws -> Int? { try await world.database.weeklyGoalDao().byId(goalId)?.daysPerWeek }
    private func active() async throws -> Bool { try await world.activeGoals().contains { $0.id == goalId } }
    private var lockEvents: [AnalyticsScalar?] { world.analytics.lockEvents }

    /// The edit page for the goal, up and loaded, with the lock hold it will be judged by already read.
    private func showEdit(expectHeld: Bool) async throws -> (page: PromiseDriver, edit: WeeklyGoalEdit) {
        let edit = WeeklyGoalEdit(goalId: goalId, vm: goals, settings: settings, onClose: { self.closed.count += 1 })
        await world.await("the edit page") { edit.page() != nil }
        await world.await("the lock hold") { settings.lockHold.weeklyGoalHolds(goalId) == expectHeld }
        let shown = try #require(edit.page())
        return (PromiseDriver(initial: shown.initial, limits: shown.limits, remove: shown.remove, onDone: shown.onDone, onClose: edit.close), edit)
    }

    @Test func fourToTwoWhileTheGoalHoldsTheLockAsksFirstAndCancelKeepsTheTargetAndTheLock() async throws {
        #expect(try await locked())
        let (page, _) = try await showEdit(expectHeld: true)
        page.pickDays(2)
        page.done()
        #expect(lockedNow == "Apps are locked right now")
        #expect(settings.pendingLockChange?.message == WeeklyGoalLockEdit.lowerWhileLocked)
        // Nothing is saved before the answer.
        #expect(try await days() == 4)
        settings.cancelPendingLockChange()
        #expect(settings.pendingLockChange == nil)
        #expect(try await days() == 4)
        #expect(try await locked())
        // The page stays open and usable.
        #expect(closed.count == 0)
        #expect(lockEvents.isEmpty)
        // Asked again, and this time confirmed.
        page.done()
        #expect(settings.pendingLockChange?.message == WeeklyGoalLockEdit.lowerWhileLocked)
        settings.confirmPendingLockChange()
        try await world.await("the save") { try await days() == 2 }
        // Needs 2 with 4 days left: the lock lifts.
        #expect(try await !locked())
        await world.await("the page to close") { closed.count == 1 }
        #expect(lockEvents == [.string("weekly_goal")])
    }

    @Test func sevenToFiveAsksTooAndConfirmingKeepsTheLockBecause5AreStillNeededIn4Days() async throws {
        _ = try await world.deps.weeklyGoals.updateGoal(id: goalId, title: "Exercise", daysPerWeek: 7, targetValue: nil, unit: nil)
        await world.await("the goal") { goals.state.goals.first?.daysPerWeek == 7 }
        let (page, _) = try await showEdit(expectHeld: true)
        page.pickDays(5)
        page.done()
        #expect(settings.pendingLockChange?.message == WeeklyGoalLockEdit.lowerWhileLocked)
        settings.confirmPendingLockChange()
        try await world.await("the save") { try await days() == 5 }
        // Needed is not below remaining, so the lock stays.
        #expect(try await locked())
    }

    @Test func deletingTheGoalWhileItHoldsTheLockAsksTheSameWayOnce() async throws {
        let (page, edit) = try await showEdit(expectHeld: true)
        page.tapRemove()
        #expect(settings.pendingLockChange?.message == WeeklyGoalLockEdit.deleteWhileLocked)
        // "Delete this weekly goal?" does not ask as well.
        #expect(edit.deleteMessage == nil)
        settings.cancelPendingLockChange()
        #expect(try await active())
        #expect(try await locked())
        #expect(closed.count == 0)
        page.tapRemove()
        settings.confirmPendingLockChange()
        try await world.await("the delete") { try await !active() }
        #expect(try await !locked())
        await world.await("the page to close") { closed.count == 1 }
        #expect(lockEvents == [.string("weekly_goal")])
    }

    @Test func raisingTheTargetOrRenamingTheGoalAsksNothingEvenWhileItHoldsTheLock() async throws {
        let (page, _) = try await showEdit(expectHeld: true)
        page.pickDays(6)
        page.done()
        #expect(settings.pendingLockChange == nil)
        try await world.await("the save") { try await days() == 6 }
        await world.await("the page to close") { closed.count == 1 }
        #expect(try await locked())
        #expect(lockEvents.isEmpty)
    }

    @Test func raisingATargetSoTodayBecomesMustDoLocksWithNoConfirm() async throws {
        _ = try await world.deps.weeklyGoals.updateGoal(id: goalId, title: "Exercise", daysPerWeek: 2, targetValue: nil, unit: nil)
        await world.await("the goal") { goals.state.goals.first?.daysPerWeek == 2 }
        #expect(try await !locked())
        let (page, _) = try await showEdit(expectHeld: false)
        page.pickDays(4)
        page.done()
        #expect(settings.pendingLockChange == nil)
        try await world.await("the save") { try await days() == 4 }
        // The lock is on from the next look.
        #expect(try await locked())
    }

    @Test func loweringOrDeletingAGoalThatDoesNotHoldTheLockAsksOnlyTheUsualDeleteQuestion() async throws {
        // Its session is logged: today is no longer its must-do day.
        await world.await("the lock hold") { settings.lockHold.weeklyGoalHolds(goalId) }
        _ = try await world.deps.weeklyGoals.logToday(goalId)
        #expect(try await !locked())
        let (page, edit) = try await showEdit(expectHeld: false)
        page.tapRemove()
        #expect(settings.pendingLockChange == nil)
        #expect(edit.deleteMessage != nil)
        edit.cancelDelete()
        page.pickDays(2)
        page.done()
        #expect(settings.pendingLockChange == nil)
        try await world.await("the save") { try await days() == 2 }
        #expect(lockEvents.isEmpty)
    }

    @Test func afterTheGiveUpTimeTheGoalHoldsNothingSoLoweringItAsksNothing() async throws {
        world.goTo("2026-11-25", "21:30")
        #expect(try await !locked())
        let (page, _) = try await showEdit(expectHeld: false)
        page.pickDays(2)
        page.done()
        #expect(settings.pendingLockChange == nil)
        try await world.await("the save") { try await days() == 2 }
    }

    @Test func aGoalRemovedElsewhereWhileItsEditPageIsOpenClosesThePageAndALateSaveChangesNothing() async throws {
        let (_, edit) = try await showEdit(expectHeld: true)
        try await world.deps.weeklyGoals.removeGoal(goalId)
        // The screen closes the page when `gone` turns true.
        await world.await("the goal to go") { edit.gone }
        edit.closeIfGone()
        #expect(closed.count == 1)
        #expect(try await !world.deps.weeklyGoals.updateGoal(id: goalId, title: "Exercise", daysPerWeek: 2, targetValue: nil, unit: nil))
        #expect(try await days() == 4)
        #expect(settings.pendingLockChange == nil)
    }

    @Test func thePagesOwnRuleGoneOnlyOnceTheGoalWasSeenAndIsNoLongerThere() {
        #expect(WeeklyGoalEditGone.of(loaded: true, goalId: 1, present: false, seenBefore: true))
        // Still loading.
        #expect(!WeeklyGoalEditGone.of(loaded: false, goalId: 1, present: false, seenBefore: false))
        // Not yet read.
        #expect(!WeeklyGoalEditGone.of(loaded: true, goalId: 1, present: false, seenBefore: false))
        #expect(!WeeklyGoalEditGone.of(loaded: true, goalId: 1, present: true, seenBefore: true))
        // A new goal's page.
        #expect(!WeeklyGoalEditGone.of(loaded: true, goalId: nil, present: false, seenBefore: false))
    }

    @Test func aHeldSaveDoesNotLatchThePageTheDraftPassedOnIsTheOneOnScreen() {
        var asked: [PromiseDraft] = []
        var closedPage = 0
        let page = PromiseDriver(
            initial: PromiseRules.ofGoal(title: "Exercise", days: 4, target: 30, unit: "min"), limits: PromiseLimits.savedGoal(1),
            onDone: { d, _ in asked.append(d) }, onClose: { closedPage += 1 }
        )
        page.pickDays(2)
        page.done()
        page.done()
        // Each tap asks again: the confirm may have been cancelled.
        #expect(asked.map(\.days) == [2, 2])
        // No cheer, so no Sprig.
        #expect(!page.model.cheering)
        #expect(closedPage == 0)
    }
}
