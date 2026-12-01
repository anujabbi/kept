// Port of core/data/HabitActions.kt.

internal import GRDB
import KeptCore

/// Where a tick came from. The string is the `source` property on `habit_completed` (issue #9).
public enum CompletionSource: CaseIterable, Sendable {
    case app
    case notification

    public var eventValue: String {
        switch self {
        case .app: "app"
        case .notification: "notification"
        }
    }
}

/// Use-cases that touch several repositories. UI talks to this, not to repositories directly.
///
/// Each use-case's reads and writes are one transaction on the store: the tick or the session,
/// the question "is the day finished now?", the level and the celebration date all land together
/// or not at all, also against the monitor extension writing from its own process. What follows
/// the transaction (the analytics events and `dayCompletion`) is reported from what it decided.
///
/// A use-case that has started runs to its end even if the caller's task is cancelled (issue #9).
/// The Locked screen goes away the instant the lock lifts, and a tick taken there must not have
/// its follow-up work cut off with the screen. Android runs it on its application scope.
public actor HabitActions {
    private let habits: HabitRepository
    private let sprig: SprigRepository
    private let time: TimeSource
    private let analytics: any DataAnalytics
    /// What Notification Centre does about a finished day. A protocol so this type stays free of UIKit.
    private let dayCompletion: any DayCompletionReactor
    private let weeklyGoals: WeeklyGoalRepository
    private let database: KeptDatabase

    /// One tick, session or undo at a time. On a must-do day the last habit and the session can be
    /// tapped a moment apart, from Home and from the lock screen; each asks "is the day finished
    /// now?" after its own write, and without this both could answer yes and finish it twice.
    private let dayLock = AsyncMutex()

    public init(
        habits: HabitRepository,
        sprig: SprigRepository,
        prefs: KeptPreferences,
        time: TimeSource,
        analytics: any DataAnalytics,
        dayCompletion: any DayCompletionReactor,
        weeklyGoals: WeeklyGoalRepository
    ) {
        self.habits = habits
        self.sprig = sprig
        self.time = time
        self.analytics = analytics
        self.dayCompletion = dayCompletion
        self.weeklyGoals = weeklyGoals
        database = .shared(prefs.database, habits.database, sprig.database, weeklyGoals.database)
    }

    /// What a finished day reports once its transaction has landed.
    private struct DayCompleted: Sendable {
        var habitCount: Int
        var minutesBeforeDue: Int
    }

    private struct Ticked: Sendable {
        var event: HabitEvent.Completed
        var minutesAfterLockStart: Int
        var habitsFinished: Bool
        var completed: DayCompleted?
    }

    /// Ticks a habit off. Idempotent: `HabitRepository.markDone` returns nil for a habit that is
    /// already done, so a "Mark done" notification action tapped twice completes once, fires one
    /// event and grants one level.
    ///
    /// `momentShown` is true when the screen the tick came from plays the "Promise kept" moment
    /// itself (the Locked screen, issue #130); a day finished that way leaves no celebration pending
    /// for Home. That screen then calls `claimMoment` before it plays it.
    ///
    /// On a must-do day the habits are half of the promise (issue #165, story #176): the tick
    /// that finishes them does not finish the day, earns no level and reports no `day_completed`
    /// while a must-do session is not logged in time. Logging it does (`logWeekly`). The habit
    /// reminder still comes down with that tick, as it does on any other day.
    public func complete(
        habitId: Int,
        photoPath: String? = nil,
        source: CompletionSource = .app,
        momentShown: Bool = false
    ) async throws -> HabitEvent.Completed? {
        try await Task { try await self.completeNow(habitId: habitId, photoPath: photoPath, source: source, momentShown: momentShown) }.value
    }

    private func completeNow(habitId: Int, photoPath: String?, source: CompletionSource, momentShown: Bool) async throws -> HabitEvent.Completed? {
        await dayLock.lock()
        defer { dayLock.unlock() }
        let ticked = try await database.write { [habits, sprig, weeklyGoals, time] db -> Ticked? in
            guard let event = try habits.markDone(db, habitId: habitId, photoPath: photoPath) else { return nil }
            // How long into the lock window the tick landed. Negative when the habit was done before
            // apps lock at all, which is the answer to "do people get ahead of it or wait to be forced?".
            let minutesAfterLockStart = time.minuteOfDay() - (try KeptPreferences.currentSettings(db)).lockFromMinute
            // Only the tick that finishes the habits in time has to ask about the weekly goals.
            let habitsFinished = MomentRules.finishedInTime(allDoneNow: event.allDoneNow, beforeDue: event.beforeDue)
            var weeklyKept = true
            if habitsFinished {
                weeklyKept = WeeklyHold.allInTime(loggedAt: try weeklyGoals.thisWeek(db).mustDoLoggedAt(), dueMillis: try Self.dueMillis(db, time))
            }
            var completed: DayCompleted?
            if habitsFinished && weeklyKept {
                try Self.recordDayCompleted(db, time, momentShown: momentShown)
                completed = DayCompleted(habitCount: event.habitCount, minutesBeforeDue: event.minutesBeforeDue)
            }
            try sprig.onHabitEvent(db, event: .completed(event), weeklyKept: weeklyKept)
            return Ticked(event: event, minutesAfterLockStart: minutesAfterLockStart, habitsFinished: habitsFinished, completed: completed)
        }
        guard let ticked else { return nil }
        analytics.capture(
            event: "habit_completed",
            properties: [
                "before_due": .bool(ticked.event.beforeDue),
                "minutes_after_lock_start": .int(ticked.minutesAfterLockStart),
                "source": .string(source.eventValue),
            ]
        )
        if let completed = ticked.completed {
            try await onDayCompleted(completed)
        } else if ticked.habitsFinished {
            // The reminder is about the habits, so it goes with the last of them even on an open day.
            try await dayCompletion.onHabitsDoneDayOpen()
        }
        return ticked.event
    }

    /// Logs today's session of a weekly goal. One session a day counts: a second call, or a goal
    /// that is gone, stores nothing and returns false.
    ///
    /// When today is that goal's must-do day and this was the last thing the day was waiting for
    /// (every habit ticked in time, every other must-do session logged, the give-up time not yet
    /// passed), the session finishes the day exactly as the last habit does: the level, the
    /// "Promise kept" moment left pending for Home, `day_completed` and Notification Centre
    /// (story #176). On any other day it is progress toward the week and nothing else.
    public func logWeekly(_ goalId: Int) async throws -> Bool {
        try await Task { try await self.logWeeklyNow(goalId) }.value
    }

    private func logWeeklyNow(_ goalId: Int) async throws -> Bool {
        await dayLock.lock()
        defer { dayLock.unlock() }
        let logged = try await database.write { [habits, sprig, weeklyGoals, time] db -> (stored: Bool, completed: DayCompleted?) in
            if !(try weeklyGoals.logToday(db, goalId)) { return (false, nil) }
            let weeks = try weeklyGoals.thisWeek(db)
            let due = try Self.dueMillis(db, time)
            let mustDo = weeks.first { $0.id == goalId }?.week.todayCounts == true
            // This goal's own session is one of those asked about, so a late one finishes nothing.
            guard mustDo && WeeklyHold.allInTime(loggedAt: weeks.mustDoLoggedAt(), dueMillis: due) else { return (true, nil) }
            let today = try habits.today(db)
            guard today.allDoneOnTime else { return (true, nil) }
            try sprig.onDayKeptByWeeklySession(db)
            try Self.recordDayCompleted(db, time, momentShown: false)
            return (true, DayCompleted(habitCount: today.total, minutesBeforeDue: max((due - time.nowMillis()) / 60_000, 0)))
        }
        if let completed = logged.completed { try await onDayCompleted(completed) }
        return logged.stored
    }

    /// Removes today's session; false when there was none. Undoing a must-do session opens the
    /// day again, like unticking a habit: nothing is left to celebrate and the day's level goes
    /// back if it gave one. On a day that is not the goal's must-do day nothing else changes.
    public func undoWeekly(_ goalId: Int) async throws -> Bool {
        try await Task { try await self.undoWeeklyNow(goalId) }.value
    }

    private func undoWeeklyNow(_ goalId: Int) async throws -> Bool {
        await dayLock.lock()
        defer { dayLock.unlock() }
        return try await database.write { [sprig, weeklyGoals] db in
            let mustDo = try weeklyGoals.thisWeek(db).first { $0.id == goalId }?.week.todayCounts == true
            if !(try weeklyGoals.undoToday(db, goalId)) { return false }
            if mustDo {
                try Self.clearPendingCelebration(db)
                try sprig.onWeeklySessionUndone(db)
            }
            return true
        }
    }

    public func undo(_ habitId: Int) async throws -> HabitEvent.Undone? {
        try await Task { try await self.undoNow(habitId) }.value
    }

    private func undoNow(_ habitId: Int) async throws -> HabitEvent.Undone? {
        await dayLock.lock()
        defer { dayLock.unlock() }
        let event = try await database.write { [habits, sprig] db -> HabitEvent.Undone? in
            guard let event = try habits.undo(db, habitId) else { return nil }
            // An undone day has nothing left to celebrate; drop a celebration that never got shown.
            try Self.clearPendingCelebration(db)
            try sprig.onHabitEvent(db, event: .undone(event), weeklyKept: true)
            return event
        }
        if event != nil { analytics.capture(event: "habit_completion_undone") }
        return event
    }

    /// Takes today's "Promise kept" moment for the caller: true, and it is recorded as played, if it
    /// has not played today on Home or on the Locked screen; false if it has. Whoever gets true plays
    /// it; nobody else does that day (issue #130). Clears anything pending for Home too.
    public func claimMoment() async throws -> Bool {
        try await Task { try await self.claimMomentNow() }.value
    }

    private func claimMomentNow() async throws -> Bool {
        try await database.write { [time] db in
            let today = time.todayKey()
            let claimed = MomentRules.mayPlay(shownDate: try KeptPreferences.currentSettings(db).celebrationShownDate, today: today)
            if claimed {
                try KeptPreferences.updateSettings(db) { settings in
                    var played = settings
                    played.celebrationShownDate = today
                    played.celebrationPendingDate = nil
                    return played
                }
            }
            return claimed
        }
    }

    /// Every habit ticked and every must-do session logged, in time. Worth a moment (issue #9).
    /// `habit_count` stays the number of habits: a weekly session adds no property (story #176).
    private func onDayCompleted(_ day: DayCompleted) async throws {
        analytics.capture(
            event: "day_completed",
            properties: [
                "habit_count": .int(day.habitCount),
                "minutes_before_due": .int(day.minutesBeforeDue),
            ]
        )
        try await dayCompletion.onDayCompleted()
    }

    // MARK: - Inside a transaction

    /// Today's give-up time, from the settings in effect now, as the rollover will judge it.
    private static func dueMillis(_ db: Database, _ time: TimeSource) throws -> Int {
        let s = try KeptPreferences.currentSettings(db)
        return GiveUpTime.instantFor(date: time.today(), lockFromMinute: s.lockFromMinute, dueMinute: s.dueMinute, zone: time.zone()).toEpochMilli()
    }

    /// What a finished day leaves pending for Home. When the tick came from a screen that plays the
    /// moment itself (`momentShown`: the Locked screen, issue #130), or the moment already played
    /// today, nothing is left pending, so Home does not celebrate the day again.
    private static func recordDayCompleted(_ db: Database, _ time: TimeSource, momentShown: Bool) throws {
        let today = time.todayKey()
        try KeptPreferences.updateSettings(db) { settings in
            var finished = settings
            finished.celebrationPendingDate = MomentRules.pendingAfterFinish(shownHere: momentShown, shownDate: settings.celebrationShownDate, today: today)
            return finished
        }
    }

    private static func clearPendingCelebration(_ db: Database) throws {
        try KeptPreferences.updateSettings(db) { settings in
            var cleared = settings
            cleared.celebrationPendingDate = nil
            return cleared
        }
    }
}
