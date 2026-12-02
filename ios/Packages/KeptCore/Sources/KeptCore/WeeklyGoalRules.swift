// Port of core/domain/WeeklyGoalRules.kt.

/// Weekly goals (issue #165): "X days a week", at most one session a day, week Sunday to Saturday.
///
/// Everything here works on local dates and counts. Nothing reads a clock or a zone, so a 23- or
/// 25-hour day cannot change a result: the caller turns "now" into today's local date and passes
/// it in. Progress is never stored; it is counted from the dates that have a logged session.
public enum WeeklyGoalRules {
    public static let minDays = 1
    public static let maxDays = 7
    public static let defaultDays = 3
    public static let daysInWeek = 7

    /// Weekly goals have their own limit; they do not count toward `HabitLimits.maxHabits`.
    public static let maxGoals = 3
    public static func canAdd(_ activeGoals: Int) -> Bool { activeGoals < maxGoals }

    public static func isValidDaysPerWeek(_ days: Int) -> Bool { (minDays...maxDays).contains(days) }

    /// The Sunday on or before `date`.
    public static func weekStart(_ date: LocalDate) -> LocalDate { date.previousOrSame(.sunday) }

    /// The Saturday on or after `date`.
    public static func weekEnd(_ date: LocalDate) -> LocalDate { weekStart(date).plusDays(daysInWeek - 1) }

    /// Days left in the week including `date`: Sunday 7 down to Saturday 1.
    public static func remaining(_ date: LocalDate) -> Int { date.daysUntil(weekEnd(date)) + 1 }

    /// The target for the week that holds `date`.
    ///
    /// In the week the goal starts counting (`effectiveFrom`'s week) it is reduced to the days left
    /// after the creation day, so a goal set on Wednesday asks for at most 3 (Thursday to Saturday)
    /// and one set on Saturday asks for 0. From the next Sunday it is `daysPerWeek`. A week that ends
    /// before the goal starts has no target. `daysPerWeek` is read as it is now, so an edit applies
    /// to the current week at once.
    public static func targetFor(daysPerWeek: Int, effectiveFrom: LocalDate, date: LocalDate) -> Int {
        let week = weekStart(date)
        let firstWeek = weekStart(effectiveFrom)
        if week.isBefore(firstWeek) { return 0 }
        if week == firstWeek { return min(daysPerWeek, remaining(effectiveFrom) - 1) }
        return daysPerWeek
    }

    /// Sessions still owed this week, never below 0.
    public static func needed(target: Int, done: Int) -> Int { max(target - done, 0) }

    /// The mechanic's test, before today's session is logged: no more days than sessions owed.
    public static func cannotSkip(needed: Int, remaining: Int) -> Bool { needed > 0 && needed >= remaining }

    /// What the lock, the notification and the Home card need to know about one goal.
    public struct Goal: Equatable, Sendable {
        public var daysPerWeek: Int
        public var effectiveFrom: LocalDate

        public init(daysPerWeek: Int, effectiveFrom: LocalDate) {
            self.daysPerWeek = daysPerWeek
            self.effectiveFrom = effectiveFrom
        }
    }

    public enum DayState: CaseIterable, Sendable {
        /// A session is logged for the day (today included).
        case done
        /// A past day the goal counted, with no session.
        case skipped
        /// Today, not logged yet.
        case today
        /// A day after today.
        case comingUp
        /// A past day with no session that the goal did not count: before it was set, or the day it was set. Not a skip.
        case notCounted
    }

    public struct Day: Equatable, Sendable {
        public var date: LocalDate
        public var state: DayState
        public var isToday: Bool

        public init(date: LocalDate, state: DayState, isToday: Bool) {
            self.date = date
            self.state = state
            self.isToday = isToday
        }
    }

    /// One goal's week as of `today`.
    public struct Week: Equatable, Sendable {
        public var weekStart: LocalDate
        public var today: LocalDate
        /// This week's target: `Goal.daysPerWeek`, or the reduced first-week target.
        public var target: Int
        /// Days this week, up to and including today, with a logged session.
        public var done: Int
        /// Days left in the week including today.
        public var remaining: Int
        /// `target − done`, floored at 0.
        public var needed: Int
        public var doneToday: Bool
        /// Today's session is owed and not yet logged: this is the flag that locks. False on the
        /// creation day, false once today's session is logged, false when nothing is needed.
        public var isMustDay: Bool
        /// Today is a must-do day for this goal, before and after its session is logged: what
        /// `isMustDay` was this morning. The lock screen keeps a logged session's row from it, so
        /// holding the row can undo it (story #175).
        public var todayCounts: Bool
        /// False when the target is out of reach ("You can't hit {target} this week"): more
        /// sessions are needed than there are days left to log one. Must-do days go on regardless.
        public var canStillHitTarget: Bool
        /// Sunday to Saturday, seven entries.
        public var days: [Day]

        /// `todayCounts` left out (nil) takes the value of `isMustDay`.
        public init(
            weekStart: LocalDate,
            today: LocalDate,
            target: Int,
            done: Int,
            remaining: Int,
            needed: Int,
            doneToday: Bool,
            isMustDay: Bool,
            todayCounts: Bool? = nil,
            canStillHitTarget: Bool,
            days: [Day]
        ) {
            self.weekStart = weekStart
            self.today = today
            self.target = target
            self.done = done
            self.remaining = remaining
            self.needed = needed
            self.doneToday = doneToday
            self.isMustDay = isMustDay
            self.todayCounts = todayCounts ?? isMustDay
            self.canStillHitTarget = canStillHitTarget
            self.days = days
        }
    }

    /// The state of `goal`'s week on `today`, given every date that has a logged session
    /// (`sessionDates` may hold other weeks; only this week up to today is counted).
    public static func week(goal: Goal, sessionDates: Set<LocalDate>, today: LocalDate) -> Week {
        let start = weekStart(today)
        let dates = (0..<daysInWeek).map { start.plusDays($0) }
        let logged = Set(dates.filter { !$0.isAfter(today) && sessionDates.contains($0) })
        let target = targetFor(daysPerWeek: goal.daysPerWeek, effectiveFrom: goal.effectiveFrom, date: today)
        let done = logged.count
        let daysLeft = remaining(today)
        let owed = needed(target: target, done: done)
        let doneToday = logged.contains(today)
        // Today can take a session only while it has none, so a logged today is not a day left.
        let daysLeftToLog = doneToday ? daysLeft - 1 : daysLeft
        // What was owed before today's session, if it is logged: that is what made today count.
        let todayCounts = today != goal.effectiveFrom
            && cannotSkip(needed: needed(target: target, done: doneToday ? done - 1 : done), remaining: daysLeft)
        return Week(
            weekStart: start,
            today: today,
            target: target,
            done: done,
            remaining: daysLeft,
            needed: owed,
            doneToday: doneToday,
            isMustDay: !doneToday && todayCounts,
            todayCounts: todayCounts,
            canStillHitTarget: owed <= daysLeftToLog,
            days: dates.map { date in
                let state: DayState
                if logged.contains(date) {
                    state = .done
                } else if date == today {
                    state = .today
                } else if date.isAfter(today) {
                    state = .comingUp
                } else if !date.isAfter(goal.effectiveFrom) {
                    state = .notCounted
                } else {
                    state = .skipped
                }
                return Day(date: date, state: state, isToday: date == today)
            }
        )
    }
}
