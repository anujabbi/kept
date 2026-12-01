// Port of core/domain/PromiseList.kt.

/// Your promises (#236): one list in Settings for every daily habit and weekly goal, styled like
/// onboarding's habit step, and the rules for moving one between every day and some days a week.
public enum PromiseListCopy {
    /// The Settings row, and the page's title.
    public static let title = "Your promises"
    public static let line = "Tap one to change it, even how often."
    public static let add = "Add a habit"

    /// Where "Add a habit" was, when both sides are full.
    public static let full =
        "That's the limit: \(HabitLimits.maxHabits) habits and \(WeeklyGoalRules.maxGoals) weekly goals. Remove one to add another."

    /// What VoiceOver says a card does.
    public static let change = "Change"

    /// The Settings row's value: every promise.
    public static func rowValue(daily: Int, weekly: Int) -> String { String(daily + weekly) }

    /// The Settings row's line: "4 every day, 2 weekly".
    public static func rowHint(daily: Int, weekly: Int) -> String { "\(daily) every day, \(weekly) weekly" }

    /// Under the list, worded as onboarding's footer: "4 daily habits · 2 weekly goals".
    public static func count(daily: Int, weekly: Int) -> String {
        var parts: [String] = []
        if daily > 0 { parts.append("\(daily) daily \(daily == 1 ? "habit" : "habits")") }
        if weekly > 0 { parts.append("\(weekly) weekly \(weekly == 1 ? "goal" : "goals")") }
        return parts.joined(separator: " · ")
    }

    /// A daily habit's amount line: "10 pages", "30 min", "Once a day", "Photo check-in", "Tap when done".
    public static func habitAmount(photo: Bool, target: Int, unit: String) -> String {
        if photo { return photoCheckIn }
        if KotlinText.isBlank(unit) || unit == HabitDraft.checkIn { return tapWhenDone }
        return HabitDraft.amount(target: target, unit: unit)
    }

    /// A weekly goal's amount line: its target ("30 min", "1 time"); a goal with none is Tidy room's
    /// "Photo check-in" or "Tap when done".
    public static func goalAmount(title: String, target: Int?, unit: String?) -> String {
        WeeklyGoalCopy.target(value: target, unit: unit)
            ?? (PromiseRules.presets.contains { $0.photo && $0.title == title } ? photoCheckIn : tapWhenDone)
    }

    private static let photoCheckIn = "Photo check-in"
    private static let tapWhenDone = "Tap when done"
}

/// One card of Your promises: a daily habit (`days` nil) or a weekly goal, with the place it holds
/// in the person's own `order`, which daily habits and weekly goals share.
public struct PromiseItem: Equatable, Sendable {
    public var id: Int
    public var days: Int?
    public var title: String
    public var iconKey: String
    public var amount: String
    public var order: Int

    public init(id: Int, days: Int?, title: String, iconKey: String, amount: String, order: Int) {
        self.id = id
        self.days = days
        self.title = title
        self.iconKey = iconKey
        self.amount = amount
        self.order = order
    }

    public var weekly: Bool { days != nil }

    /// Unique across both kinds, for list identity and accessibility identifiers: "habit_4", "goal_2".
    public var key: String { "\(weekly ? "goal" : "habit")_\(id)" }

    /// The how-often chip: "Every day", "4 days a week".
    public var chip: String { OnboardingCopy.cadence(days) }
}

public enum PromiseList {
    /// The person's own order; a daily habit before a weekly goal at the same place, then oldest first.
    public static func ordered(_ items: [PromiseItem]) -> [PromiseItem] {
        // Items that tie on all three keep the order they came in.
        items.enumerated().sorted { a, b in
            let x = a.element, y = b.element
            if x.order != y.order { return x.order < y.order }
            if x.weekly != y.weekly { return !x.weekly }
            if x.id != y.id { return x.id < y.id }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// "Add a habit" offers a row while either side has room; the promise greys out the full side.
    public static func canAdd(daily: Int, weekly: Int) -> Bool { HabitLimits.canAdd(daily) || WeeklyGoalRules.canAdd(weekly) }
}

/// Moving a saved promise between every day and some days a week (#236). Nothing is deleted: the
/// old row is set inactive, as removing it does, so its past days stay in History, and the new row
/// takes its place in the list.
///
/// Every day → N days a week: the goal counts from the day the habit was set (or today, if that is
/// later), so its first week is not cut short, and the days done earlier this week carry over as
/// logged sessions (owner's decision). Mon and Tue done, switched on Wednesday to 4 days a week,
/// is 2 of 4.
///
/// N days a week → every day: a session logged today makes today done.
public enum PromiseSwitch {
    /// The lock-change confirm's question for a switch that would open apps today.
    public static let toWeeklyWhileLocked =
        "Your apps are locked right now. Making this habit weekly can open them early. Still change it?"

    /// The day the new goal counts from: the habit's own start, never later than `today`.
    public static func goalStart(habitStart: LocalDate, today: LocalDate) -> LocalDate { min(habitStart, today) }

    /// Of the days the habit was done, those in this week up to `today`: the sessions the goal starts with.
    public static func carried(done: some Collection<LocalDate>, today: LocalDate) -> Set<LocalDate> {
        let start = WeeklyGoalRules.weekStart(today)
        return Set(done.filter { !$0.isBefore(start) && !$0.isAfter(today) })
    }

    /// The new goal's week right after the switch.
    public static func weekAfter(days: Int, habitStart: LocalDate, done: some Collection<LocalDate>, today: LocalDate) -> WeeklyGoalRules.Week {
        WeeklyGoalRules.week(
            goal: WeeklyGoalRules.Goal(daysPerWeek: days, effectiveFrom: goalStart(habitStart: habitStart, today: today)),
            sessionDates: carried(done: done, today: today),
            today: today
        )
    }

    /// Whether making a habit weekly can open apps today, while the daily lock holds: the habit is
    /// not done today, so it was holding the lock, and today is not a must-do day for the new goal,
    /// so the goal will not hold it.
    public static func opensLock(doneToday: Bool, after: WeeklyGoalRules.Week) -> Bool { !doneToday && !after.isMustDay }
}
