// Port of core/domain/RestoreRules.kt.

/// The first screen KEPT opens on (#319). The feature layer maps it to a route.
public enum StartScreen: CaseIterable, Sendable {
    case restore, home, onboarding
}

/// What KEPT does on launch after a backup may have brought its data back (#319). Pure, so every
/// row is a unit test. "Pending" means the data on this iPhone came from a backup and the person
/// has not yet chosen; an update runs no restore and so is never pending.
public enum RestoreRules {
    /// Something worth asking about came back: an active habit, or a finished onboarding.
    public static func hasData(activeHabits: Int, onboardingDone: Bool) -> Bool {
        activeHabits > 0 || onboardingDone
    }

    /// Ask only when a restore brought data back; otherwise open as KEPT always has.
    public static func startScreen(restorePending: Bool, hasData: Bool, onboardingDone: Bool) -> StartScreen {
        if restorePending && hasData { return .restore }
        return onboardingDone ? .home : .onboarding
    }

    /// "Restore what I had" opens where the person left off.
    public static func afterRestore(_ onboardingDone: Bool) -> StartScreen {
        onboardingDone ? .home : .onboarding
    }
}

/// What the restore brought back, as the question lists it.
public struct RestoreFound: Equatable, Sendable {
    public var habitNames: [String]
    public var streakDays: Int
    public var sprigs: Int

    public init(habitNames: [String], streakDays: Int, sprigs: Int) {
        self.habitNames = habitNames
        self.streakDays = streakDays
        self.sprigs = sprigs
    }
}

/// The question's words (#319, planner's mockup). The line under the headline names Android on
/// Android; the iPhone's is `IPhoneCopy.restoreBody`.
public enum RestoreCopy {
    public static let label = "KEPT"
    public static let headline = "Welcome back."
    public static let found = "We found"
    public static let startFresh = "Start fresh"
    public static let restore = "Restore what I had"
    public static let note = "Start fresh deletes these. You can't undo it."

    public static func habits(_ n: Int) -> String {
        switch n {
        case 0: "No habits"
        case 1: "1 habit"
        default: "\(n) habits"
        }
    }

    public static func streak(_ days: Int) -> String {
        days <= 0 ? "No streak right now" : "\(days) day streak"
    }

    /// Only when there are any.
    public static func sprigs(_ n: Int) -> String? {
        if n <= 0 { return nil }
        return n == 1 ? "and 1 Sprig in your collection" : "and \(n) Sprigs in your collection"
    }
}
