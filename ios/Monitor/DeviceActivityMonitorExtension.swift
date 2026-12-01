import DeviceActivity
import KeptData
import KeptLock
import KeptLockCore
import KeptNotify

/// Woken by Screen Time when one of KEPT's schedules starts or ends (`LockSchedules`), with the
/// app closed: the lock window opening and closing, night lockdown, the end of a break, midnight.
///
/// Every wake-up does the same work, `MonitorSession.wake`: close any day that has ended, bring
/// the shield and the schedules in line with the stored state, then the must-do notices. It does
/// not matter which schedule it was for, or whether a callback arrives late or twice.
///
/// This process has about 6 MB of memory. It links KeptCore, KeptData and KeptLock only: no
/// KeptUI, no images. Each wake-up opens the store, works and lets it go.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let session = MonitorSession.screenTime(
        recapNotifier: MonitorNotifications.recapNotifier,
        postMustDoNotices: MonitorNotifications.postMustDoNotices,
        onGapRecorded: MonitorNotifications.protectionLost
    )

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        session.wakeAndWait(activity: activity.rawValue, started: true)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        session.wakeAndWait(activity: activity.rawValue, started: false)
    }
}

/// What the monitor posts, through KeptNotify. Each of these runs while the callback's thread is
/// blocked, so none may need the main actor, and each must be light: the process has about 6 MB.
enum MonitorNotifications {
    /// The recap, after the midnight rollover closed a day (`RolloverRunner.runPending` calls it).
    static let recapNotifier: any RecapNotifier = KeptNotifications()

    /// At the end of every wake-up, so at the lock start among others: the weekly goals' must-do
    /// notices for the state in `graph` (as Android's lock service does on its tick), then the
    /// reminder ladder for today and tomorrow, so reminders keep coming and carry the real streak
    /// even if KEPT is never opened.
    static let postMustDoNotices: MonitorSession.MustDoNotices = { graph in
        let notifications = KeptNotifications()
        if let state = try? await graph.lock.currentState() {
            try? await MustDoNotifier(prefs: graph.prefs, notifications: notifications)
                .check(state: state, localTime: graph.time.localTime())
        }
        await ReminderScheduler(habits: graph.habits, prefs: graph.prefs, notifications: notifications, time: graph.time)
            .rescheduleAll()
    }

    /// "The lock stopped": Screen Time access was off while the daily lock was due.
    static let protectionLost: @Sendable (_ reason: String) async -> Void = { reason in
        await KeptNotifications().protectionLost(reason)
    }
}
