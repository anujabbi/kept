// Port of core/domain/WeeklyGoalSetup.kt.

/// Weekly goals' copy (issue #165, story #173); they are made on the promise (#218) and listed in Your promises (#236).
public enum WeeklyGoalCopy {
    public static let nbsp: Character = "\u{00A0}"

    /// Add from Home's weekly section.
    public static let add = "Add a weekly goal"

    /// At the limit: why a fourth cannot be added.
    public static let limitReached = "That's the limit: \(WeeklyGoalRules.maxGoals) weekly goals. Remove one to add another."

    /// A goal's target as it reads beside its cadence: "30 min", "10 pages", "1 time", "3 times";
    /// nil for a goal with none. As `HabitDraft.amount`, except one time is "1 time", never
    /// "Once a day", which would contradict "4 days a week". Never wraps.
    public static func target(value: Int?, unit: String?) -> String? {
        guard let value, let unit else { return nil }
        if value == 1 && unit == HabitDraft.times { return "1\(nbsp)time" }
        return HabitDraft.amount(target: value, unit: unit)
    }

    /// The "Add a weekly goal" row's line on Home.
    public static let subtitle = "For things you don't need to do every day."
    public static let cancel = "Cancel"

    /// "1 day a week", "4 days a week"; no-break spaces, so it never wraps.
    public static func days(_ n: Int) -> String { "\(n)\(nbsp)\(n == 1 ? "day" : "days")\(nbsp)a\(nbsp)week" }

    // Delete
    public static let delete = "Delete goal"
    public static let deleteTitle = "Delete this weekly goal?"

    /// The confirm's line: what goes away.
    public static func deleteBody(name: String, days: Int) -> String {
        "\(name), \(Self.days(days)) will be removed from your weekly goals."
    }
}
