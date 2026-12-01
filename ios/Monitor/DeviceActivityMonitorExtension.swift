import DeviceActivity
import KeptLock

/// Woken by Screen Time when one of `LockNames.Activity`'s schedules starts or ends, with the app
/// closed. Empty until the lock milestone, which applies and clears shields and runs rollover here.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
    }
}
