#if os(iOS)
import DeviceActivity
import KeptLockCore
import ManagedSettings

/// Names the app and the lock extensions must agree on (docs/ios/IOS-PLAN.md, "Lock on iPhone").
///
/// Computed, not stored: Apple's name types are not `Sendable`, so they cannot be shared globals.
public enum LockNames {
    /// The one settings store every process writes shields to.
    public static var store: ManagedSettingsStore.Name { ManagedSettingsStore.Name("kept") }

    /// The Screen Time schedules the monitor extension is woken for. The strings are
    /// `LockActivityNames`; `LockSchedules` says when each exists.
    public enum Activity {
        /// Lock start to give-up time.
        public static var daily: DeviceActivityName { DeviceActivityName(LockActivityNames.daily) }
        /// The daily window's second schedule, when it wraps past midnight or is very short.
        public static var dailySecond: DeviceActivityName { DeviceActivityName(LockActivityNames.dailySecond) }
        /// Night lockdown.
        public static var night: DeviceActivityName { DeviceActivityName(LockActivityNames.night) }
        /// Night lockdown's second schedule: most nights wrap past midnight.
        public static var nightSecond: DeviceActivityName { DeviceActivityName(LockActivityNames.nightSecond) }
        /// One-off, ending when the running break ends.
        public static var breakEnd: DeviceActivityName { DeviceActivityName(LockActivityNames.breakEnd) }
        /// Just after midnight, to run rollover with the app closed.
        public static var rollover: DeviceActivityName { DeviceActivityName(LockActivityNames.rollover) }
    }
}
#endif
