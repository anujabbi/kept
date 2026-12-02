// Port of core/domain/Rules.kt.

import Foundation

/// How many daily habits a person can commit to. Was four, hard-coded in onboarding and in
/// Settings → Habits; the owner raised it to ten on 1 Oct 2026 (issue #38). Both screens read it
/// from here so the cap and its "limit reached" message cannot drift apart.
public enum HabitLimits {
    public static let minHabits = 1
    public static let maxHabits = 10
    public static func canAdd(_ count: Int) -> Bool { count < maxHabits }
    public static func canRemove(_ count: Int) -> Bool { count > minHabits }
    public static let limitReached = "That's the limit: \(maxHabits) habits. Remove one to add another."
}

public enum LevelRules {
    public static let floor = 1
    public static func up(_ level: Int) -> Int { level + 1 }
    public static func down(_ level: Int) -> Int { max(floor, level - 1) }

    /// Finishing every habit before the give-up time grants one level, once per day. The grant is
    /// recorded against `today` because the give-up time is a mutable setting: recomputing
    /// eligibility when the user undoes would refund the wrong way whenever the setting moved
    /// during the day (issue #7).
    public static func grantForDay(state: SprigState, today: String, allDoneOnTime: Bool) -> SprigState {
        if !allDoneOnTime { return state }
        if state.levelGrantedDate == today { return state }
        var granted = state
        granted.level = up(state.level)
        granted.levelGrantedDate = today
        return granted
    }

    /// Takes the day's level back only if that day actually granted one.
    public static func revokeForDay(state: SprigState, today: String) -> SprigState {
        guard state.levelGrantedDate == today else { return state }
        var revoked = state
        revoked.level = down(state.level)
        revoked.levelGrantedDate = nil
        return revoked
    }
}

public enum BreakCap {
    public static let maxPerRollingWeek = 3
    public static let windowMillis = Millis.ofDays(7)

    public static func usedInWindow(breakTimes: [Instant], now: Instant) -> Int {
        let start = now.minusMillis(windowMillis)
        return breakTimes.filter { !$0.isBefore(start) && !$0.isAfter(now) }.count
    }

    public static func remaining(breakTimes: [Instant], now: Instant) -> Int {
        max(0, maxPerRollingWeek - usedInWindow(breakTimes: breakTimes, now: now))
    }

    /// True when the next break would exceed the cap and write the day off.
    public static func nextBreakIsOverCap(breakTimes: [Instant], now: Instant) -> Bool {
        usedInWindow(breakTimes: breakTimes, now: now) >= maxPerRollingWeek
    }
}

public enum StreakRules {
    public static func weekKey(_ date: LocalDate) -> String {
        "\(date.isoWeekBasedYear)-W\(date.isoWeekOfWeekBasedYear)"
    }

    /// Refill the weekly shield when the ISO week changes.
    public static func refillShield(state: SprigState, today: LocalDate) -> SprigState {
        let key = weekKey(today)
        guard state.shieldWeekKey != key else { return state }
        var refilled = state
        refilled.shieldAvailable = true
        refilled.shieldWeekKey = key
        return refilled
    }

    public struct DayOutcome: Equatable, Sendable {
        public var allHabitsDone: Bool
        public var unprotected: Bool
        /// The break cap was exceeded that day.
        public var writtenOff: Bool

        public init(allHabitsDone: Bool, unprotected: Bool, writtenOff: Bool) {
            self.allHabitsDone = allHabitsDone
            self.unprotected = unprotected
            self.writtenOff = writtenOff
        }

        public var counts: Bool { allHabitsDone && !unprotected && !writtenOff }

        /// A day the lock could not be enforced on (issue #2). KEPT failed, not the teen, so the
        /// day is skipped: recorded, never counted, and free. Breaking the lock past the cap is a
        /// deliberate act, so a day that was also written off keeps its penalty.
        public var hollow: Bool { unprotected && !writtenOff }
    }

    public struct Result: Equatable, Sendable {
        public var streak: Int
        public var shieldAvailable: Bool
        public var shieldConsumed: Bool
        public var counted: Bool
        public var reset: Bool
        /// The day passed through without counting and without costing anything.
        public var hollow: Bool

        public init(streak: Int, shieldAvailable: Bool, shieldConsumed: Bool, counted: Bool, reset: Bool, hollow: Bool = false) {
            self.streak = streak
            self.shieldAvailable = shieldAvailable
            self.shieldConsumed = shieldConsumed
            self.counted = counted
            self.reset = reset
            self.hollow = hollow
        }
    }

    public static func apply(streak: Int, shieldAvailable: Bool, outcome: DayOutcome) -> Result {
        if outcome.counts {
            return Result(streak: streak + 1, shieldAvailable: shieldAvailable, shieldConsumed: false, counted: true, reset: false)
        }
        if outcome.hollow {
            return Result(streak: streak, shieldAvailable: shieldAvailable, shieldConsumed: false, counted: false, reset: false, hollow: true)
        }
        // A written-off day cannot be shielded (issue #143): the break screen promised "your
        // shield can't save it". The shield is left for a later missed day that week.
        if shieldAvailable && streak > 0 && !outcome.writtenOff {
            return Result(streak: streak, shieldAvailable: false, shieldConsumed: true, counted: false, reset: false)
        }
        return Result(streak: 0, shieldAvailable: shieldAvailable, shieldConsumed: false, counted: false, reset: streak > 0)
    }
}

/// When a day's promise expires (issue #7). The lock window may wrap midnight (e.g. 22:00 -> 06:00,
/// see `LockPolicy.isWindowActive`), and then the give-up time belongs to the *next* calendar
/// morning: judging it on the same date would make every tick after 06:01 permanently late.
public enum GiveUpTime {
    /// True when the lock window runs past midnight.
    public static func wraps(lockFromMinute: Int, dueMinute: Int) -> Bool { lockFromMinute > dueMinute }

    /// The calendar date on which `date`'s give-up minute falls.
    public static func dateOf(date: LocalDate, lockFromMinute: Int, dueMinute: Int) -> LocalDate {
        wraps(lockFromMinute: lockFromMinute, dueMinute: dueMinute) ? date.plusDays(1) : date
    }

    /// The exact moment `date`'s promise expires. Ticks strictly before this count for `date`.
    public static func instantFor(date: LocalDate, lockFromMinute: Int, dueMinute: Int, zone: TimeZone) -> Instant {
        dateOf(date: date, lockFromMinute: lockFromMinute, dueMinute: dueMinute)
            .atTime(dueMinute / 60, dueMinute % 60)
            .toInstant(zone: zone)
    }

    /// True when today's give-up time has already passed. A wrapping window never expires during
    /// the calendar day it belongs to, so it is never "too late" for today.
    public static func isPastDue(minuteOfDay: Int, lockFromMinute: Int, dueMinute: Int) -> Bool {
        !wraps(lockFromMinute: lockFromMinute, dueMinute: dueMinute) && minuteOfDay >= dueMinute
    }
}

/// Where the lock window that is open (or was last open) began (issue #2).
///
/// The Android watchdog asks "was this phone in use while unprotected?" over
/// `[lastHeartbeat, now]`. That interval is only meaningful inside a lock window: a phone used at
/// 23:00 last night, hours after the window closed, is not evidence of anything, and a watchdog run
/// at 08:00 this morning with a heartbeat still stamped from last night would have turned it into
/// today's protection gap. Clamping the probe to this instant keeps the evidence inside the window
/// it is supposed to be judging.
public enum LockWindowStart {
    /// The start of the window covering `nowLocal`, or of the one that most recently started.
    ///
    /// A wrapping window (22:00 -> 06:00) asked at 02:00 started *yesterday* at 22:00, so a start
    /// time still ahead of `nowLocal` today means the answer belongs to the previous day. Works
    /// unchanged for a normal window, where today's start is always at or before now while the
    /// window is open.
    public static func instantFor(nowLocal: LocalDateTime, lockFromMinute: Int, zone: TimeZone) -> Instant {
        let todayStart = nowLocal.toLocalDate().atTime(lockFromMinute / 60, lockFromMinute % 60)
        let start = nowLocal.isBefore(todayStart) ? todayStart.minusDays(1) : todayStart
        return start.toInstant(zone: zone)
    }
}

/// Which lock is holding the phone, for copy (issue #164). Night wins when both hold.
public enum LockReason: CaseIterable, Sendable {
    case daily, night
}

/// Decides whether a foreground package must be intercepted. A pure function of a snapshot, so
/// the caller stays thin and this stays unit-testable.
///
/// Two independent locks combine with OR (issue #164): the daily lock (a habit left, or a weekly
/// goal's must-do session not logged, inside the lock window) and night lockdown (switched on,
/// inside the night window, habits or no habits). A break pauses both.
public enum LockPolicy {
    public struct Snapshot: Equatable, Sendable {
        public var lockFromMinute: Int
        public var dueMinute: Int
        public var habitsIncomplete: Bool
        public var breakActiveUntil: Instant?
        public var hardAllowlist: Set<String>
        public var userExceptions: Set<String>
        /// Packages with a launcher activity. Nil means "unknown, treat everything as launchable".
        public var launchable: Set<String>?
        public var onboardingDone: Bool
        /// Night lockdown (issue #164). Off unless the setting says otherwise.
        public var nightEnabled: Bool
        public var nightFromMinute: Int
        public var nightUntilMinute: Int
        /// A weekly goal's must-do session is not logged today (issue #165). It holds the daily
        /// lock inside the lock window exactly as a habit left does. Off unless a goal says so.
        public var weeklyMustDoIncomplete: Bool

        public init(
            lockFromMinute: Int,
            dueMinute: Int,
            habitsIncomplete: Bool,
            breakActiveUntil: Instant?,
            hardAllowlist: Set<String>,
            userExceptions: Set<String>,
            launchable: Set<String>?,
            onboardingDone: Bool = true,
            nightEnabled: Bool = false,
            nightFromMinute: Int = NightWindow.defaultFrom,
            nightUntilMinute: Int = NightWindow.defaultUntil,
            weeklyMustDoIncomplete: Bool = false
        ) {
            self.lockFromMinute = lockFromMinute
            self.dueMinute = dueMinute
            self.habitsIncomplete = habitsIncomplete
            self.breakActiveUntil = breakActiveUntil
            self.hardAllowlist = hardAllowlist
            self.userExceptions = userExceptions
            self.launchable = launchable
            self.onboardingDone = onboardingDone
            self.nightEnabled = nightEnabled
            self.nightFromMinute = nightFromMinute
            self.nightUntilMinute = nightUntilMinute
            self.weeklyMustDoIncomplete = weeklyMustDoIncomplete
        }
    }

    /// Start inclusive, end exclusive; a start after the end wraps midnight (22:00 -> 06:00).
    private static func inWindow(localTime: LocalTime, fromMinute: Int, untilMinute: Int) -> Bool {
        let m = localTime.hour * 60 + localTime.minute
        return fromMinute <= untilMinute ? m >= fromMinute && m < untilMinute : m >= fromMinute || m < untilMinute
    }

    public static func isWindowActive(localTime: LocalTime, s: Snapshot) -> Bool {
        inWindow(localTime: localTime, fromMinute: s.lockFromMinute, untilMinute: s.dueMinute)
    }

    /// The night window alone, whether or not night lockdown is switched on.
    public static func isNightWindowActive(localTime: LocalTime, s: Snapshot) -> Bool {
        inWindow(localTime: localTime, fromMinute: s.nightFromMinute, untilMinute: s.nightUntilMinute)
    }

    private static func onBreak(now: Instant, s: Snapshot) -> Bool {
        guard let until = s.breakActiveUntil else { return false }
        return now.isBefore(until)
    }

    /// The daily lock: a habit left, or a weekly goal's must-do session not logged (issue #165),
    /// inside the lock window. Protection gaps are judged by this one alone (issue #164): night
    /// lockdown is optional and is not part of the promise; a must-do session is part of it.
    public static func isDailyLockActive(now: Instant, localTime: LocalTime, s: Snapshot) -> Bool {
        s.onboardingDone && !onBreak(now: now, s: s) && (s.habitsIncomplete || s.weeklyMustDoIncomplete)
            && isWindowActive(localTime: localTime, s: s)
    }

    /// Night lockdown: switched on and inside its window, whatever the day's habits say.
    public static func isNightLockActive(now: Instant, localTime: LocalTime, s: Snapshot) -> Bool {
        s.onboardingDone && !onBreak(now: now, s: s) && s.nightEnabled && isNightWindowActive(localTime: localTime, s: s)
    }

    public static func isLockActive(now: Instant, localTime: LocalTime, s: Snapshot) -> Bool {
        isDailyLockActive(now: now, localTime: localTime, s: s) || isNightLockActive(now: now, localTime: localTime, s: s)
    }

    /// Why the phone is locked, or nil when it is not. One lock screen shows: night's, when both hold.
    public static func lockReason(now: Instant, localTime: LocalTime, s: Snapshot) -> LockReason? {
        if isNightLockActive(now: now, localTime: localTime, s: s) { return .night }
        if isDailyLockActive(now: now, localTime: localTime, s: s) { return .daily }
        return nil
    }

    /// True when `pkg` is one the lock covers, ignoring the clock. Separated from `shouldLock` so
    /// the watchdog can ask, after the fact, whether an app resumed during a protection gap was one
    /// that should have been stopped (issue #2).
    public static func isProtectedPackage(pkg: String, s: Snapshot) -> Bool {
        if s.hardAllowlist.contains(pkg) { return false }
        if s.userExceptions.contains(pkg) { return false }
        if let launchable = s.launchable, !launchable.contains(pkg) { return false }
        return true
    }

    public static func shouldLock(pkg: String, now: Instant, localTime: LocalTime, s: Snapshot) -> Bool {
        isProtectedPackage(pkg: pkg, s: s) && isLockActive(now: now, localTime: localTime, s: s)
    }

    /// True when a lock screen already on top for `pkg` should stay there (issue #4). The lock
    /// screen must answer to the package it is covering, not just to the global lock: adding that
    /// package as an exception from Settings has to take the lock screen away immediately, rather
    /// than leaving it up until the user backs out and relaunches the app.
    ///
    /// `pkg` is nil or blank only when the lock screen was started without a package, in which
    /// case the global lock is the whole answer. Launchability plays no part: the package already
    /// got in front of the user, so whether the installed-apps source lists it is irrelevant here.
    public static func lockScreenShouldStay(pkg: String?, now: Instant, localTime: LocalTime, s: Snapshot) -> Bool {
        guard let pkg, !KotlinText.isBlank(pkg) else { return isLockActive(now: now, localTime: localTime, s: s) }
        var anyLaunchable = s
        anyLaunchable.launchable = nil
        return shouldLock(pkg: pkg, now: now, localTime: localTime, s: anyLaunchable)
    }
}

extension Int {
    /// Formats minute-of-day as "7:00 am".
    public func minuteOfDayLabel() -> String {
        let h24 = self / 60
        let m = self % 60
        let suffix = h24 < 12 ? "am" : "pm"
        let x = h24 % 12
        let h = x == 0 ? 12 : x
        return m == 0 ? "\(h):00 \(suffix)" : "\(h):\(KotlinText.twoDigits(m)) \(suffix)"
    }
}
