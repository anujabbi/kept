// Port of core/domain/WeeklyDay.kt.

/// What one closed day's must-do sessions came to (issue #165, story #176): how many weekly goals
/// made that day a must-do day, how many of those sessions were logged before the give-up time,
/// and the names of the goals that were not, in the goals' order.
public struct WeeklyDayOutcome: Equatable, Sendable {
    public var due: Int
    public var done: Int
    public var missed: [String]

    public init(due: Int, done: Int, missed: [String]) {
        self.due = due
        self.done = done
        self.missed = missed
    }

    /// No weekly goal, or a day none of them needed.
    public static let none = WeeklyDayOutcome(due: 0, done: 0, missed: [])
}

/// The must-do sessions of a day that has passed, for the rollover (story #176).
///
/// Everything is asked about `LocalDate`s, as in `WeeklyGoalRules`: whether a goal made the day a
/// must-do day is that goal's week as it stood on that date, not on the day the rollover runs. So
/// a phone that was off for a week closes each day against its own week, across a Sunday too. The
/// one clock value is the give-up time, which the caller turns into an instant for that date.
public enum WeeklyDay {
    /// A goal as stored. `sessions` maps every date with a logged session to the moment it was
    /// logged (epoch millis); dates after the day in question are ignored.
    public struct Goal: Equatable, Sendable {
        public var title: String
        public var daysPerWeek: Int
        public var effectiveFrom: LocalDate
        public var sessions: [LocalDate: Int]

        public init(title: String, daysPerWeek: Int, effectiveFrom: LocalDate, sessions: [LocalDate: Int]) {
            self.title = title
            self.daysPerWeek = daysPerWeek
            self.effectiveFrom = effectiveFrom
            self.sessions = sessions
        }
    }

    /// `date`'s outcome for `goals`. A goal counts when `date` was one of its must-do days: on the
    /// morning of `date` it owed at least as many sessions as the week had days left. The day it
    /// was set and any day before it never count. Its session is done when one is logged on
    /// `date` before `dueMillis`, that date's give-up time; a session logged later still counts
    /// toward the week's total, but the day is missed.
    public static func outcome(goals: [Goal], date: LocalDate, dueMillis: Int) -> WeeklyDayOutcome {
        let due = goals.filter { g in
            date.isAfter(g.effectiveFrom)
                && WeeklyGoalRules.week(
                    goal: WeeklyGoalRules.Goal(daysPerWeek: g.daysPerWeek, effectiveFrom: g.effectiveFrom),
                    sessionDates: Set(g.sessions.keys),
                    today: date
                ).todayCounts
        }
        if due.isEmpty { return .none }
        let missed = due.filter { g in
            guard let loggedAt = g.sessions[date] else { return true }
            return !(loggedAt < dueMillis)
        }
        return WeeklyDayOutcome(due: due.count, done: due.count - missed.count, missed: missed.map(\.title))
    }
}

/// Words for a day that was missed because of a weekly session (story #176). Not in #165, which
/// only says the recap and history explain the result (DECISIONS.md, #176).
public enum WeeklyMissedCopy {
    /// "Exercise", "Exercise and Read", "Exercise, Read and Study".
    public static func names(_ goals: [String]) -> String {
        switch goals.count {
        case 0: ""
        case 1: goals[0]
        default: goals.dropLast(1).joined(separator: ", ") + " and " + goals[goals.count - 1]
        }
    }

    /// The recap's sentence: "Exercise wasn't logged in time." Short, so that with one goal the
    /// recap's line stays at three lines on a 360dp screen and nothing scrolls at font 1.0.
    public static func sentence(_ goals: [String]) -> String {
        goals.count == 1 ? "\(goals[0]) wasn't logged in time." : "\(names(goals)) weren't logged in time."
    }

    /// Under a history row: "Weekly goal missed: Exercise".
    public static func historyLine(_ goals: [String]) -> String {
        (goals.count == 1 ? "Weekly goal missed: " : "Weekly goals missed: ") + goals.joined(separator: ", ")
    }

    /// How the names are kept in `day_records.weeklyMissed`: one per line.
    public static func store(_ goals: [String]) -> String { goals.joined(separator: "\n") }

    public static func read(_ stored: String) -> [String] {
        KotlinText.lines(stored).filter { !KotlinText.isBlank($0) }
    }
}
