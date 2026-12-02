// Port of core/domain/WeeklyGoalCard.kt.

/// Home's weekly card and the "Add a weekly goal" card (issue #165, Home; story #174).
public enum WeeklyCardCopy {
    public static let nbsp: Character = WeeklyGoalCopy.nbsp

    /// The section's header, as in mockup 4.
    public static let section = "This week"
    public static let span = "Sun to Sat"

    public static let onTrack = "On track, no lock"
    public static let todayCounts = "Today counts: apps lock until it's done"

    /// Today's session is logged in a week whose target is out of reach. Not in the issue, which
    /// has only the two lines above; "On track" would be untrue here (DECISIONS.md, #174).
    public static let doneToday = "Done for today, no lock"

    /// A must-do day whose session is not logged, after the give-up time: the lock has ended for
    /// the day, so "apps lock until it's done" would be untrue (planner's note on #175). Not in
    /// the issue (DECISIONS.md, #175).
    public static let lockEnded = "Past the give-up time, no lock"

    /// The detail on the card's today row, as on the weekly lock screen's (mockup 3).
    public static let todayRow = "Today"

    /// The today row's detail with the goal's target beside it: "Today · 30 min"; "Today" with none (story #205).
    public static func todayRow(_ target: String?) -> String {
        guard let target else { return todayRow }
        return "\(todayRow) · \(target)"
    }

    public static let add = WeeklyGoalCopy.add
    public static let addLine = WeeklyGoalCopy.subtitle

    /// Under the title in a goal's first week, when that week asks for fewer than its days (#218):
    /// "First week: 3 days left, so 3 this week", "First week: 1 day left, so 1 this week"; a goal
    /// set on a Saturday has no day left: "First week: no days left, so it starts Sunday".
    public static func firstWeek(_ daysLeft: Int) -> String {
        switch daysLeft {
        case 0: "First week: no days left, so it starts Sunday"
        case 1: "First week: 1\(nbsp)day left, so 1 this week"
        default: "First week: \(daysLeft)\(nbsp)days left, so \(daysLeft) this week"
        }
    }

    /// "Exercise · 1 of 4 this week". The count stays on one line.
    public static func title(activity: String, done: Int, target: Int) -> String {
        "\(activity) · \(done)\(nbsp)of\(nbsp)\(target) this week"
    }

    /// Under a strip cell: "Su" to "Sa".
    public static func dayLabel(_ day: DayOfWeek) -> String {
        switch day {
        case .sunday: "Su"
        case .monday: "Mo"
        case .tuesday: "Tu"
        case .wednesday: "We"
        case .thursday: "Th"
        case .friday: "Fr"
        case .saturday: "Sa"
        }
    }

    /// "MONDAY" as "Monday".
    private static func dayName(_ day: DayOfWeek) -> String {
        String(day.name.prefix(1)) + day.name.dropFirst().lowercased()
    }

    /// What VoiceOver says for a strip cell: "Monday, done", "Wednesday, today, not done yet".
    public static func spoken(_ day: WeeklyGoalRules.Day) -> String {
        let name = dayName(day.date.dayOfWeek)
        switch day.state {
        case .done: return day.isToday ? "\(name), today, done" : "\(name), done"
        case .skipped: return "\(name), skipped"
        case .today: return "\(name), today, not done yet"
        case .comingUp: return "\(name), coming up"
        case .notCounted: return "\(name), not counted"
        }
    }
}

public enum WeeklyCardStatus: CaseIterable, Sendable {
    /// Today is not a must-do day.
    case onTrack

    /// Today is a must-do day and its session is not logged.
    case todayCounts

    /// Today's session is logged but the week's target can no longer be reached.
    case doneToday

    /// A must-do day, not logged, after the give-up time: nothing locks any more today.
    case lockEnded

    public var line: String {
        switch self {
        case .onTrack: WeeklyCardCopy.onTrack
        case .todayCounts: WeeklyCardCopy.todayCounts
        case .doneToday: WeeklyCardCopy.doneToday
        case .lockEnded: WeeklyCardCopy.lockEnded
        }
    }
}

/// One cell of the Su–Sa strip.
public struct WeeklyCardDay: Equatable, Sendable {
    public var label: String
    public var state: WeeklyGoalRules.DayState
    public var isToday: Bool
    public var spoken: String

    public init(label: String, state: WeeklyGoalRules.DayState, isToday: Bool, spoken: String) {
        self.label = label
        self.state = state
        self.isToday = isToday
        self.spoken = spoken
    }

    public static func of(_ day: WeeklyGoalRules.Day) -> WeeklyCardDay {
        WeeklyCardDay(
            label: WeeklyCardCopy.dayLabel(day.date.dayOfWeek), state: day.state, isToday: day.isToday,
            spoken: WeeklyCardCopy.spoken(day)
        )
    }
}

/// Everything the card shows for one goal's week, worked out from `WeeklyGoalRules.Week` so the
/// screen only draws it.
public struct WeeklyCard: Equatable, Sendable {
    public var title: String
    /// The progress bar: one segment per session of this week's target (none when the target is 0).
    public var segments: Int
    /// Segments filled: the sessions done, never more than there are segments.
    public var filled: Int
    /// Sunday to Saturday.
    public var days: [WeeklyCardDay]
    public var status: WeeklyCardStatus
    public var doneToday: Bool
    /// The today row's detail: "Today · 30 min", or "Today" for a goal with no target.
    public var todayDetail: String
    /// `WeeklyCardCopy.firstWeek` in a shortened first week, else nil.
    public var firstWeekLine: String?

    public init(
        title: String,
        segments: Int,
        filled: Int,
        days: [WeeklyCardDay],
        status: WeeklyCardStatus,
        doneToday: Bool,
        todayDetail: String = WeeklyCardCopy.todayRow,
        firstWeekLine: String? = nil
    ) {
        self.title = title
        self.segments = segments
        self.filled = filled
        self.days = days
        self.status = status
        self.doneToday = doneToday
        self.todayDetail = todayDetail
        self.firstWeekLine = firstWeekLine
    }

    public var statusLine: String { status.line }

    /// `lockEndedToday` is true once today's give-up time has passed: a must-do day's status
    /// then stops promising a lock, so it agrees with Home's headline (story #175).
    /// `goalTarget` is the goal's target as `WeeklyGoalCopy.target` reads it, or nil.
    /// `daysPerWeek` is the goal's days a week: a week whose target is lower is the goal's
    /// shortened first week (`WeeklyGoalRules.targetFor`), whose target is the days left after
    /// the day it was set.
    public static func of(
        activity: String,
        week: WeeklyGoalRules.Week,
        lockEndedToday: Bool = false,
        goalTarget: String? = nil,
        daysPerWeek: Int? = nil
    ) -> WeeklyCard {
        let status: WeeklyCardStatus
        if week.isMustDay && lockEndedToday {
            status = .lockEnded
        } else if week.isMustDay {
            status = .todayCounts
        } else if !week.canStillHitTarget {
            status = .doneToday
        } else {
            status = .onTrack
        }
        var firstWeekLine: String?
        if let daysPerWeek, week.target < daysPerWeek { firstWeekLine = WeeklyCardCopy.firstWeek(week.target) }
        return WeeklyCard(
            title: WeeklyCardCopy.title(activity: activity, done: week.done, target: week.target),
            segments: week.target,
            filled: min(week.done, week.target),
            days: week.days.map(WeeklyCardDay.of),
            status: status,
            doneToday: week.doneToday,
            todayDetail: WeeklyCardCopy.todayRow(goalTarget),
            firstWeekLine: firstWeekLine
        )
    }
}
