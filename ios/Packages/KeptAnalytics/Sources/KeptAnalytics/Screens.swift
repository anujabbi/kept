// Port of core/analytics/Screens.kt.

/// Every `$screen_name` KEPT reports (issue #10).
///
/// Named here rather than derived from a route so a `$screen` never carries a date or a row id, and
/// so renaming a route cannot silently rename a screen in the dashboard.
public enum Screens {
    public static let onboarding = "Onboarding"
    public static let home = "Home"
    public static let gallery = "Gallery"
    public static let settings = "Settings"
    public static let recap = "Recap"
    public static let exceptions = "Exceptions"
    public static let promises = "Your promises"
    public static let addHabit = "Add habit"
    public static let editHabit = "Edit habit"
    public static let addWeeklyGoal = "Add weekly goal"
    public static let editWeeklyGoal = "Edit weekly goal"
    public static let permissions = "Permissions"
    public static let history = "History"
    public static let reveal = "Reveal"
    /// The question after a backup brought KEPT's data back (#319).
    public static let restore = "Restore"

    /// Not navigation destinations: the lock, the break screen above it and the celebration are
    /// their own surfaces and report themselves.
    public static let lock = "Lock"
    public static let `break` = "Break"
    public static let celebration = "Celebration"
}
