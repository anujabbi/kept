import DeviceActivity
import KeptData
import KeptLock
import KeptLockCore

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

/// The places the notifications package (KeptNotify) plugs into. All do nothing until it is
/// connected. Whatever replaces them runs while the callback's thread is blocked, so it must not
/// need the main actor, and it must be light: the process has about 6 MB.
enum MonitorNotifications {
    /// Shows the recap notification after the midnight rollover closed a day
    /// (`RolloverRunner.runPending` calls it). Replace with KeptNotify's notifier.
    static let recapNotifier: any RecapNotifier = NoRecap()

    /// Posts and takes down the weekly goals' must-do notices for the state in `graph`
    /// (`MustDoNotice.decide`), as Android's lock service does on its tick. Called at the end of
    /// every wake-up, so at the lock start among others. Replace with KeptNotify's.
    static let postMustDoNotices: MonitorSession.MustDoNotices = { _ in }

    /// Called with the reason after a protection gap is stored (Screen Time access was off while
    /// the daily lock was due): the place for Android's "The lock stopped" notification.
    static let protectionLost: @Sendable (_ reason: String) async -> Void = { _ in }
}
