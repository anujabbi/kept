// Port of feature/settings/WeeklyGoalEditScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// What the Add weekly goal and Edit weekly goal page does, apart from drawing: which promise it
/// opens on, where Done and Delete send it, the delete question, and that it closes once. On
/// Android this is the body of the `WeeklyGoalEditScreen` composable; here it stands apart so it
/// can be driven without a screen.
@MainActor @Observable
final class WeeklyGoalEdit {
    let goalId: Int?
    @ObservationIgnored private let vm: WeeklyGoalsViewModel
    @ObservationIgnored private let settings: SettingsViewModel
    @ObservationIgnored private let onClose: () -> Void
    /// Close once: a second tap while the page is leaving must not save, delete or pop again.
    @ObservationIgnored private(set) var closed = false
    /// "Delete this weekly goal?" is open.
    private(set) var confirmDelete = false
    /// This page made the goal a daily habit: it stays on the page, as last seen, while Sprig cheers.
    private var switched = false
    /// Seen once, then gone: removed from somewhere else (or by this page, which is closing anyway).
    @ObservationIgnored private var seen: WeeklyGoalEntity?

    init(goalId: Int?, vm: WeeklyGoalsViewModel, settings: SettingsViewModel, onClose: @escaping () -> Void) {
        self.goalId = goalId
        self.vm = vm
        self.settings = settings
        self.onClose = onClose
    }

    func close() {
        if !closed {
            closed = true
            onClose()
        }
    }

    private var current: WeeklyGoalEntity? {
        let current = vm.state.goals.first { $0.id == goalId }
        if let current { seen = current }
        return current
    }

    /// The goal the page is on: the stored one, or the one this page just made a daily habit.
    var goal: WeeklyGoalEntity? { current ?? (switched ? seen : nil) }

    /// A goal removed elsewhere while this page is open: nothing is left to edit, and a save would
    /// change nothing.
    var gone: Bool {
        let present = current != nil
        return !switched && WeeklyGoalEditGone.of(loaded: vm.state.loaded, goalId: goalId, present: present, seenBefore: seen != nil)
    }

    /// Closes the page once its goal has gone away under it.
    func closeIfGone() {
        if gone { close() }
    }

    /// The promise page to show, or nil while the goals and habits are still loading: they load
    /// after the first frame, and the page waits rather than open on empty lists.
    func page() -> PromiseEditPage? {
        let s = vm.state
        let habits = settings.state
        let goal = goal
        if !s.loaded || !habits.loaded || (goalId != nil && goal == nil) { return nil }
        guard let goal else {
            return PromiseEditPage(
                initial: PromiseRules.fresh(taken: habits.habits.map(\.title) + s.goals.map(\.title), days: WeeklyGoalRules.defaultDays),
                limits: PromiseLimits.new(daily: habits.habits.count, weekly: s.goals.count),
                onDone: { d, saved in
                    if d.weekly { self.vm.add(d) } else { self.settings.addHabit(d.habit()) }
                    saved()
                }
            )
        }
        return PromiseEditPage(
            initial: PromiseRules.ofGoal(title: goal.title, days: goal.daysPerWeek, target: goal.targetValue, unit: goal.unit),
            limits: PromiseLimits.savedGoal(habits.habits.count),
            remove: PromiseRemove(label: WeeklyGoalCopy.delete, allowed: true) { self.remove(goal) },
            onDone: { d, saved in self.save(goal: goal, d: d, saved: saved) }
        )
    }

    /// Done on a saved goal. "Every day" makes it a daily habit (#236), which never opens the lock,
    /// so it never asks. Lowering its days a week while it holds the lock goes through the
    /// lock-change confirm: Cancel keeps the goal as it is and the page open, with no cheer.
    private func save(goal: WeeklyGoalEntity, d: PromiseDraft, saved: @escaping () -> Void) {
        if !d.weekly {
            switched = true
            settings.toDaily(goalId: goal.id, d: d)
            saved()
        } else {
            settings.requestWeeklyGoalChange(goalId: goal.id, savedDays: goal.daysPerWeek, newDays: d.days) {
                if !self.closed {
                    self.vm.save(id: goal.id, d: d)
                    saved()
                }
            }
        }
    }

    /// "Delete goal". A delete held for the lock-change confirm is asked there, once; otherwise
    /// "Delete this weekly goal?" asks here.
    private func remove(_ goal: WeeklyGoalEntity) {
        if closed { return }
        if settings.weeklyGoalConfirm(goalId: goal.id, savedDays: goal.daysPerWeek, newDays: nil) != nil {
            settings.requestWeeklyGoalChange(goalId: goal.id, savedDays: goal.daysPerWeek, newDays: nil) {
                if !self.closed {
                    self.vm.remove(goal.id)
                    self.close()
                }
            }
        } else {
            confirmDelete = true
        }
    }

    /// The delete question's line: it names the saved goal, not the unsaved edit.
    var deleteMessage: String? {
        guard confirmDelete, let goal else { return nil }
        return WeeklyGoalCopy.deleteBody(name: goal.title, days: goal.daysPerWeek)
    }

    /// The red "Delete goal" on the question.
    func confirmDeleteGoal() {
        let goal = goal
        confirmDelete = false
        if !closed, let goal {
            vm.remove(goal.id)
            close()
        }
    }

    func cancelDelete() {
        confirmDelete = false
    }
}

/// Add a weekly goal, or edit goal `goalId`, on the promise (#218). A new promise starts at
/// `WeeklyGoalRules.defaultDays` a week; picking "Every day" saves it as a daily habit instead.
/// An existing goal opens filled in and saving keeps this week's sessions; picking "Every day"
/// makes it a daily habit (#236), done today when today's session is logged. That never opens the
/// lock, so it never asks.
///
/// While the goal holds the lock (today is its must-do day and the daily lock is in force),
/// lowering its days a week or deleting it goes through the lock-change confirm instead
/// (`SettingsViewModel.requestWeeklyGoalChange`, issue #165): Cancel keeps the goal as it is and
/// the page open, with no cheer. Otherwise deleting asks "Delete this weekly goal?" first.
///
/// A goal removed elsewhere while this page is open closes the page: nothing is left to edit, and
/// a save would change nothing. A goal this page made a daily habit stays on the page, as last
/// seen, while Sprig cheers.
public struct WeeklyGoalEditScreen: View {
    @State private var vm: WeeklyGoalsViewModel
    @State private var settings: SettingsViewModel
    @State private var edit: WeeklyGoalEdit

    public init(deps: Dependencies, goalId: Int?, onClose: @escaping () -> Void) {
        let vm = WeeklyGoalsViewModel(deps: deps)
        let settings = SettingsViewModel(deps: deps)
        _vm = State(initialValue: vm)
        _settings = State(initialValue: settings)
        _edit = State(initialValue: WeeklyGoalEdit(goalId: goalId, vm: vm, settings: settings, onClose: onClose))
    }

    public var body: some View {
        Group {
            if let page = edit.page() {
                PromisePage(initial: page.initial, limits: page.limits, onDone: page.onDone, onClose: edit.close, form: vm.state.form, remove: page.remove)
            } else {
                D.cream
            }
        }
        .onChange(of: edit.gone, initial: true) { edit.closeIfGone() }
        // One dialog at a time: the lock-change confirm, or the delete question.
        .keptDialog(isPresented: settings.pendingLockChange != nil || edit.deleteMessage != nil) {
            if let pending = settings.pendingLockChange {
                LockChangeConfirm(message: pending.message, onConfirm: settings.confirmPendingLockChange, onCancel: settings.cancelPendingLockChange)
            } else if let message = edit.deleteMessage {
                DeleteGoalConfirm(message: message, onConfirm: edit.confirmDeleteGoal, onCancel: edit.cancelDelete)
            }
        }
        .task { await vm.run() }
        .task { await settings.run() }
    }
}

/// Whether the edit page's goal has gone away under it: the goals are loaded, the page is for an
/// existing goal, that goal was there and no longer is. Before it has been seen the page is still
/// waiting for its first read, and an unknown id simply stays blank, as before.
public enum WeeklyGoalEditGone {
    public static func of(loaded: Bool, goalId: Int?, present: Bool, seenBefore: Bool) -> Bool {
        loaded && goalId != nil && !present && seenBefore
    }
}

/// "Delete this weekly goal?": the settings confirm's cream card, a red "Delete goal" and "Cancel".
struct DeleteGoalConfirm: View {
    let message: String
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        KeptAlertDialog(onDismissRequest: onCancel, title: WeeklyGoalCopy.deleteTitle, text: {
            KeptText(message, style: DaybreakType.body, color: D.muted).accessibilityIdentifier("goal_delete_message")
        }, buttons: {
            DialogButton(text: WeeklyGoalCopy.cancel, color: D.ink, tag: "goal_delete_cancel", onClick: onCancel)
            DialogButton(text: WeeklyGoalCopy.delete, color: D.danger, tag: "goal_delete_confirm", onClick: onConfirm)
        })
    }
}
