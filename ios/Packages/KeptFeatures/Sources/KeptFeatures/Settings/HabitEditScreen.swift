// Port of feature/settings/HabitEditScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

/// What an edit page hands the promise page: the promise it opens on, what the days list allows,
/// the way out under Done, and where Done sends the promise.
struct PromiseEditPage {
    var initial: PromiseDraft
    var limits: PromiseLimits
    var remove: PromiseRemove?
    var onDone: (PromiseDraft, @escaping () -> Void) -> Void
}

/// What the Add habit and Edit habit page does, apart from drawing: which promise it opens on,
/// where Done sends it, and that it closes once. On Android this is the body of the
/// `HabitEditScreen` composable; here it stands apart so it can be driven without a screen.
@MainActor
final class HabitEdit {
    let habitId: Int?
    private let vm: SettingsViewModel
    private let goals: WeeklyGoalsViewModel
    private let onClose: () -> Void
    /// Close once: a second tap on Remove while the page is leaving must not remove or pop again.
    private(set) var closed = false
    /// The habit as last seen: once it becomes a weekly goal (#236) it leaves the habits, and the
    /// page stays on it while Sprig cheers.
    private var seen: HabitEntity?

    init(habitId: Int?, vm: SettingsViewModel, goals: WeeklyGoalsViewModel, onClose: @escaping () -> Void) {
        self.habitId = habitId
        self.vm = vm
        self.goals = goals
        self.onClose = onClose
    }

    func close() {
        if !closed {
            closed = true
            onClose()
        }
    }

    /// The promise page to show, or nil while the habits and goals are still loading: they load
    /// after the first frame, and the page waits for them rather than open on empty lists.
    func page() -> PromiseEditPage? {
        let s = vm.state
        let g = goals.state
        if let current = s.habits.first(where: { $0.id == habitId }) { seen = current }
        let habit = seen
        if !s.loaded || !g.loaded || (habitId != nil && habit == nil) { return nil }
        guard let habit else {
            return PromiseEditPage(
                initial: PromiseRules.fresh(taken: s.habits.map(\.title) + g.goals.map(\.title), days: nil),
                limits: PromiseLimits.new(daily: s.habits.count, weekly: g.goals.count),
                onDone: { d, saved in
                    if d.weekly { self.goals.add(d) } else { self.vm.addHabit(d.habit()) }
                    saved()
                }
            )
        }
        return PromiseEditPage(
            initial: PromiseRules.ofHabit(title: habit.title, proof: habit.proofType, target: habit.targetValue, unit: habit.unit),
            limits: PromiseLimits.savedHabit(daily: s.habits.count, weekly: g.goals.count),
            remove: PromiseRemove(label: HabitsCopy.remove, allowed: HabitLimits.canRemove(s.habits.count), note: HabitsCopy.keepOne) {
                if !self.closed { self.vm.requestRemoveHabit(id: habit.id, onRemoved: self.close) }
            },
            onDone: { d, saved in
                if d.weekly {
                    self.vm.requestToWeekly(habitId: habit.id, d: d, onSaved: saved)
                } else {
                    self.vm.saveHabit(h: habit, d: d.habit())
                    saved()
                }
            }
        )
    }
}

/// Add a habit, or edit habit `habitId`, on the promise (#218). A new promise starts every day;
/// picking a day count saves it as a weekly goal instead. An existing habit opens filled in and
/// saving keeps its history; picking a day count makes it a weekly goal (#236), through the
/// lock-change confirm when that would open apps today. "Remove habit" goes through the
/// lock-window confirm (issue #1); the last habit cannot be removed and says why.
public struct HabitEditScreen: View {
    @State private var vm: SettingsViewModel
    @State private var goals: WeeklyGoalsViewModel
    @State private var edit: HabitEdit

    public init(deps: Dependencies, habitId: Int?, onClose: @escaping () -> Void) {
        let vm = SettingsViewModel(deps: deps)
        let goals = WeeklyGoalsViewModel(deps: deps)
        _vm = State(initialValue: vm)
        _goals = State(initialValue: goals)
        _edit = State(initialValue: HabitEdit(habitId: habitId, vm: vm, goals: goals, onClose: onClose))
    }

    public var body: some View {
        Group {
            if let page = edit.page() {
                PromisePage(initial: page.initial, limits: page.limits, onDone: page.onDone, onClose: edit.close, form: goals.state.form, remove: page.remove)
            } else {
                DaybreakColors.cream
            }
        }
        .background { LockChangeConfirmDialog(vm: vm) }
        .task { await vm.run() }
        .task { await goals.run() }
    }
}
