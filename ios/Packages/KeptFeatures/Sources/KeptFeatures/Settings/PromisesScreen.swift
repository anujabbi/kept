// Port of feature/settings/PromisesScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

extension HabitEntity {
    /// A daily habit as a card of Your promises (#236).
    public func promise() -> PromiseItem {
        PromiseItem(
            id: id, days: nil, title: title, iconKey: iconKey,
            amount: PromiseListCopy.habitAmount(photo: proofType == .photo, target: targetValue, unit: unit), order: sortOrder
        )
    }
}

extension WeeklyGoalEntity {
    /// A weekly goal as a card of Your promises (#236).
    public func promise() -> PromiseItem {
        PromiseItem(
            id: id, days: daysPerWeek, title: title, iconKey: iconKey,
            amount: PromiseListCopy.goalAmount(title: title, target: targetValue, unit: unit), order: sortOrder
        )
    }
}

/// Settings → Your promises (#236): every daily habit and weekly goal in one list, in the person's
/// own order. A card opens its promise to change it (`onEditHabit` or `onEditGoal`); "Add a habit"
/// opens a new one (`onAdd`).
public struct PromisesScreen: View {
    private let onBack: () -> Void
    private let onAdd: () -> Void
    private let onEditHabit: (Int) -> Void
    private let onEditGoal: (Int) -> Void
    @State private var vm: SettingsViewModel
    @State private var goals: WeeklyGoalsViewModel

    public init(
        deps: Dependencies,
        onBack: @escaping () -> Void,
        onAdd: @escaping () -> Void,
        onEditHabit: @escaping (Int) -> Void,
        onEditGoal: @escaping (Int) -> Void
    ) {
        self.onBack = onBack
        self.onAdd = onAdd
        self.onEditHabit = onEditHabit
        self.onEditGoal = onEditGoal
        _vm = State(initialValue: SettingsViewModel(deps: deps))
        _goals = State(initialValue: WeeklyGoalsViewModel(deps: deps))
    }

    public var body: some View {
        Group {
            // Both stores load after the first frame; wait rather than show half a list.
            if let items = Self.items(s: vm.state, g: goals.state) {
                PromisesContent(items: items, onBack: onBack, onAdd: onAdd, onOpen: { Self.open($0, onEditHabit: onEditHabit, onEditGoal: onEditGoal) })
            } else {
                D.cream
            }
        }
        .task { await vm.run() }
        .task { await goals.run() }
    }

    /// A tap on a card: a weekly goal opens its goal page, a daily habit its habit page.
    static func open(_ item: PromiseItem, onEditHabit: (Int) -> Void, onEditGoal: (Int) -> Void) {
        if item.weekly { onEditGoal(item.id) } else { onEditHabit(item.id) }
    }

    /// The list once both stores have been read: every habit and goal as a card, in the person's order.
    static func items(s: SettingsUi, g: WeeklyGoalsUi) -> [PromiseItem]? {
        guard s.loaded, g.loaded else { return nil }
        return PromiseList.ordered(s.habits.map { $0.promise() } + g.goals.map { $0.promise() })
    }
}

/// The page, built like onboarding's habit step (`A10`): back arrow, "Your promises" and its line,
/// then a card per promise with its icon, name, amount, how-often chip and a chevron; the dashed
/// "Add a habit" row (or, with both sides full, why not); and the count, "4 daily habits · 2 weekly
/// goals". All of it scrolls; from font 1.5 the title scrolls with it.
public struct PromisesContent: View {
    private let items: [PromiseItem]
    private let onBack: () -> Void
    private let onAdd: () -> Void
    private let onOpen: (PromiseItem) -> Void

    public init(items: [PromiseItem], onBack: @escaping () -> Void, onAdd: @escaping () -> Void, onOpen: @escaping (PromiseItem) -> Void) {
        self.items = items
        self.onBack = onBack
        self.onAdd = onAdd
        self.onOpen = onOpen
    }

    public var body: some View {
        let daily = items.filter { !$0.weekly }.count
        let weekly = items.count - daily
        StepPage(header: .back(onBack: onBack), title: PromiseListCopy.title, line: PromiseListCopy.line) {
            ForEach(items, id: \.key) { item in
                PromiseRow(p: item) { onOpen(item) }
            }
            if PromiseList.canAdd(daily: daily, weekly: weekly) {
                DashedAddRow(label: PromiseListCopy.add, tag: "promises_add", onClick: onAdd)
            } else {
                KeptText(PromiseListCopy.full, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4).padding(.vertical, 8)
                    .accessibilityIdentifier("promises_full")
            }
            KeptText(PromiseListCopy.count(daily: daily, weekly: weekly), style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold, textAlign: .center)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
                .accessibilityIdentifier("promises_count")
        }
        .accessibilityIdentifier("promises_page")
    }
}

/// One promise (`PromiseCard`): the whole card, its chip included, is one button that VoiceOver
/// reads as the name, the amount and how often.
struct PromiseRow: View {
    let p: PromiseItem
    let onClick: () -> Void

    var body: some View {
        PromiseCard(
            icon: HabitIcons.daybreak(p.iconKey),
            title: p.title,
            detail: p.amount,
            action: .clickable(onClickLabel: PromiseListCopy.change, onClick: onClick),
            tag: "promise_\(p.key)",
            chip: { CadenceChip(label: p.chip, tag: "promise_\(p.key)_chip") },
            trailing: { Icon(DaybreakIcons.Chevron, tint: D.faint).frame(width: 18, height: 18) }
        )
    }
}
