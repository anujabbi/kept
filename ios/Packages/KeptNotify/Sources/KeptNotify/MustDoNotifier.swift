// Port of core/notify/MustDoNotifier.kt.

import KeptCore
import KeptData

/// Posts and takes down the weekly goals' must-do notifications (issue #165, story #175). The
/// adapter around `MustDoNotice.decide`: it gathers the lock state, the stored once-a-day marks
/// and what is in Notification Centre, and does what the decision says.
///
/// Android's lock service calls `check` from its tick, so the notification arrives with the lock:
/// at the lock start on a must-do day, or as soon as the state appears later in the window. On
/// iPhone nothing ticks: the monitor extension calls it when the lock window starts and ends, and
/// the app whenever the state changes while it runs (`ReminderScheduler` does, when given one).
public struct MustDoNotifier: Sendable {
    private let prefs: KeptPreferences
    private let notifications: KeptNotifications

    public init(prefs: KeptPreferences, notifications: KeptNotifications) {
        self.prefs = prefs
        self.notifications = notifications
    }

    public func check(state: LockState, localTime: LocalTime) async throws {
        let decision = MustDoNotice.decide(
            onboardingDone: state.settings.onboardingDone,
            windowActive: LockPolicy.isWindowActive(localTime: localTime, s: state.snapshot(hardAllowlist: [], launchable: nil)),
            goals: state.weekly.map { MustDoNotice.Goal(id: $0.id, activity: $0.goal.title, week: $0.week) },
            notified: try await prefs.mustDoNotified(),
            showing: await notifications.mustDoShowing()
        )
        for goalId in decision.clear { await notifications.clearMustDo(goalId) }
        // Marked only once it is in Notification Centre: with notifications not allowed nothing is
        // stored, so allowing them later the same day still gets today's notice.
        for notice in decision.post {
            if await notifications.mustDo(goalId: notice.goalId, title: notice.title, body: notice.body) {
                try await prefs.markMustDoNotified(goalId: notice.goalId, date: notice.date)
            }
        }
    }
}
