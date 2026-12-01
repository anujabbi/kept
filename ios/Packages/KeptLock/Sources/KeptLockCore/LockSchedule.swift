import Foundation
import KeptCore
import KeptData

/// The names of the Screen Time schedules, as plain strings so the pure code and the extensions
/// agree on them. `LockNames.Activity` (KeptLock) wraps them in Apple's type.
public enum LockActivityNames {
    /// Every schedule KEPT registers starts with this, which is how the ones it no longer wants
    /// are told apart from anything else and stopped.
    public static let prefix = "kept."

    /// Lock start to give-up time.
    public static let daily = "kept.daily"
    /// The daily window's second schedule: the part after midnight when the window wraps, or the
    /// give-up time's own wake-up when the window is shorter than Apple's minimum.
    public static let dailySecond = "kept.daily.2"
    /// Night lockdown.
    public static let night = "kept.night"
    /// Night lockdown's second schedule, as `dailySecond`.
    public static let nightSecond = "kept.night.2"
    /// One-off, ending when the running break ends.
    public static let breakEnd = "kept.breakEnd"
    /// Just after midnight, to run rollover with the app closed.
    public static let rollover = "kept.rollover"
}

/// One Screen Time schedule the monitor extension is woken for, at its start and at its end.
///
/// The monitor does the same thing on every wake-up (it works out afresh what should be locked),
/// so a schedule is only a pair of alarm times. Which edge is the start and which the end does
/// not matter.
public struct LockSchedule: Equatable, Hashable, Sendable {
    /// A time of day, as the date components Apple's schedule takes.
    public struct Time: Equatable, Hashable, Comparable, Sendable {
        public var hour: Int
        public var minute: Int
        public var second: Int

        public init(hour: Int, minute: Int, second: Int = 0) {
            self.hour = hour
            self.minute = minute
            self.second = second
        }

        public static func ofMinuteOfDay(_ minuteOfDay: Int) -> Time {
            Time(hour: minuteOfDay / 60, minute: minuteOfDay % 60)
        }

        public static func ofSecondOfDay(_ secondOfDay: Int) -> Time {
            Time(hour: secondOfDay / 3600, minute: secondOfDay % 3600 / 60, second: secondOfDay % 60)
        }

        public var secondOfDay: Int { hour * 3600 + minute * 60 + second }

        public static func < (a: Time, b: Time) -> Bool { a.secondOfDay < b.secondOfDay }
    }

    /// The raw value of the `DeviceActivityName`.
    public var name: String
    public var start: Time
    public var end: Time
    /// Every day, or once.
    public var repeats: Bool

    public init(name: String, start: Time, end: Time, repeats: Bool) {
        self.name = name
        self.start = start
        self.end = end
        self.repeats = repeats
    }

    public var lengthSeconds: Int { end.secondOfDay - start.secondOfDay }
}

/// The Screen Time schedules that must exist for the stored settings.
///
/// Two limits of Apple's shape them. A schedule must run for at least 15 minutes. And a schedule
/// that runs past midnight is avoided (docs/ios/IOS-PLAN.md, "Lock on iPhone"): every schedule
/// here starts and ends on the same day, so a window that wraps is two schedules.
public enum LockSchedules {
    /// Apple's shortest schedule.
    public static let minMinutes = 15

    /// Apple's cap on monitored activities per app. KEPT registers six at most.
    public static let maxActivities = 20

    private static let minutesInDay = 24 * 60
    private static let lastMinute = minutesInDay - 1

    /// 00:00 to 00:15 every day: the wake-up that closes yesterday.
    public static let rollover = LockSchedule(
        name: LockActivityNames.rollover, start: .ofMinuteOfDay(0), end: .ofMinuteOfDay(minMinutes), repeats: true
    )

    /// Everything that should be registered right now. Nothing before onboarding is done: nothing
    /// locks and no day is closed until then.
    public static func of(settings: Settings, breakActiveUntil: Instant?, now: Instant, zone: TimeZone) -> [LockSchedule] {
        guard settings.onboardingDone else { return [] }
        var out = window(
            name: LockActivityNames.daily, second: LockActivityNames.dailySecond,
            fromMinute: settings.lockFromMinute, untilMinute: settings.dueMinute
        )
        if settings.nightLockEnabled {
            out += window(
                name: LockActivityNames.night, second: LockActivityNames.nightSecond,
                fromMinute: settings.nightFromMinute, untilMinute: settings.nightUntilMinute
            )
        }
        if let breakActiveUntil, now.isBefore(breakActiveUntil) {
            out.append(breakEnd(until: breakActiveUntil, zone: zone))
        }
        out.append(rollover)
        return out
    }

    /// The schedules for a window that opens at `fromMinute` and closes at `untilMinute` every
    /// day (start inclusive, end exclusive, wrapping midnight when the start is after the end, as
    /// `LockPolicy` reads it). Their edges include both times, so the monitor wakes when the
    /// window opens and when it closes:
    ///
    /// - an ordinary window is one schedule, start to end;
    /// - a window that wraps is the evening part, up to 23:59, and the morning part, from 00:00.
    ///   A window that closes exactly at midnight has no morning part: the rollover schedule
    ///   wakes the monitor then;
    /// - a part shorter than 15 minutes cannot be registered, so it becomes a 15 minute schedule
    ///   with one edge on the time that matters (`anchor`).
    ///
    /// Empty when the two times are equal: such a window is never open.
    public static func window(name: String, second: String, fromMinute: Int, untilMinute: Int) -> [LockSchedule] {
        let from = min(max(fromMinute, 0), lastMinute)
        let until = min(max(untilMinute, 0), lastMinute)
        if from == until { return [] }
        var edges: [(Int, Int)] = []
        if from < until {
            if until - from >= minMinutes {
                edges.append((from, until))
            } else {
                edges.append(anchor(from))
                edges.append(anchor(until))
            }
        } else {
            edges.append(lastMinute - from >= minMinutes ? (from, lastMinute) : anchor(from))
            if until > 0 { edges.append(until >= minMinutes ? (0, until) : anchor(until)) }
        }
        return zip([name, second], edges).map { name, edge in
            LockSchedule(name: name, start: .ofMinuteOfDay(edge.0), end: .ofMinuteOfDay(edge.1), repeats: true)
        }
    }

    /// A 15 minute stretch inside one day with one edge at `minute`: it starts there, or, too
    /// close to midnight for that, ends there.
    private static func anchor(_ minute: Int) -> (Int, Int) {
        minute + minMinutes <= lastMinute ? (minute, minute + minMinutes) : (minute - minMinutes, minute)
    }

    /// The one-off schedule that wakes the monitor when the running break ends, so the lock comes
    /// back with the app closed.
    ///
    /// It is the last 15 minutes of the break, whatever the break's length (15, 30 or 60), so it
    /// depends on nothing but the moment the break ends and can be compared with the one already
    /// registered. A break that ends in the first 15 minutes of a day would make that stretch
    /// run past midnight; then it is the 15 minutes from the break's end instead, and the
    /// schedule's start is the wake-up.
    ///
    /// A schedule is set to the second. The break's end is rounded up to the next one, so the
    /// wake-up comes when the break is over, not a fraction of a second before.
    public static func breakEnd(until: Instant, zone: TimeZone) -> LockSchedule {
        let end = until.plusMillis(999).toLocalTime(zone: zone).secondOfDay
        let length = minMinutes * 60
        let edges = end >= length ? (end - length, end) : (end, end + length)
        return LockSchedule(
            name: LockActivityNames.breakEnd, start: .ofSecondOfDay(edges.0), end: .ofSecondOfDay(edges.1), repeats: false
        )
    }
}

/// What to change so the schedules Screen Time is monitoring are exactly the ones wanted.
///
/// Registering a schedule makes Screen Time call the monitor at once when the schedule is already
/// under way, and the monitor refreshes the lock, which comes back here. So a schedule that is
/// already registered as wanted is left alone: that is what ends the loop, and what makes
/// `refresh()` cheap to call often.
public enum ScheduleSync {
    public struct Changes: Equatable, Sendable {
        /// Names to stop: schedules no longer wanted, and those about to be registered again
        /// with different times.
        public var stop: [String]
        /// Schedules to register.
        public var start: [LockSchedule]

        public init(stop: [String], start: [LockSchedule]) {
            self.stop = stop
            self.start = start
        }

        public var isEmpty: Bool { stop.isEmpty && start.isEmpty }
    }

    /// `monitored` is what Screen Time holds under KEPT's names now.
    public static func changes(wanted: [LockSchedule], monitored: [LockSchedule]) -> Changes {
        let wantedNames = Set(wanted.map(\.name))
        let current = Dictionary(monitored.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let start = wanted.filter { current[$0.name] != $0 }
        let replaced = Set(start.map(\.name)).intersection(current.keys)
        let stop = monitored.map(\.name).filter { !wantedNames.contains($0) || replaced.contains($0) }
        return Changes(stop: Array(Set(stop)).sorted(), start: start)
    }
}
