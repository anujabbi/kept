// Port of core/notify/NotificationDayCompletion.kt.

import KeptCore
import KeptData

/// What Notification Centre does when the day is finished on time (issue #9).
///
/// Two things, from every path — a tick in the app, on the Locked screen, or from a "Mark done"
/// button:
/// 1. The reminder goes away. Leaving it up meant a stale "1 habit to go" sitting next to "All
///    habits done", with live buttons for habits that were no longer outstanding.
/// 2. If nothing of KEPT is on screen there is no way to show the full-screen celebration, so
///    "Apps are open. Promise kept." is posted instead and the moment waits for the next open.
///    Not while a weekly goal's must-do session still holds the lock (issue #165): the apps are
///    not open then, and the must-do notification says what is left.
///
/// On a must-do day whose session is not logged, the last habit's tick does not finish the day
/// (story #176) and only the first happens then, through `onHabitsDoneDayOpen`.
public struct NotificationDayCompletion: DayCompletionReactor {
    private let notifications: KeptNotifications
    private let foreground: any ForegroundSignal
    private let weeklyGoals: WeeklyGoalRepository
    private let prefs: KeptPreferences
    private let time: TimeSource

    public init(
        notifications: KeptNotifications,
        foreground: any ForegroundSignal,
        weeklyGoals: WeeklyGoalRepository,
        prefs: KeptPreferences,
        time: TimeSource
    ) {
        self.notifications = notifications
        self.foreground = foreground
        self.weeklyGoals = weeklyGoals
        self.prefs = prefs
        self.time = time
    }

    /// The same, from the store alone. `KeptGraph` asks for its day-completion reactor before it
    /// has built its repositories, so the two this needs are built here over the same store.
    public init(notifications: KeptNotifications, foreground: any ForegroundSignal, database: KeptDatabase, time: TimeSource = .system) {
        self.init(
            notifications: notifications,
            foreground: foreground,
            weeklyGoals: WeeklyGoalRepository(goalDao: database.weeklyGoalDao(), entryDao: database.weeklyGoalEntryDao(), time: time),
            prefs: KeptPreferences(database: database),
            time: time
        )
    }

    public func onDayCompleted() async throws {
        await notifications.clearReminder()
        if !foreground.isForeground, !(await weeklySessionLeft()) { _ = await notifications.dayComplete() }
    }

    /// Only the first of the two: the habits are done, so the reminder goes; the rest waits (story #176).
    public func onHabitsDoneDayOpen() async throws {
        await notifications.clearReminder()
    }

    /// Unknown reads as nothing left, so a failed read never costs the "Promise kept" notice.
    private func weeklySessionLeft() async -> Bool {
        do {
            let s = try await prefs.currentSettings()
            let pastDue = GiveUpTime.isPastDue(minuteOfDay: time.minuteOfDay(), lockFromMinute: s.lockFromMinute, dueMinute: s.dueMinute)
            return WeeklyHold.left(weeks: try await weeklyGoals.thisWeek().map(\.week), pastDue: pastDue) > 0
        } catch {
            return false
        }
    }
}
